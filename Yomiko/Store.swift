import Foundation
import SwiftUI

@MainActor
final class Store: ObservableObject {
    @Published var repos: [Repo] = [] { didSet { Self.save(repos, "repos.json") } }
    @Published var installed: [InstalledSource] = [] { didSet { Self.save(installed, "installed.json") } }
    @Published var library: [LibraryItem] = [] { didSet { Self.save(library, "library.json") } }
    @Published var message: String?
    @Published var suwayomi: SuwayomiConfig? = nil {
        didSet {
            if let c = suwayomi, let d = try? JSONEncoder().encode(c) {
                UserDefaults.standard.set(d, forKey: "suwayomi")
            } else {
                UserDefaults.standard.removeObject(forKey: "suwayomi")
            }
        }
    }

    private var engines: [String: SourceEngine] = [:]

    init() {
        repos = Self.load("repos.json") ?? []
        installed = Self.load("installed.json") ?? []
        library = Self.load("library.json") ?? []
        if let d = UserDefaults.standard.data(forKey: "suwayomi") {
            suwayomi = try? JSONDecoder().decode(SuwayomiConfig.self, from: d)
        }
    }

    // MARK: persistence
    static var docs: URL { FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0] }
    static var sourcesDir: URL {
        let u = docs.appendingPathComponent("sources", isDirectory: true)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }
    static func load<T: Decodable>(_ name: String) -> T? {
        guard let d = try? Data(contentsOf: docs.appendingPathComponent(name)) else { return nil }
        return try? JSONDecoder().decode(T.self, from: d)
    }
    static func save<T: Encodable>(_ v: T, _ name: String) {
        if let d = try? JSONEncoder().encode(v) {
            try? d.write(to: docs.appendingPathComponent(name), options: .atomic)
        }
    }

    // MARK: repos & sources
    func fetchIndex(_ repoURL: String) async throws -> [RemoteSource] {
        guard let u = URL(string: repoURL) else { throw AppError("Invalid URL") }
        let (data, _) = try await URLSession.shared.data(for: URLRequest(url: u, cachePolicy: .reloadIgnoringLocalCacheData))
        do {
            return try JSONDecoder().decode([RemoteSource].self, from: data)
        } catch {
            throw AppError("This is not a valid repository index (expected a JSON array of sources).")
        }
    }

    func addRepo(_ s: String) async throws {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, URL(string: t) != nil else { throw AppError("Invalid URL") }
        if repos.contains(where: { $0.url == t }) { return }
        _ = try await fetchIndex(t)
        repos.append(Repo(url: t, name: URL(string: t)?.host ?? t))
    }

    func handleURL(_ url: URL) {
        guard url.scheme == "yomiko" else { return }
        let comps = URLComponents(url: url, resolvingAgainstBaseURL: false)
        if let repo = comps?.queryItems?.first(where: { $0.name == "url" })?.value {
            Task {
                do { try await addRepo(repo); message = "Repository added." }
                catch { message = error.localizedDescription }
            }
        }
    }

    func install(_ r: RemoteSource, indexURL: String) async throws {
        guard let base = URL(string: indexURL),
              let u = URL(string: r.url, relativeTo: base)?.absoluteURL else { throw AppError("Bad source URL") }
        let (data, _) = try await URLSession.shared.data(for: URLRequest(url: u, cachePolicy: .reloadIgnoringLocalCacheData))
        guard let code = String(data: data, encoding: .utf8) else { throw AppError("Source file is not valid text") }
        try code.write(to: fileURL(r.id), atomically: true, encoding: .utf8)
        engines[r.id] = nil
        let inst = InstalledSource(id: r.id, name: r.name, lang: r.lang, version: r.version,
                                   type: r.type ?? .manga, iconUrl: r.iconUrl, site: r.site)
        installed.removeAll { $0.id == r.id }
        installed.append(inst)
    }

    func uninstall(_ id: String) {
        installed.removeAll { $0.id == id }
        try? FileManager.default.removeItem(at: fileURL(id))
        engines[id] = nil
    }

    private func fileURL(_ id: String) -> URL {
        let safe = id.map { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" ? String($0) : "_" }.joined()
        return Self.sourcesDir.appendingPathComponent(safe + ".js")
    }

    func engine(for id: String) throws -> SourceEngine {
        if let e = engines[id] { return e }
        if id.hasPrefix("suwayomi:") {
            guard let cfg = suwayomi else { throw AppError("Suwayomi server is not configured.") }
            let e = SuwayomiEngine(config: cfg, password: Keychain.get("suwayomi") ?? "",
                                   sourceId: String(id.dropFirst("suwayomi:".count)))
            engines[id] = e
            return e
        }
        let code = try String(contentsOf: fileURL(id), encoding: .utf8)
        let e = JSEngine(code: code)
        engines[id] = e
        return e
    }

    func headers(for id: String) -> [String: String] {
        (try? engine(for: id))?.headers ?? [:]
    }

    // MARK: Suwayomi
    func connectSuwayomi(url: String, user: String, password: String) async throws {
        var u = url.trimmingCharacters(in: .whitespacesAndNewlines)
        while u.hasSuffix("/") { u.removeLast() }
        guard let parsed = URL(string: u), ["http", "https"].contains(parsed.scheme ?? ""), parsed.host != nil else {
            throw AppError("Enter the server address, e.g. http://192.168.1.10:4567")
        }
        let cfg = SuwayomiConfig(url: u, username: user)
        let eng = SuwayomiEngine(config: cfg, password: password, sourceId: "")
        let list = try await eng.sources()
        Keychain.set(password, for: "suwayomi")
        engines = engines.filter { !$0.key.hasPrefix("suwayomi:") }
        suwayomi = cfg
        applySuwayomiSources(list, engine: eng)
    }

    func refreshSuwayomi() async throws {
        guard let cfg = suwayomi else { return }
        let eng = SuwayomiEngine(config: cfg, password: Keychain.get("suwayomi") ?? "", sourceId: "")
        applySuwayomiSources(try await eng.sources(), engine: eng)
    }

    func disconnectSuwayomi() {
        suwayomi = nil
        Keychain.delete("suwayomi")
        installed.removeAll { $0.id.hasPrefix("suwayomi:") }
        engines = engines.filter { !$0.key.hasPrefix("suwayomi:") }
    }

    private func applySuwayomiSources(_ list: [SMSource], engine eng: SuwayomiEngine) {
        let items = list.compactMap { s -> InstalledSource? in
            guard let id = s.id.value else { return nil }
            return InstalledSource(id: "suwayomi:" + id, name: s.displayName ?? s.name, lang: s.lang,
                                   version: "server", type: .manga, iconUrl: eng.absolute(s.iconUrl), site: nil)
        }
        installed.removeAll { $0.id.hasPrefix("suwayomi:") }
        installed.append(contentsOf: items)
    }

    // MARK: library
    func item(_ id: String) -> LibraryItem? { library.first { $0.id == id } }

    func toggleLibrary(_ e: Entry, type: SourceType, chapters: [Chapter]) {
        if let i = library.firstIndex(where: { $0.id == e.id }) {
            library.remove(at: i)
        } else {
            library.append(LibraryItem(entry: e, type: type, chapters: chapters, read: [], downloaded: []))
        }
    }

    func update(_ id: String, _ f: (inout LibraryItem) -> Void) {
        if let i = library.firstIndex(where: { $0.id == id }) {
            var it = library[i]
            f(&it)
            library[i] = it
        }
    }

    // MARK: downloads
    func chapterDir(_ e: Entry, _ c: Chapter) -> URL {
        Self.docs.appendingPathComponent("downloads/\(stableHash(e.id))/\(stableHash(c.url))", isDirectory: true)
    }

    func isDownloaded(_ e: Entry, _ c: Chapter) -> Bool {
        item(e.id)?.downloaded.contains(c.url) ?? false
    }

    func download(entry: Entry, type: SourceType, chapter: Chapter) async throws {
        let eng = try engine(for: entry.sourceId)
        let dir = chapterDir(entry, chapter)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        if type == .manga {
            let pages = try await eng.pages(chapter.url)
            for (i, p) in pages.enumerated() {
                guard let u = URL(string: p) else { continue }
                var req = URLRequest(url: u)
                req.setValue(defaultUserAgent, forHTTPHeaderField: "User-Agent")
                for (k, v) in eng.headers { req.setValue(v, forHTTPHeaderField: k) }
                let (data, _) = try await URLSession.shared.data(for: req)
                try data.write(to: dir.appendingPathComponent(String(format: "%04d.img", i)))
            }
        } else {
            let html = try await eng.content(chapter.url)
            try html.write(to: dir.appendingPathComponent("content.html"), atomically: true, encoding: .utf8)
        }
        update(entry.id) { $0.downloaded.insert(chapter.url) }
    }

    func localPages(_ e: Entry, _ c: Chapter) -> [URL] {
        let files = (try? FileManager.default.contentsOfDirectory(at: chapterDir(e, c), includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == "img" }.sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    func localContent(_ e: Entry, _ c: Chapter) -> String? {
        try? String(contentsOf: chapterDir(e, c).appendingPathComponent("content.html"), encoding: .utf8)
    }

    func deleteDownload(_ e: Entry, _ c: Chapter) {
        try? FileManager.default.removeItem(at: chapterDir(e, c))
        update(e.id) { $0.downloaded.remove(c.url) }
    }
}
