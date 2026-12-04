import Foundation
import SwiftUI

@MainActor
final class Store: ObservableObject {
    @Published var repos: [Repo] = [] { didSet { Self.save(repos, "repos.json") } }
    @Published var installed: [InstalledSource] = [] { didSet { Self.save(installed, "installed.json") } }
    @Published var library: [LibraryItem] = [] { didSet { Self.save(library, "library.json") } }
    @Published var message: String?
    @Published var updating = false
    /// Postęp czytania (nie publikowany, żeby przewijanie nie odświeżało całego UI).
    var progress: [String: ReadProgress] = [:]
    var chapterInfo: [String: ChapterInfo] = [:]
    private var progressSaveTask: Task<Void, Never>?
    @Published var favoriteSources: Set<String> = [] {
        didSet { Self.save(Array(favoriteSources).sorted(), "favorites.json") }
    }
    @Published var pinnedLangs: [String] = ["English"] {
        didSet { Self.save(pinnedLangs, "pinned_langs.json") }
    }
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
        if let p: [String: ReadProgress] = Self.load("progress.json") { progress = p }
        if let ci: [String: ChapterInfo] = Self.load("chapter_info.json") { chapterInfo = ci }
        let favs: [String]? = Self.load("favorites.json")
        favoriteSources = Set(favs ?? [])
        if let pinned: [String] = Self.load("pinned_langs.json") { pinnedLangs = pinned }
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

    func install(_ r: RemoteSource, indexURL: String, repoName: String) async throws {
        guard let base = URL(string: indexURL),
              let u = URL(string: r.url, relativeTo: base)?.absoluteURL else { throw AppError("Bad source URL") }
        let (data, _) = try await URLSession.shared.data(for: URLRequest(url: u, cachePolicy: .reloadIgnoringLocalCacheData))
        guard let code = String(data: data, encoding: .utf8) else { throw AppError("Source file is not valid text") }
        try code.write(to: fileURL(r.id), atomically: true, encoding: .utf8)
        engines[r.id] = nil
        let isLN = code.contains("popularNovels")   // wtyczka w formacie LNReader
        let inst = InstalledSource(id: r.id, name: r.name, lang: r.lang, version: r.version,
                                   type: isLN ? .novel : (r.type ?? .manga),
                                   iconUrl: absoluteIcon(r.iconUrl, base: base), site: r.site, origin: repoName)
        installed.removeAll { $0.id == r.id }
        installed.append(inst)
    }

    private func absoluteIcon(_ s: String?, base: URL) -> String? {
        guard let s = s, !s.isEmpty else { return nil }
        return URL(string: s, relativeTo: base)?.absoluteURL.absoluteString ?? s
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
        e.label = id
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
                                   version: "server", type: .manga, iconUrl: eng.absolute(s.iconUrl), site: nil,
                                   origin: "Suwayomi")
        }
        installed.removeAll { $0.id.hasPrefix("suwayomi:") }
        installed.append(contentsOf: items)
    }

    // MARK: reading progress & chapter info

    private func pkey(_ entryId: String, _ chapterURL: String) -> String { entryId + "||" + chapterURL }

    func progressFor(_ entryId: String, _ chapterURL: String) -> ReadProgress? {
        progress[pkey(entryId, chapterURL)]
    }

    func setProgress(_ entryId: String, _ chapterURL: String, page: Int, frac: Double, total: Int) {
        progress[pkey(entryId, chapterURL)] = ReadProgress(page: page, frac: frac, total: total, updated: Date())
        progressSaveTask?.cancel()
        progressSaveTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            if !Task.isCancelled { self?.flushProgress() }
        }
    }

    func flushProgress() {
        Self.save(progress, "progress.json")
    }

    func clearProgress(_ entryId: String, _ chapterURLs: [String]) {
        for u in chapterURLs { progress.removeValue(forKey: pkey(entryId, u)) }
        flushProgress()
    }

    /// Zapamiętuje liczbę rozdziałów i informację o zablokowanych (do plakietek na okładkach).
    func noteChapters(_ entryId: String, _ ch: [Chapter]) {
        chapterInfo[entryId] = ChapterInfo(count: ch.count, locked: ch.contains(where: chapterLocked))
        Self.save(chapterInfo, "chapter_info.json")
    }

    /// (liczba rozdziałów, czy są zablokowane) – z biblioteki albo z pamięci podręcznej.
    func badge(for entry: Entry) -> (count: Int, locked: Bool)? {
        if let it = item(entry.id), !it.chapters.isEmpty {
            return (it.chapters.count, it.chapters.contains(where: chapterLocked))
        }
        if let ci = chapterInfo[entry.id] { return (ci.count, ci.locked) }
        return nil
    }

    // MARK: favourites & pinned languages

    func isFavorite(_ id: String) -> Bool { favoriteSources.contains(id) }

    func toggleFavorite(_ id: String) {
        if favoriteSources.contains(id) { favoriteSources.remove(id) } else { favoriteSources.insert(id) }
    }

    func togglePinned(_ key: String) {
        if let i = pinnedLangs.firstIndex(of: key) { pinnedLangs.remove(at: i) } else { pinnedLangs.append(key) }
    }

    // MARK: library
    func item(_ id: String) -> LibraryItem? { library.first { $0.id == id } }

    func toggleLibrary(_ e: Entry, type: SourceType, chapters: [Chapter]) {
        if let i = library.firstIndex(where: { $0.id == e.id }) {
            library.remove(at: i)
            try? FileManager.default.removeItem(at: entryDir(e))   // pobrane pliki usuwanego tytułu
        } else {
            library.append(LibraryItem(entry: e, type: type, chapters: chapters, read: [], downloaded: []))
        }
    }

    func setRead(_ id: String, urls: [String], read: Bool) {
        update(id) {
            if read {
                $0.read.formUnion(urls)
                $0.fresh?.subtract(urls)
            } else {
                $0.read.subtract(urls)
            }
        }
    }

    /// Oznacza wszystkie rozdziały wszystkich tytułów w bibliotece jako przeczytane / nieprzeczytane.
    func setAllRead(_ read: Bool) {
        library = library.map { item in
            var it = item
            it.read = read ? Set(it.chapters.map { $0.url }) : []
            if read { it.fresh = nil }
            return it
        }
    }

    func update(_ id: String, _ f: (inout LibraryItem) -> Void) {
        if let i = library.firstIndex(where: { $0.id == id }) {
            var it = library[i]
            f(&it)
            library[i] = it
        }
    }

    // MARK: updates (NEW)

    /// Zapisuje świeżą listę rozdziałów; rozdziały, których wcześniej nie było, dostają znacznik NEW.
    @discardableResult
    func applyChapters(_ id: String, _ ch: [Chapter], entry: Entry? = nil) -> Int {
        var added = 0
        update(id) { it in
            if let e = entry { it.entry = e }
            let old = Set(it.chapters.map { $0.url })
            if !old.isEmpty {
                let newOnes = ch.map { $0.url }.filter { !old.contains($0) }
                added = newOnes.count
                var f = it.fresh ?? []
                f.formUnion(newOnes)
                it.fresh = f.subtracting(it.read)
            }
            it.chapters = ch
        }
        return added
    }

    /// Odświeża listy rozdziałów wszystkich tytułów w bibliotece (3 naraz).
    func checkUpdates() async {
        if updating { return }
        let items = library
        guard !items.isEmpty else { return }
        updating = true
        var engs: [Int: SourceEngine] = [:]
        for (i, it) in items.enumerated() { engs[i] = try? engine(for: it.entry.sourceId) }

        let results: [(Int, [Chapter]?)] = await withTaskGroup(of: (Int, [Chapter]?).self) { group in
            var iterator = items.enumerated().makeIterator()
            for _ in 0..<min(3, items.count) {
                if let (i, it) = iterator.next() {
                    let eng = engs[i]
                    let url = it.entry.url
                    group.addTask {
                        guard let eng = eng, let ch = try? await eng.chapters(url) else { return (i, nil) }
                        return (i, ch.map { Chapter(url: $0.url, name: $0.name, date: $0.date, number: $0.number, locked: $0.locked) })
                    }
                }
            }
            var out: [(Int, [Chapter]?)] = []
            while let r = await group.next() {
                out.append(r)
                if let (i, it) = iterator.next() {
                    let eng = engs[i]
                    let url = it.entry.url
                    group.addTask {
                        guard let eng = eng, let ch = try? await eng.chapters(url) else { return (i, nil) }
                        return (i, ch.map { Chapter(url: $0.url, name: $0.name, date: $0.date, number: $0.number, locked: $0.locked) })
                    }
                }
            }
            return out
        }

        var found = 0
        for (i, ch) in results {
            if let ch = ch, !ch.isEmpty { found += applyChapters(items[i].id, ch) }
        }
        updating = false
        message = found > 0 ? "Found \(found) new chapter\(found == 1 ? "" : "s")." : "No new chapters."
    }

    // MARK: downloads

    func entryDir(_ e: Entry) -> URL {
        Self.docs.appendingPathComponent("downloads/\(stableHash(e.id))", isDirectory: true)
    }

    func deleteAllDownloads(_ e: Entry) {
        try? FileManager.default.removeItem(at: entryDir(e))
        update(e.id) { $0.downloaded = [] }
    }

    func chapterDir(_ e: Entry, _ c: Chapter) -> URL {
        Self.docs.appendingPathComponent("downloads/\(stableHash(e.id))/\(stableHash(c.url))", isDirectory: true)
    }

    func isDownloaded(_ e: Entry, _ c: Chapter) -> Bool {
        item(e.id)?.downloaded.contains(c.url) ?? false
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
