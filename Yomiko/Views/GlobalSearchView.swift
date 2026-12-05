import SwiftUI

struct SearchResult: Identifiable {
    let source: InstalledSource
    var entries: [Entry] = []
    var error: String? = nil
    var errorDetail: String? = nil
    var done = false
    var id: String { source.id }
}

struct SearchLangGroup: Identifiable {
    let key: String
    let name: String
    let sources: [InstalledSource]
    var id: String { key }
}

struct GlobalSearchView: View {
    @EnvironmentObject var store: Store
    @State var query = ""
    @State var submitted = ""
    @State var results: [String: SearchResult] = [:]      // po id źródła
    @State var started: Set<String> = []
    @State var overrides: [String: Bool] = [:]            // ręczne rozwinięcia / zwinięcia grup
    @State var typeFilter = 0                             // 0 = all, 1 = manga, 2 = novels
    @State var gen = 0

    var sourcesToSearch: [InstalledSource] {
        store.installed.filter { s in
            typeFilter == 0 || (typeFilter == 1 ? s.type == .manga : s.type == .novel)
        }
    }

    /// Języki przypięte (domyślnie English) na górze, reszta alfabetycznie.
    var groups: [SearchLangGroup] {
        var dict: [String: [InstalledSource]] = [:]
        var names: [String: String] = [:]
        for s in sourcesToSearch {
            let k = langCanon(s.lang)
            dict[k, default: []].append(s)
            if names[k] == nil { names[k] = langName(s.lang) }
        }
        let pinned = store.pinnedLangs
        let keys = dict.keys.sorted { a, b in
            let ia = pinned.firstIndex(of: a)
            let ib = pinned.firstIndex(of: b)
            switch (ia, ib) {
            case (let x?, let y?): return x < y
            case (_?, nil): return true
            case (nil, _?): return false
            default: return (names[a] ?? a).localizedCaseInsensitiveCompare(names[b] ?? b) == .orderedAscending
            }
        }
        return keys.map { k in
            SearchLangGroup(key: k, name: names[k] ?? k,
                            sources: (dict[k] ?? []).sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending })
        }
    }

    var failed: [SearchResult] {
        results.values.filter { $0.error != nil }
            .sorted { $0.source.name.localizedCaseInsensitiveCompare($1.source.name) == .orderedAscending }
    }

    func isExpanded(_ key: String) -> Bool { overrides[key] ?? store.pinnedLangs.contains(key) }

    func expandedBinding(_ g: SearchLangGroup) -> Binding<Bool> {
        Binding(get: { isExpanded(g.key) },
                set: { on in
                    overrides[g.key] = on
                    // rozwinięcie grupy uruchamia wyszukiwanie w jej źródłach
                    if on, !submitted.isEmpty { startSearch(g.sources) }
                })
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker("Type", selection: $typeFilter) {
                        Text("All").tag(0)
                        Text("Manga").tag(1)
                        Text("Novels").tag(2)
                    }
                    .pickerStyle(.segmented)
                }
                if store.installed.isEmpty {
                    Text("No sources installed.").foregroundColor(.secondary)
                } else if submitted.isEmpty {
                    Text("Type a title and press search. Pinned languages (English by default) are searched right away; other languages start when you expand them.")
                        .foregroundColor(.secondary)
                } else {
                    ForEach(groups) { g in
                        Section {
                            DisclosureGroup(isExpanded: expandedBinding(g)) {
                                groupContent(g)
                            } label: {
                                groupLabel(g)
                            }
                        }
                    }
                    if !failed.isEmpty {
                        Section {
                            DisclosureGroup {
                                ForEach(failed) { r in
                                    DisclosureGroup {
                                        Text(r.errorDetail ?? r.error ?? "")
                                            .font(.footnote.monospaced())
                                            .textSelection(.enabled)
                                        Button {
                                            UIPasteboard.general.string = "\(r.source.name) (\(r.source.id)): \(r.errorDetail ?? r.error ?? "")"
                                        } label: { Label("Copy error", systemImage: "doc.on.doc") }
                                    } label: {
                                        VStack(alignment: .leading) {
                                            Text(r.source.name)
                                            Text(r.error ?? "").font(.caption).foregroundColor(.red).lineLimit(1)
                                        }
                                    }
                                }
                            } label: {
                                Label("\(failed.count) source\(failed.count == 1 ? "" : "s") failed", systemImage: "exclamationmark.triangle")
                                    .foregroundColor(.orange)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Search")
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search all sources")
            .onSubmit(of: .search) { startNewSearch() }
            .onChange(of: typeFilter) { _ in
                if !submitted.isEmpty { startNewSearch() }
            }
        }
    }

    func groupLabel(_ g: SearchLangGroup) -> some View {
        let done = g.sources.filter { results[$0.id]?.done == true }.count
        let hits = g.sources.filter { !(results[$0.id]?.entries.isEmpty ?? true) }.count
        let running = g.sources.contains { started.contains($0.id) && results[$0.id]?.done != true }
        return HStack(spacing: 6) {
            if store.pinnedLangs.contains(g.key) { Image(systemName: "pin.fill").font(.caption).foregroundColor(.orange) }
            Text("\(g.name) (\(g.sources.count))")
            Spacer()
            if running { ProgressView() }
            else if done > 0 { Text("\(hits) with results").font(.caption).foregroundColor(.secondary) }
        }
    }

    @ViewBuilder
    func groupContent(_ g: SearchLangGroup) -> some View {
        let anyStarted = g.sources.contains { started.contains($0.id) }
        if !anyStarted {
            Text("Searching…").font(.footnote).foregroundColor(.secondary)
        }
        ForEach(g.sources) { s in
            if let r = results[s.id], r.error == nil, !r.entries.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text(s.name).font(.footnote.bold()).foregroundColor(.secondary)
                    ScrollView(.horizontal, showsIndicators: false) {
                        LazyHStack(alignment: .top, spacing: 10) {
                            ForEach(r.entries) { e in
                                NavigationLink {
                                    DetailView(entry: e, type: s.type)
                                } label: {
                                    let b = store.badge(for: e)
                                    CoverCell(title: e.title, cover: e.cover, headers: store.headers(for: s.id),
                                              chapters: b?.count, locked: b?.locked ?? false)
                                        .frame(width: 100)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            } else if started.contains(s.id), results[s.id]?.done != true {
                HStack {
                    ProgressView()
                    Text(s.name).font(.footnote).foregroundColor(.secondary)
                }
            }
        }
    }

    // MARK: running searches

    func startNewSearch() {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        gen += 1
        submitted = q
        results = [:]
        started = []
        // od razu tylko języki przypięte; reszta po rozwinięciu grupy
        let immediate = groups.filter { isExpanded($0.key) }.flatMap { $0.sources }
        startSearch(immediate)
    }

    func startSearch(_ sources: [InstalledSource]) {
        let todo = sources.filter { !started.contains($0.id) }
        guard !todo.isEmpty else { return }
        for s in todo {
            started.insert(s.id)
            results[s.id] = SearchResult(source: s)
        }
        let q = submitted
        let g = gen
        var engines: [String: SourceEngine] = [:]
        for s in todo { engines[s.id] = try? store.engine(for: s.id) }
        Task { await runBatch(todo, q, g, engines) }
    }

    func runBatch(_ srcs: [InstalledSource], _ q: String, _ g: Int, _ engines: [String: SourceEngine]) async {
        await withTaskGroup(of: (String, [Entry], String?, String?).self) { group in
            var iterator = srcs.makeIterator()
            for _ in 0..<min(5, srcs.count) {
                if let s = iterator.next() {
                    let eng = engines[s.id]
                    group.addTask { await GlobalSearchView.searchOne(s, q, eng) }
                }
            }
            while let (id, entries, err, detail) = await group.next() {
                if g == gen {
                    results[id]?.entries = entries
                    results[id]?.error = err
                    results[id]?.errorDetail = detail
                    results[id]?.done = true
                }
                if let s = iterator.next() {
                    let eng = engines[s.id]
                    group.addTask { await GlobalSearchView.searchOne(s, q, eng) }
                }
            }
        }
    }

    static func searchOne(_ s: InstalledSource, _ q: String, _ eng: SourceEngine?) async -> (String, [Entry], String?, String?) {
        guard let eng = eng else {
            return (s.id, [], "Source is not available. \(checkLogsHint)", "The source file is missing or failed to load.")
        }
        do {
            let res = try await eng.search(q, 1, filters: [:])
            let entries = res.entries.prefix(15).map {
                Entry(sourceId: s.id, url: $0.url ?? "", title: $0.title, cover: $0.cover,
                      author: $0.author, summary: $0.summary)
            }
            return (s.id, Array(entries), nil, nil)
        } catch {
            return (s.id, [], error.localizedDescription, (error as? AppError)?.detail)
        }
    }
}
