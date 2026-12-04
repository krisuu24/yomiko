import Foundation
import UIKit

struct LogEntry: Codable, Identifiable {
    var id = UUID()
    var date = Date()
    var level: String          // error | warning | info
    var category: String       // suwayomi | source | download | translate | import | reader
    var source: String?        // id źródła
    var operation: String?
    var message: String
    var details: String?
}

func appDocsURL() -> URL {
    FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
}

/// Dziennik błędów (bezpieczny wątkowo; zapis na dysk z opóźnieniem).
final class LogStore: ObservableObject, @unchecked Sendable {
    static let shared = LogStore()
    private let lock = NSLock()
    private var _entries: [LogEntry] = []
    private var saveWork: DispatchWorkItem?

    private static var fileURL: URL { appDocsURL().appendingPathComponent("logs.json") }

    var entries: [LogEntry] {
        lock.lock()
        defer { lock.unlock() }
        return _entries
    }

    init() {
        if let d = try? Data(contentsOf: Self.fileURL),
           let e = try? JSONDecoder().decode([LogEntry].self, from: d) {
            _entries = e
        }
    }

    func add(_ e: LogEntry) {
        lock.lock()
        _entries.insert(e, at: 0)
        if _entries.count > 300 { _entries.removeLast(_entries.count - 300) }
        let snapshot = _entries
        saveWork?.cancel()
        let work = DispatchWorkItem {
            if let d = try? JSONEncoder().encode(snapshot) { try? d.write(to: LogStore.fileURL, options: .atomic) }
        }
        saveWork = work
        lock.unlock()
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.8, execute: work)
        DispatchQueue.main.async { [weak self] in self?.objectWillChange.send() }
    }

    func clear() {
        lock.lock()
        _entries = []
        lock.unlock()
        try? FileManager.default.removeItem(at: Self.fileURL)
        DispatchQueue.main.async { [weak self] in self?.objectWillChange.send() }
    }
}

/// Zapisuje wpis w dzienniku (można wołać z dowolnego wątku).
func appLog(_ level: String, _ category: String, source: String? = nil, operation: String? = nil,
            _ message: String, details: String? = nil) {
    LogStore.shared.add(LogEntry(level: level, category: category, source: source, operation: operation,
                                 message: message, details: details))
}

func snippet(_ data: Data, _ n: Int = 700) -> String {
    if let s = String(data: data.prefix(n), encoding: .utf8) {
        return s + (data.count > n ? "… [\(data.count) bytes total]" : "")
    }
    return "<\(data.count) bytes of binary data>"
}

/// Raport diagnostyczny do wklejenia w czacie / zgłoszeniu błędu.
@MainActor
func diagnosticsReport(store: Store, entries: [LogEntry]) -> String {
    let info = Bundle.main.infoDictionary
    let ver = info?["CFBundleShortVersionString"] as? String ?? "?"
    let build = info?["CFBundleVersion"] as? String ?? "?"
    var out = "Yomiko \(ver) (build \(build)) by Krisuu24\n"
    out += "iOS \(UIDevice.current.systemVersion) · \(UIDevice.current.model)\n"
    out += "Locale: \(Locale.current.identifier)\n"
    if let s = store.suwayomi {
        out += "Suwayomi server: \(URL(string: s.url)?.host ?? s.url) (auth: \(s.username.isEmpty ? "none" : "basic"))\n"
    } else {
        out += "Suwayomi server: not configured\n"
    }
    out += "Library: \(store.library.count) titles\n"
    out += "Repositories: \(store.repos.map { $0.url }.joined(separator: ", "))\n"
    out += "Installed sources (\(store.installed.count)): "
    out += store.installed.prefix(80).map { "\($0.id) v\($0.version)" }.joined(separator: ", ") + "\n"
    out += "Generated: \(ISO8601DateFormatter().string(from: Date()))\n"
    out += "\n===== LOG (\(entries.count) entries, newest first) =====\n"
    let df = ISO8601DateFormatter()
    for e in entries {
        out += "\n[\(df.string(from: e.date))] \(e.level.uppercased()) \(e.category)"
        if let s = e.source { out += " source=\(s)" }
        if let o = e.operation { out += " op=\(o)" }
        out += "\n  \(e.message)\n"
        if let d = e.details {
            out += d.split(separator: "\n", omittingEmptySubsequences: false).map { "    " + $0 }.joined(separator: "\n") + "\n"
        }
    }
    return out
}
