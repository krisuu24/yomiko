import Foundation

// MARK: - minimal protobuf reader (enough for Mihon / Tachiyomi backups)

struct MihonChapter {
    var url = ""
    var name = ""
    var read = false
    var number: Float = -1
}

struct MihonManga {
    var source: Int64 = 0
    var url = ""
    var title = ""
    var author = ""
    var description = ""
    var favorite = true
    var chapters: [MihonChapter] = []
}

struct MihonBackup {
    var manga: [MihonManga] = []
    var sourceNames: [Int64: String] = [:]
}

struct ProtoReader {
    private let data: [UInt8]
    private var pos = 0

    init(_ d: [UInt8]) { data = d }

    mutating func varint() throws -> UInt64 {
        var result: UInt64 = 0
        var shift: UInt64 = 0
        while true {
            guard pos < data.count, shift < 64 else { throw AppError("Corrupted backup (bad varint)") }
            let b = data[pos]
            pos += 1
            result |= UInt64(b & 0x7F) << shift
            if b & 0x80 == 0 { return result }
            shift += 7
        }
    }

    mutating func tag() throws -> (Int, Int)? {
        if pos >= data.count { return nil }
        let v = try varint()
        return (Int(v >> 3), Int(v & 7))
    }

    mutating func lengthDelimited() throws -> [UInt8] {
        let raw = try varint()
        guard raw <= UInt64(data.count - pos) else { throw AppError("Corrupted backup (bad length)") }
        let n = Int(raw)
        let out = Array(data[pos..<pos + n])
        pos += n
        return out
    }

    mutating func fixed32() throws -> UInt32 {
        guard pos + 4 <= data.count else { throw AppError("Corrupted backup (bad fixed32)") }
        var v: UInt32 = 0
        for i in 0..<4 { v |= UInt32(data[pos + i]) << UInt32(8 * i) }
        pos += 4
        return v
    }

    mutating func skip(_ wire: Int) throws {
        switch wire {
        case 0: _ = try varint()
        case 1:
            guard pos + 8 <= data.count else { throw AppError("Corrupted backup") }
            pos += 8
        case 2: _ = try lengthDelimited()
        case 5: _ = try fixed32()
        default: throw AppError("Unsupported protobuf wire type \(wire)")
        }
    }
}

enum MihonParser {
    static func text(_ b: [UInt8]) -> String { String(decoding: b, as: UTF8.self) }

    /// .tachibk / .proto.gz (gzip) albo surowy protobuf
    static func decodeContainer(_ d: Data) throws -> Data {
        let b = [UInt8](d)
        if b.count > 2, b[0] == 0x1f, b[1] == 0x8b { return try gunzip(b) }
        return d
    }

    static func gunzip(_ b: [UInt8]) throws -> Data {
        guard b.count > 18, b[2] == 8 else { throw AppError("Unsupported compression in the backup file") }
        let flg = b[3]
        var p = 10
        if flg & 4 != 0 {
            guard p + 2 <= b.count else { throw AppError("Corrupted gzip header") }
            p += 2 + (Int(b[p]) | (Int(b[p + 1]) << 8))
        }
        if flg & 8 != 0 { while p < b.count, b[p] != 0 { p += 1 }; p += 1 }
        if flg & 16 != 0 { while p < b.count, b[p] != 0 { p += 1 }; p += 1 }
        if flg & 2 != 0 { p += 2 }
        guard p < b.count - 8 else { throw AppError("Corrupted gzip data") }
        let deflated = Data(b[p..<(b.count - 8)])
        do {
            return try (deflated as NSData).decompressed(using: .zlib) as Data
        } catch {
            throw AppError("Could not decompress the backup: \(error.localizedDescription)")
        }
    }

    static func parse(_ file: Data) throws -> MihonBackup {
        let raw = try decodeContainer(file)
        var r = ProtoReader([UInt8](raw))
        var out = MihonBackup()
        while let (f, w) = try r.tag() {
            if f == 1 && w == 2 {
                out.manga.append(try parseManga(try r.lengthDelimited()))
            } else if f == 101 && w == 2 {
                var sr = ProtoReader(try r.lengthDelimited())
                var name = ""
                var id: Int64 = 0
                while let (sf, sw) = try sr.tag() {
                    if sf == 1 && sw == 2 { name = text(try sr.lengthDelimited()) }
                    else if sf == 2 && sw == 0 { id = Int64(bitPattern: try sr.varint()) }
                    else { try sr.skip(sw) }
                }
                out.sourceNames[id] = name
            } else {
                try r.skip(w)
            }
        }
        return out
    }

    static func parseManga(_ bytes: [UInt8]) throws -> MihonManga {
        var m = MihonManga()
        var r = ProtoReader(bytes)
        while let (f, w) = try r.tag() {
            switch (f, w) {
            case (1, 0): m.source = Int64(bitPattern: try r.varint())
            case (2, 2): m.url = text(try r.lengthDelimited())
            case (3, 2): m.title = text(try r.lengthDelimited())
            case (5, 2): m.author = text(try r.lengthDelimited())
            case (6, 2): m.description = text(try r.lengthDelimited())
            case (16, 2): m.chapters.append(try parseChapter(try r.lengthDelimited()))
            case (100, 0): m.favorite = try r.varint() != 0
            default: try r.skip(w)
            }
        }
        return m
    }

    static func parseChapter(_ bytes: [UInt8]) throws -> MihonChapter {
        var c = MihonChapter()
        var r = ProtoReader(bytes)
        while let (f, w) = try r.tag() {
            switch (f, w) {
            case (1, 2): c.url = text(try r.lengthDelimited())
            case (2, 2): c.name = text(try r.lengthDelimited())
            case (4, 0): c.read = try r.varint() != 0
            case (9, 5): c.number = Float(bitPattern: try r.fixed32())
            default: try r.skip(w)
            }
        }
        return c
    }
}

func normalizeTitle(_ s: String) -> String {
    let folded = s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
    return String(String.UnicodeScalarView(folded.unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) }))
}

// MARK: - importer: Mihon library -> Yomiko library (through the connected Suwayomi server)

@MainActor
final class MihonImporter: ObservableObject {
    @Published var running = false
    @Published var done = 0
    @Published var total = 0
    @Published var summary: String?
    @Published var problems: [String] = []

    enum Outcome {
        case ok(LibraryItem)
        case notFound(String)
        case failed(String, String)
    }

    func run(data: Data, store: Store) async {
        guard !running else { return }
        summary = nil
        problems = []
        done = 0
        total = 0
        guard store.suwayomi != nil else {
            store.message = "Connect to your Suwayomi server first (Settings → Suwayomi). Mihon sources are served through it."
            return
        }
        let backup: MihonBackup
        do { backup = try MihonParser.parse(data) }
        catch {
            store.message = "Can't read this backup: \(error.localizedDescription)"
            appLog("error", "import", operation: "mihon-parse", error.localizedDescription,
                   details: "file size: \(data.count) bytes\nfirst bytes: \([UInt8](data.prefix(8)).map { String($0, radix: 16) }.joined(separator: " "))")
            return
        }
        running = true
        defer { running = false }

        let favs = backup.manga.filter { $0.favorite }
        total = favs.count
        var missingSources: [Int64: Int] = [:]
        var jobs: [(MihonManga, String, SourceEngine)] = []
        for m in favs {
            let key = "suwayomi:\(m.source)"
            if store.installed.contains(where: { $0.id == key }), let eng = try? store.engine(for: key) {
                jobs.append((m, key, eng))
            } else {
                missingSources[m.source, default: 0] += 1
                done += 1
            }
        }

        var imported = 0
        var merged = 0
        var notFound = 0
        var failedCount = 0
        var idx = 0
        while idx < jobs.count {
            let batch = Array(jobs[idx..<min(idx + 4, jobs.count)])
            idx += batch.count
            let outcomes: [Outcome] = await withTaskGroup(of: Outcome.self) { group in
                for (m, key, eng) in batch {
                    group.addTask { await MihonImporter.importOne(m, key, eng) }
                }
                var out: [Outcome] = []
                for await o in group { out.append(o) }
                return out
            }
            var lib = store.library
            for o in outcomes {
                done += 1
                switch o {
                case .ok(let item):
                    if let i = lib.firstIndex(where: { $0.id == item.id }) {
                        lib[i].read.formUnion(item.read)
                        merged += 1
                    } else {
                        lib.append(item)
                        imported += 1
                    }
                case .notFound(let t):
                    notFound += 1
                    problems.append("Not found on the server: \(t)")
                case .failed(let t, let e):
                    failedCount += 1
                    problems.append("\(t): \(e)")
                }
            }
            store.library = lib
        }

        var missingTitles = 0
        for (src, n) in missingSources.sorted(by: { $0.value > $1.value }) {
            missingTitles += n
            problems.insert("Source missing on the server: \(backup.sourceNames[src] ?? String(src)) (\(n) title\(n == 1 ? "" : "s")). Install its extension in Suwayomi and import again.", at: 0)
        }
        summary = "Imported \(imported), merged \(merged), not found \(notFound), failed \(failedCount), skipped (missing source) \(missingTitles)."
        appLog(failedCount + notFound + missingTitles > 0 ? "warning" : "info", "import", operation: "mihon-import",
               summary ?? "", details: problems.prefix(60).joined(separator: "\n"))
    }

    nonisolated static func importOne(_ m: MihonManga, _ key: String, _ eng: SourceEngine) async -> Outcome {
        do {
            let res = try await eng.search(m.title, 1, filters: [:])
            let norm = normalizeTitle(m.title)
            guard let hit = res.entries.first(where: { normalizeTitle($0.title) == norm }),
                  let url = hit.url else { return .notFound(m.title) }
            let ch = try await eng.chapters(url)

            var readNums = Set<Int>()
            var readNames = Set<String>()
            for c in m.chapters where c.read {
                if c.number >= 0 { readNums.insert(Int((Double(c.number) * 1000).rounded())) }
                else { readNames.insert(normalizeTitle(c.name)) }
            }
            var chapters: [Chapter] = []
            var read = Set<String>()
            for c in ch {
                chapters.append(Chapter(url: c.url, name: c.name, date: c.date, number: c.number, locked: c.locked))
                var isRead = false
                if let n = c.number, n >= 0, readNums.contains(Int((n * 1000).rounded())) { isRead = true }
                if !isRead, readNames.contains(normalizeTitle(c.name)) { isRead = true }
                if isRead { read.insert(c.url) }
            }
            let entry = Entry(sourceId: key, url: url, title: hit.title, cover: hit.cover,
                              author: hit.author ?? (m.author.isEmpty ? nil : m.author),
                              summary: hit.summary ?? (m.description.isEmpty ? nil : m.description))
            return .ok(LibraryItem(entry: entry, type: .manga, chapters: chapters, read: read, downloaded: []))
        } catch {
            return .failed(m.title, error.localizedDescription)
        }
    }
}
