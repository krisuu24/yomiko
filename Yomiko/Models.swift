import Foundation

enum SourceType: String, Codable, CaseIterable {
    case manga, novel
}

struct AppError: LocalizedError {
    let message: String
    /// pełny tekst błędu (do dziennika / rozwijanej listy); `message` jest krótki
    var detail: String?
    init(_ m: String, detail: String? = nil) {
        message = m
        self.detail = detail
    }
    var errorDescription: String? { message }
}

/// Pierwsza linia komunikatu, przycięta – do prostych błędów w interfejsie.
func shortMessage(_ s: String, max: Int = 110) -> String {
    let first = s.split(separator: "\n", omittingEmptySubsequences: true).first.map(String.init) ?? s
    let t = first.trimmingCharacters(in: .whitespaces)
    return t.count > max ? String(t.prefix(max)) + "…" : t
}

let checkLogsHint = "Check Settings → Logs."

/// Katalog (kolekcja) w bibliotece.
struct LibraryCollection: Codable, Identifiable, Hashable {
    var id: String = UUID().uuidString
    var name: String
}

/// Wpis historii czytania (jeden na rozdział, najnowszy pierwszy).
struct HistoryItem: Codable, Identifiable {
    var entry: Entry
    var type: SourceType
    var chapterURL: String
    var chapterName: String
    var date: Date
    var page: Int?
    var total: Int?
    var id: String { entry.id + "||" + chapterURL }
}

struct Repo: Codable, Identifiable, Hashable {
    var url: String
    var name: String
    var id: String { url }
}

/// Wpis z indeksu repozytorium (format zgodny z plugins.min.json z LNReadera).
struct RemoteSource: Codable, Identifiable, Hashable {
    var id: String
    var name: String
    var lang: String?
    var version: String
    var type: SourceType?
    var url: String
    var iconUrl: String?
    var site: String?
}

struct InstalledSource: Codable, Identifiable, Hashable {
    var id: String
    var name: String
    var lang: String?
    var version: String
    var type: SourceType
    var iconUrl: String?
    var site: String?
    var origin: String?
    var repoURL: String? = nil
}

struct Entry: Codable, Identifiable, Hashable {
    var sourceId: String
    var url: String
    var title: String
    var cover: String?
    var author: String?
    var summary: String?
    var id: String { sourceId + "|" + url }
}

struct Chapter: Codable, Identifiable, Hashable {
    var url: String
    var name: String
    var date: String?
    var number: Double? = nil
    var locked: Bool? = nil
    var id: String { url }
}

/// Lokalizacja w rozdziale: strona i ułamek wysokości strony (działa i w trybie scroll, i klikanym).
struct ReadProgress: Codable {
    var page: Int
    var frac: Double
    var total: Int
    var updated: Date
}

struct ChapterInfo: Codable {
    var count: Int
    var locked: Bool
}

func chapterLocked(_ c: Chapter) -> Bool {
    if c.locked == true { return true }
    let n = c.name.lowercased()
    return n.contains("🔒") || n.contains("locked") || n.contains("premium") || n.contains("paid")
}

struct LibraryItem: Codable, Identifiable {
    var entry: Entry
    var type: SourceType
    var chapters: [Chapter]
    var read: Set<String>
    var downloaded: Set<String>
    var fresh: Set<String>? = nil      // rozdziały dodane od ostatniego wejścia (znacznik NEW)
    var collections: Set<String>? = nil // id katalogów, do których należy tytuł
    var id: String { entry.id }
}

/// Rozmiar katalogu na dysku (bajty).
func dirSize(_ url: URL) -> Int64 {
    guard let en = FileManager.default.enumerator(at: url, includingPropertiesForKeys: [.fileSizeKey]) else { return 0 }
    var total: Int64 = 0
    for case let f as URL in en {
        total += Int64((try? f.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
    }
    return total
}

func stableHash(_ s: String) -> String {
    var h: UInt64 = 14695981039346656037
    for b in s.utf8 { h ^= UInt64(b); h = h &* 1099511628211 }
    return String(h, radix: 16)
}

/// Tytuł otwarty z linku `yomiko://open?...` (udostępnionego przez innego użytkownika).
struct PendingOpen: Identifiable {
    let id = UUID()
    let entry: Entry
    let type: SourceType
}

// MARK: - language helper

/// Klucz języka niezależny od ustawień telefonu (angielska nazwa), np. "en" i "English" -> "English".
func langCanon(_ code: String?) -> String {
    guard var c = code?.trimmingCharacters(in: .whitespacesAndNewlines) else { return "Other" }
    c = c.replacingOccurrences(of: "\u{200E}", with: "").replacingOccurrences(of: "\u{200F}", with: "")
    if c.isEmpty { return "Other" }
    let low = c.lowercased()
    if low == "all" || low == "multi" { return "Multi-language" }
    if c.count <= 3 || (c.contains("-") && c.count <= 7) {
        return Locale(identifier: "en").localizedString(forLanguageCode: c) ?? c.uppercased()
    }
    return c
}

func langName(_ code: String?) -> String {
    guard var c = code?.trimmingCharacters(in: .whitespacesAndNewlines) else { return "Other" }
    c = c.replacingOccurrences(of: "\u{200E}", with: "").replacingOccurrences(of: "\u{200F}", with: "")
    if c.isEmpty { return "Other" }
    let low = c.lowercased()
    if low == "all" || low == "multi" { return "Multi-language" }
    if c.count <= 3 || (c.contains("-") && c.count <= 7) {
        if let n = Locale.current.localizedString(forLanguageCode: c) {
            return String(n.prefix(1)).uppercased() + String(n.dropFirst())
        }
        return c.uppercased()
    }
    return c
}

// MARK: - filters (shared by JS plugins, LNReader plugins and Suwayomi)

enum JSONValue: Decodable {
    case string(String)
    case number(Double)
    case bool(Bool)
    case array([JSONValue])
    case object([String: JSONValue])
    case null

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null }
        else if let b = try? c.decode(Bool.self) { self = .bool(b) }
        else if let n = try? c.decode(Double.self) { self = .number(n) }
        else if let s = try? c.decode(String.self) { self = .string(s) }
        else if let a = try? c.decode([JSONValue].self) { self = .array(a) }
        else if let o = try? c.decode([String: JSONValue].self) { self = .object(o) }
        else { self = .null }
    }
}

struct FilterOption: Decodable, Hashable {
    var label: String
    var value: String

    init(label: String, value: String) {
        self.label = label
        self.value = value
    }
    enum CodingKeys: String, CodingKey { case label, value }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        label = (try? c.decode(String.self, forKey: .label)) ?? ""
        value = (try? c.decode(FlexString.self, forKey: .value))?.value ?? ""
    }
}

/// type: text | picker | checkbox | switch | xcheckbox
struct FilterDef: Identifiable, Decodable {
    var key: String
    var label: String
    var type: String
    var options: [FilterOption]? = nil
    var value: JSONValue? = nil
    var group: String? = nil
    var id: String { key }
}

enum FilterValue: Equatable {
    case text(String)
    case pick(String)
    case multi([String])
    case flag(Bool)
    case tri(include: [String], exclude: [String])

    var json: Any {
        switch self {
        case .text(let s), .pick(let s): return s
        case .multi(let a): return a
        case .flag(let b): return b
        case .tri(let i, let e): return ["include": i, "exclude": e]
        }
    }
}

extension FilterDef {
    func initial() -> FilterValue {
        switch type {
        case "text":
            if case .string(let s)? = value { return .text(s) }
            return .text("")
        case "picker":
            if case .string(let s)? = value { return .pick(s) }
            if case .number(let n)? = value { return .pick(String(Int(n))) }
            return .pick(options?.first?.value ?? "")
        case "checkbox":
            if case .array(let a)? = value {
                return .multi(a.compactMap { v -> String? in
                    if case .string(let s) = v { return s }
                    return nil
                })
            }
            return .multi([])
        case "switch":
            if case .bool(let b)? = value { return .flag(b) }
            return .flag(false)
        case "xcheckbox":
            if case .object(let o)? = value {
                func list(_ k: String) -> [String] {
                    if case .array(let a)? = o[k] {
                        return a.compactMap { v -> String? in
                            if case .string(let s) = v { return s }
                            return nil
                        }
                    }
                    return []
                }
                return .tri(include: list("include"), exclude: list("exclude"))
            }
            return .tri(include: [], exclude: [])
        default:
            return .text("")
        }
    }
}
