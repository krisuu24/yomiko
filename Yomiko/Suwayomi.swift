import Foundation
import Security

/// Wspólny interfejs silnika źródła: wtyczka JS albo serwer Suwayomi.
protocol SourceEngine: AnyObject {
    var headers: [String: String] { get }
    func popular(_ page: Int) async throws -> ListDTO
    func search(_ q: String, _ page: Int) async throws -> ListDTO
    func details(_ url: String) async throws -> EntryDTO
    func chapters(_ url: String) async throws -> [ChapterDTO]
    func pages(_ url: String) async throws -> [String]
    func content(_ url: String) async throws -> String
}

extension JSEngine: SourceEngine {}

// MARK: - Keychain (hasło do serwera)

enum Keychain {
    static func set(_ value: String, for key: String) {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                kSecAttrAccount as String: key]
        SecItemDelete(q as CFDictionary)
        var add = q
        add[kSecValueData as String] = Data(value.utf8)
        SecItemAdd(add as CFDictionary, nil)
    }
    static func get(_ key: String) -> String? {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                kSecAttrAccount as String: key,
                                kSecReturnData as String: true,
                                kSecMatchLimit as String: kSecMatchLimitOne]
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess,
              let d = out as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }
    static func delete(_ key: String) {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                kSecAttrAccount as String: key]
        SecItemDelete(q as CFDictionary)
    }
}

// MARK: - Suwayomi

struct SuwayomiConfig: Codable, Equatable {
    var url: String
    var username: String
}

/// Liczba lub tekst (Suwayomi zwraca "LongString" jako string lub liczbę zależnie od wersji).
struct FlexString: Decodable {
    var value: String?
    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let s = try? c.decode(String.self) { value = s }
        else if let i = try? c.decode(Int64.self) { value = String(i) }
        else if let x = try? c.decode(Double.self) { value = String(Int64(x)) }
        else { value = nil }
    }
}

struct GQLError: Decodable { var message: String }
struct GQLResponse<T: Decodable>: Decodable {
    var data: T?
    var errors: [GQLError]?
}

struct SMManga: Decodable {
    var id: Int
    var title: String
    var thumbnailUrl: String?
    var author: String?
    var description: String?
}
struct SMSource: Decodable {
    var id: FlexString
    var name: String
    var lang: String?
    var displayName: String?
    var iconUrl: String?
}
struct SMChapter: Decodable {
    var id: Int
    var name: String
    var chapterNumber: Double?
    var uploadDate: FlexString?
    var sourceOrder: Int?
}

private struct SMSourcesData: Decodable {
    struct Sources: Decodable { var nodes: [SMSource] }
    var sources: Sources
}
private struct SMListData: Decodable {
    struct Inner: Decodable { var hasNextPage: Bool?; var mangas: [SMManga] }
    var fetchSourceManga: Inner
}
private struct SMMangaData: Decodable { var manga: SMManga }
private struct SMChaptersData: Decodable {
    struct Inner: Decodable { var chapters: [SMChapter] }
    var fetchChapters: Inner
}
private struct SMPagesData: Decodable {
    struct Inner: Decodable { var pages: [String] }
    var fetchChapterPages: Inner
}

final class SuwayomiEngine: SourceEngine {
    let base: String
    let sourceId: String
    private(set) var headers: [String: String] = [:]

    init(config: SuwayomiConfig, password: String, sourceId: String) {
        var b = config.url
        while b.hasSuffix("/") { b.removeLast() }
        base = b
        self.sourceId = sourceId
        if !config.username.isEmpty {
            let tok = Data("\(config.username):\(password)".utf8).base64EncodedString()
            headers["Authorization"] = "Basic \(tok)"
        }
    }

    func absolute(_ s: String?) -> String? {
        guard let s = s, !s.isEmpty else { return nil }
        if s.hasPrefix("http://") || s.hasPrefix("https://") { return s }
        return base + (s.hasPrefix("/") ? s : "/" + s)
    }

    private func lit(_ s: String) -> String {
        guard let d = try? JSONEncoder().encode(s), let t = String(data: d, encoding: .utf8) else { return "\"\"" }
        return t
    }

    private func gql<T: Decodable>(_ query: String, as: T.Type) async throws -> T {
        guard let url = URL(string: base + "/api/graphql") else { throw AppError("Bad server URL") }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 120
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        for (k, v) in headers { req.setValue(v, forHTTPHeaderField: k) }
        req.httpBody = try JSONSerialization.data(withJSONObject: ["query": query])
        let (data, resp) = try await URLSession.shared.data(for: req)
        if let http = resp as? HTTPURLResponse {
            if http.statusCode == 401 {
                throw AppError("Unauthorized (401). Check the username/password. Only basic auth is supported.")
            }
            if http.statusCode >= 400 { throw AppError("Server returned HTTP \(http.statusCode)") }
        }
        let decoded: GQLResponse<T>
        do { decoded = try JSONDecoder().decode(GQLResponse<T>.self, from: data) }
        catch { throw AppError("Unexpected response from the server (is this Suwayomi?).") }
        if let e = decoded.errors?.first, decoded.data == nil { throw AppError(e.message) }
        guard let d = decoded.data else { throw AppError("Empty response from the server.") }
        return d
    }

    func sources() async throws -> [SMSource] {
        let d = try await gql("query { sources { nodes { id name lang displayName iconUrl } } }", as: SMSourcesData.self)
        return d.sources.nodes
    }

    private func mangaToDTO(_ m: SMManga) -> EntryDTO {
        EntryDTO(url: String(m.id), title: m.title, cover: absolute(m.thumbnailUrl),
                 author: m.author, summary: m.description)
    }

    private func list(_ type: String, _ page: Int, _ query: String?) async throws -> ListDTO {
        var input = "source:\(lit(sourceId)), type:\(type), page:\(page)"
        if let q = query { input += ", query:\(lit(q))" }
        let d = try await gql("mutation { fetchSourceManga(input:{\(input)}) { hasNextPage mangas { id title thumbnailUrl author description } } }",
                              as: SMListData.self)
        return ListDTO(entries: d.fetchSourceManga.mangas.map(mangaToDTO), hasNext: d.fetchSourceManga.hasNextPage)
    }

    func popular(_ page: Int) async throws -> ListDTO { try await list("POPULAR", page, nil) }
    func search(_ q: String, _ page: Int) async throws -> ListDTO { try await list("SEARCH", page, q) }

    func details(_ url: String) async throws -> EntryDTO {
        guard let id = Int(url) else { throw AppError("Bad manga id") }
        let d = try await gql("query { manga(id: \(id)) { id title thumbnailUrl author description } }", as: SMMangaData.self)
        return mangaToDTO(d.manga)
    }

    func chapters(_ url: String) async throws -> [ChapterDTO] {
        guard let id = Int(url) else { throw AppError("Bad manga id") }
        let d = try await gql("mutation { fetchChapters(input:{mangaId:\(id)}) { chapters { id name chapterNumber uploadDate sourceOrder } } }",
                              as: SMChaptersData.self)
        var list = d.fetchChapters.chapters
        // kolejność: od najstarszego do najnowszego
        if list.allSatisfy({ ($0.chapterNumber ?? -1) >= 0 }) {
            list.sort { a, b in
                let x = a.chapterNumber ?? 0, y = b.chapterNumber ?? 0
                if x != y { return x < y }
                return (a.sourceOrder ?? 0) > (b.sourceOrder ?? 0)
            }
        } else {
            list.sort { ($0.sourceOrder ?? 0) > ($1.sourceOrder ?? 0) }
        }
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd"
        return list.map { c in
            var date: String? = nil
            if let s = c.uploadDate?.value, let ms = Double(s), ms > 0 {
                date = df.string(from: Date(timeIntervalSince1970: ms / 1000))
            }
            let name = c.name.isEmpty ? "Chapter \(c.chapterNumber ?? 0)" : c.name
            return ChapterDTO(url: String(c.id), name: name, date: date)
        }
    }

    func pages(_ url: String) async throws -> [String] {
        guard let id = Int(url) else { throw AppError("Bad chapter id") }
        let d = try await gql("mutation { fetchChapterPages(input:{chapterId:\(id)}) { pages } }", as: SMPagesData.self)
        return d.fetchChapterPages.pages.compactMap { absolute($0) }
    }

    func content(_ url: String) async throws -> String {
        throw AppError("Suwayomi serves manga only.")
    }
}
