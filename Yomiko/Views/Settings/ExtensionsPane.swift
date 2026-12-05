import SwiftUI

struct AvailableGroup: Identifiable {
    var repo: Repo
    var sources: [RemoteSource]
    var error: String?
    var id: String { repo.url }
}

let lnreaderRepoURL = "https://raw.githubusercontent.com/LNReader/lnreader-plugins/plugins/v3.0.0/.dist/plugins.min.json"

struct ExtensionsPane: View {
    @EnvironmentObject var store: Store
    @State var groups: [AvailableGroup] = []
    @State var showAdd = false
    @State var newURL = ""
    @State var busy: Set<String> = []
    @State var query = ""
    @State var loading = false

    var body: some View {
        List {
            // własne pole wyszukiwania – zawsze widoczne, bez przewijania
            Section {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").foregroundColor(.secondary)
                    TextField("Search extensions", text: $query)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    if !query.isEmpty {
                        Button { query = "" } label: {
                            Image(systemName: "xmark.circle.fill").foregroundColor(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            Section("Repositories") {
                ForEach(store.repos) { r in
                    VStack(alignment: .leading) {
                        Text(r.name)
                        Text(r.url).font(.caption2).foregroundColor(.secondary).lineLimit(1)
                    }
                    .contextMenu {
                        if let link = store.shareLink(forRepo: r.url) {
                            ShareLink(item: link) { Label("Share repository link", systemImage: "square.and.arrow.up") }
                        }
                        Button { UIPasteboard.general.string = r.url } label: { Label("Copy URL", systemImage: "doc.on.doc") }
                    }
                }
                .onDelete { store.repos.remove(atOffsets: $0) }
                Button("Add repository") { showAdd = true }
                Button("Add LNReader repository (novels)") {
                    Task { await add(lnreaderRepoURL) }
                }
            }

            if loading && groups.isEmpty { HStack { ProgressView(); Text("Loading repositories…") } }

            if !groups.isEmpty {
                Section("Available extensions") {
                    ForEach(groups) { g in
                        DisclosureGroup {
                            if let e = g.error { Text(e).foregroundColor(.red).font(.footnote) }
                            if query.isEmpty {
                                LangGroupsView(items: g.sources, langOf: { $0.lang }, sortKey: { $0.name }) { s in
                                    row(s, g.repo)
                                }
                            } else {
                                ForEach(filtered(g)) { s in row(s, g.repo) }
                            }
                        } label: {
                            Text("\(g.repo.name) (\(g.sources.count))")
                        }
                    }
                }
            }
        }
        .refreshable { await refresh() }
        .task { await refresh() }
        .onChange(of: store.repos) { _ in Task { await refresh() } }
        .alert("Add repository", isPresented: $showAdd) {
            TextField("https://.../index.json", text: $newURL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            Button("Add") { Task { await add(newURL); newURL = "" } }
            Button("Cancel", role: .cancel) { newURL = "" }
        }
    }

    func filtered(_ g: AvailableGroup) -> [RemoteSource] {
        g.sources.filter { $0.name.localizedCaseInsensitiveContains(query) }
    }

    func inferredType(_ s: RemoteSource, _ repo: Repo) -> SourceType {
        if let t = s.type { return t }
        return repo.url.lowercased().contains("lnreader") ? .novel : .manga
    }

    @ViewBuilder
    func row(_ s: RemoteSource, _ r: Repo) -> some View {
        let inst = store.installed.first { $0.id == s.id }
        let fav = store.isFavorite(s.id)
        HStack {
            RemoteImage(url: absoluteIcon(s.iconUrl, r), mode: .fit).frame(width: 36, height: 36).cornerRadius(8)
            VStack(alignment: .leading) {
                HStack(spacing: 4) {
                    Text(s.name)
                    if fav { Image(systemName: "star.fill").font(.caption).foregroundColor(.yellow) }
                }
                Text("\(inferredType(s, r).rawValue) · v\(s.version)")
                    .font(.caption).foregroundColor(.secondary)
            }
            Spacer()
            if busy.contains(s.id) {
                ProgressView()
            } else if let inst = inst {
                Button { store.toggleFavorite(s.id) } label: {
                    Image(systemName: fav ? "star.fill" : "star").foregroundColor(.yellow)
                }
                .buttonStyle(.borderless)
                if inst.version != s.version {
                    Button("Update") { Task { await install(s, r) } }.buttonStyle(.bordered)
                } else {
                    Button("Remove", role: .destructive) { store.uninstall(s.id) }.buttonStyle(.bordered)
                }
            } else {
                Button("Install") { Task { await install(s, r) } }.buttonStyle(.borderedProminent)
            }
        }
    }

    func absoluteIcon(_ s: String?, _ r: Repo) -> String? {
        guard let s = s, !s.isEmpty else { return nil }
        guard let base = URL(string: r.url) else { return s }
        return URL(string: s, relativeTo: base)?.absoluteURL.absoluteString ?? s
    }

    func refresh() async {
        loading = true
        defer { loading = false }
        var out: [AvailableGroup] = []
        for r in store.repos {
            do {
                let list = try await store.fetchIndex(r.url)
                out.append(AvailableGroup(repo: r, sources: list))
            } catch {
                out.append(AvailableGroup(repo: r, sources: [], error: error.localizedDescription))
                appLog("error", "source", operation: "fetchIndex", error.localizedDescription, details: "repository: \(r.url)")
            }
        }
        groups = out
    }

    func add(_ url: String) async {
        do {
            try await store.addRepo(url)
            store.message = "Repository added."
        } catch {
            store.message = error.localizedDescription
        }
    }

    func install(_ s: RemoteSource, _ r: Repo) async {
        busy.insert(s.id)
        defer { busy.remove(s.id) }
        do { try await store.install(s, indexURL: r.url, repoName: r.name) }
        catch {
            store.message = "Install failed: \(error.localizedDescription)"
            appLog("error", "source", source: s.id, operation: "install", error.localizedDescription,
                   details: "repository: \(r.url)\nsource url: \(s.url)\nversion: \(s.version)")
        }
    }
}
