import SwiftUI

struct SearchResult: Identifiable {
    let source: InstalledSource
    var entries: [Entry] = []
    var error: String? = nil
    var done = false
    var id: String { source.id }
}

struct GlobalSearchView: View {
    @EnvironmentObject var store: Store
    @State var query = ""
    @State var results: [SearchResult] = []
    @State var typeFilter = 0          // 0 = all, 1 = manga, 2 = novels
    @State var running = false
    @State var searched = false
    @State var gen = 0

    var sourcesToSearch: [InstalledSource] {
        store.installed.filter { s in
            typeFilter == 0 || (typeFilter == 1 ? s.type == .manga : s.type == .novel)
        }
    }

    var visible: [SearchResult] {
        results.filter { !$0.entries.isEmpty || $0.error != nil || !$0.done }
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
                } else if !searched {
                    Text("Type a title and press search to query all \(sourcesToSearch.count) installed sources at once.")
                        .foregroundColor(.secondary)
                } else {
                    Section {
                        HStack {
                            if running { ProgressView() }
                            let withHits = results.filter { !$0.entries.isEmpty }.count
                            Text("\(results.filter { $0.done }.count)/\(results.count) sources searched · \(withHits) with results")
                                .font(.footnote).foregroundColor(.secondary)
                        }
                    }
                }
                ForEach(visible) { r in
                    Section {
                        if let e = r.error {
                            Text(e).font(.footnote).foregroundColor(.red)
                        } else if !r.done {
                            ProgressView()
                        } else {
                            ScrollView(.horizontal, showsIndicators: false) {
                                LazyHStack(alignment: .top, spacing: 10) {
                                    ForEach(r.entries) { e in
                                        NavigationLink {
                                            DetailView(entry: e, type: r.source.type)
                                        } label: {
                                            CoverCell(title: e.title, cover: e.cover,
                                                      headers: store.headers(for: r.source.id))
                                                .frame(width: 100)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                                .padding(.vertical, 4)
                            }
                        }
                    } header: {
                        Text("\(r.source.name) · \(langName(r.source.lang))")
                    }
                }
            }
            .navigationTitle("Search")
            .searchable(text: $query, prompt: "Search all sources")
            .onSubmit(of: .search) { Task { await run() } }
            .onChange(of: typeFilter) { _ in
                if searched && !query.isEmpty { Task { await run() } }
            }
        }
    }

    func run() async {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        let srcs = sourcesToSearch
        gen += 1
        let g = gen
        searched = true
        running = true
        results = srcs.map { SearchResult(source: $0) }

        // silniki pobieramy tutaj (wątek główny), a zapytania lecą równolegle (maks. 5 naraz)
        var engines: [Int: SourceEngine] = [:]
        for (i, s) in srcs.enumerated() { engines[i] = try? store.engine(for: s.id) }

        await withTaskGroup(of: (Int, [Entry], String?).self) { group in
            var iterator = srcs.enumerated().makeIterator()
            for _ in 0..<min(5, srcs.count) {
                if let (i, s) = iterator.next() {
                    let eng = engines[i]
                    group.addTask { await GlobalSearchView.searchOne(i, s, q, eng) }
                }
            }
            while let (i, entries, err) = await group.next() {
                if g == gen, i < results.count {
                    results[i].entries = entries
                    results[i].error = err
                    results[i].done = true
                }
                if let (j, s) = iterator.next() {
                    let eng = engines[j]
                    group.addTask { await GlobalSearchView.searchOne(j, s, q, eng) }
                }
            }
        }
        if g == gen { running = false }
    }

    static func searchOne(_ i: Int, _ s: InstalledSource, _ q: String, _ eng: SourceEngine?) async -> (Int, [Entry], String?) {
        guard let eng = eng else { return (i, [], "Source is not available") }
        do {
            let res = try await eng.search(q, 1, filters: [:])
            let entries = res.entries.prefix(15).map {
                Entry(sourceId: s.id, url: $0.url ?? "", title: $0.title, cover: $0.cover,
                      author: $0.author, summary: $0.summary)
            }
            return (i, Array(entries), nil)
        } catch {
            return (i, [], error.localizedDescription)
        }
    }
}
