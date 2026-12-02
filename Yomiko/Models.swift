import Foundation

enum SourceType: String, Codable, CaseIterable {
    case manga, novel
}

struct AppError: LocalizedError {
    let message: String
    init(_ m: String) { message = m }
    var errorDescription: String? { message }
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
    var id: String { url }
}

struct LibraryItem: Codable, Identifiable {
    var entry: Entry
    var type: SourceType
    var chapters: [Chapter]
    var read: Set<String>
    var downloaded: Set<String>
    var id: String { entry.id }
}

func stableHash(_ s: String) -> String {
    var h: UInt64 = 14695981039346656037
    for b in s.utf8 { h ^= UInt64(b); h = h &* 1099511628211 }
    return String(h, radix: 16)
}
