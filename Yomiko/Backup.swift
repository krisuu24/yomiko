import SwiftUI
import UniformTypeIdentifiers

/// Własny format kopii zapasowej Yomiko (JSON, rozszerzenie .yomiko).
struct YomikoBackup: Codable {
    var format = "yomiko-backup"
    var version = 1
    var exportedAt = Date()
    var app: String? = nil
    var library: [LibraryItem]
    var progress: [String: ReadProgress]
    var repos: [Repo]
    var sources: [InstalledSource]
    var favoriteSources: [String]
    var pinnedLangs: [String]
    var collections: [LibraryCollection]? = nil
    var readerOverrides: [String: String]? = nil
    var history: [HistoryItem]? = nil
}

struct BackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.data] }
    var data: Data

    init(data: Data) { self.data = data }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

extension Store {
    /// Kopia: biblioteka (z postępem czytania), repozytoria, ulubione, przypięte języki, lista źródeł.
    /// Bez haseł i bez pobranych plików.
    func makeBackup() -> Data {
        let info = Bundle.main.infoDictionary
        var b = YomikoBackup(
            library: library.map { item in
                var it = item
                it.downloaded = []
                return it
            },
            progress: progress,
            repos: repos,
            sources: installed,
            favoriteSources: Array(favoriteSources).sorted(),
            pinnedLangs: pinnedLangs)
        b.collections = collections
        b.readerOverrides = readerOverrides
        b.history = history
        b.app = "Yomiko \(info?["CFBundleShortVersionString"] as? String ?? "?")"
        let enc = JSONEncoder()
        enc.outputFormatting = [.sortedKeys]
        enc.dateEncodingStrategy = .iso8601
        return (try? enc.encode(b)) ?? Data()
    }

    func restoreBackup(_ data: Data) throws -> String {
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        let b: YomikoBackup
        do { b = try dec.decode(YomikoBackup.self, from: data) }
        catch { throw AppError("This file is not a valid Yomiko backup.") }
        guard b.format == "yomiko-backup" else { throw AppError("This file is not a Yomiko backup.") }

        var added = 0
        var merged = 0
        var lib = library
        for item in b.library {
            if let i = lib.firstIndex(where: { $0.id == item.id }) {
                lib[i].read.formUnion(item.read)
                merged += 1
            } else {
                var it = item
                it.downloaded = []
                lib.append(it)
                added += 1
            }
        }
        library = lib
        for (k, v) in b.progress {
            if let cur = progress[k], cur.updated >= v.updated { continue }
            progress[k] = v
        }
        flushProgress()
        for r in b.repos where !repos.contains(where: { $0.url == r.url }) { repos.append(r) }
        favoriteSources.formUnion(b.favoriteSources)
        for l in b.pinnedLangs where !pinnedLangs.contains(l) { pinnedLangs.append(l) }
        for c in b.collections ?? [] where !collections.contains(where: { $0.id == c.id }) { collections.append(c) }
        for (k, v) in b.readerOverrides ?? [:] where readerOverrides[k] == nil { readerOverrides[k] = v }
        if let h = b.history {
            let have = Set(history.map { $0.id })
            history = (history + h.filter { !have.contains($0.id) }).sorted { $0.date > $1.date }
            if history.count > 400 { history.removeLast(history.count - 400) }
            flushHistory()
        }

        let missing = b.sources.filter { s in
            (s.origin ?? "") != "Suwayomi" && !installed.contains(where: { $0.id == s.id })
        }
        var msg = "Restored \(added) new title\(added == 1 ? "" : "s"), merged \(merged), repositories: \(b.repos.count)."
        if !missing.isEmpty {
            msg += "\nReinstall \(missing.count) source\(missing.count == 1 ? "" : "s") in Settings → Extensions: "
            msg += missing.prefix(12).map { $0.name }.joined(separator: ", ")
            if missing.count > 12 { msg += "…" }
        }
        if b.sources.contains(where: { ($0.origin ?? "") == "Suwayomi" }) && suwayomi == nil {
            msg += "\nConnect to your Suwayomi server again (Settings → Suwayomi)."
        }
        return msg
    }
}
