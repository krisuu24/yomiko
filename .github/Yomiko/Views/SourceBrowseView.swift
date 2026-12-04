import SwiftUI

struct SourceBrowseView: View {
    @EnvironmentObject var store: Store
    let source: InstalledSource
    @State var entries: [Entry] = []
    @State var page = 1
    @State var hasNext = true
    @State var loading = false
    @State var query = ""
    @State var submitted = ""
    @State var error: String?
    @State var gen = 0
    @State var defs: [FilterDef] = []
    @State var filters: [String: FilterValue] = [:]
    @State var showFilters = false
    let columns = [GridItem(.adaptive(minimum: 105), spacing: 10)]

    var activeFilters: Int {
        defs.filter { d in
            if let v = filters[d.key] { return v != d.initial() }
            return false
        }.count
    }

    var body: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(entries) { e in
                    NavigationLink {
                        DetailView(entry: e, type: source.type)
                    } label: {
                        let b = store.badge(for: e)
                        CoverCell(title: e.title, cover: e.cover, headers: store.headers(for: source.id),
                                  chapters: b?.count, locked: b?.locked ?? false)
                    }
                    .buttonStyle(.plain)
                    .onAppear {
                        if e.id == entries.last?.id { Task { await loadMore() } }
                    }
                }
            }
            .padding()
            if loading { ProgressView().padding() }
            if let error = error { Text(error).foregroundColor(.red).font(.footnote).padding() }
        }
        .navigationTitle(source.name)
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search \(source.name)")
        .onSubmit(of: .search) { submitted = query; Task { await reload() } }
        .onChange(of: query) { q in
            if q.isEmpty && !submitted.isEmpty { submitted = ""; Task { await reload() } }
        }
        .toolbar {
            if !defs.isEmpty {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { showFilters = true } label: {
                        Image(systemName: activeFilters > 0
                              ? "line.3.horizontal.decrease.circle.fill"
                              : "line.3.horizontal.decrease.circle")
                    }
                }
            }
        }
        .sheet(isPresented: $showFilters) {
            FilterSheet(defs: defs, values: $filters) { Task { await reload() } }
        }
        .task {
            if let eng = try? store.engine(for: source.id) {
                defs = (try? await eng.loadFilters()) ?? []
            }
            if entries.isEmpty { await reload() }
        }
    }

    func reload() async {
        gen += 1
        entries = []; page = 1; hasNext = true; loading = false; error = nil
        await loadMore()
    }

    func loadMore() async {
        guard !loading, hasNext else { return }
        loading = true
        let g = gen
        let p = page
        do {
            let eng = try store.engine(for: source.id)
            let res: ListDTO
            if submitted.isEmpty { res = try await eng.popular(p, filters: filters) }
            else { res = try await eng.search(submitted, p, filters: filters) }
            guard g == gen else { return }
            let known = Set(entries.map { $0.id })
            let new = res.entries.map {
                Entry(sourceId: source.id, url: $0.url ?? "", title: $0.title, cover: $0.cover,
                      author: $0.author, summary: $0.summary)
            }.filter { !known.contains($0.id) }
            entries.append(contentsOf: new)
            hasNext = (res.hasNext ?? !res.entries.isEmpty) && !new.isEmpty
            page = p + 1
            loading = false
        } catch {
            guard g == gen else { return }
            self.error = error.localizedDescription
            hasNext = false
            loading = false
        }
    }
}
