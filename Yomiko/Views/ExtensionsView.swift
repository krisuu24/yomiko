import SwiftUI

struct AvailableGroup: Identifiable {
    var repo: Repo
    var sources: [RemoteSource]
    var error: String?
    var id: String { repo.url }
}

struct ExtensionsView: View {
    @EnvironmentObject var store: Store
    @State var groups: [AvailableGroup] = []
    @State var showAdd = false
    @State var newURL = ""
    @State var busy: Set<String> = []

    var body: some View {
        NavigationStack {
            List {
                Section("Repositories") {
                    ForEach(store.repos) { r in
                        VStack(alignment: .leading) {
                            Text(r.name)
                            Text(r.url).font(.caption2).foregroundColor(.secondary).lineLimit(1)
                        }
                    }
                    .onDelete { store.repos.remove(atOffsets: $0) }
                    Button("Add repository") { showAdd = true }
                }
                ForEach(groups) { g in
                    Section(g.repo.name) {
                        if let e = g.error { Text(e).foregroundColor(.red).font(.footnote) }
                        ForEach(g.sources) { s in row(s, g.repo) }
                    }
                }
            }
            .navigationTitle("Extensions")
            .refreshable { await refresh() }
            .task { await refresh() }
            .onChange(of: store.repos) { _ in Task { await refresh() } }
            .alert("Add repository", isPresented: $showAdd) {
                TextField("https://.../index.json", text: $newURL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button("Add") { Task { await add() } }
                Button("Cancel", role: .cancel) { newURL = "" }
            }
        }
    }

    @ViewBuilder
    func row(_ s: RemoteSource, _ r: Repo) -> some View {
        let inst = store.installed.first { $0.id == s.id }
        HStack {
            RemoteImage(url: s.iconUrl, mode: .fit).frame(width: 36, height: 36).cornerRadius(8)
            VStack(alignment: .leading) {
                Text(s.name)
                Text("\(s.lang ?? "") · \((s.type ?? .manga).rawValue) · v\(s.version)")
                    .font(.caption).foregroundColor(.secondary)
            }
            Spacer()
            if busy.contains(s.id) {
                ProgressView()
            } else if let inst = inst {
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

    func refresh() async {
        var out: [AvailableGroup] = []
        for r in store.repos {
            do {
                let list = try await store.fetchIndex(r.url)
                out.append(AvailableGroup(repo: r, sources: list))
            } catch {
                out.append(AvailableGroup(repo: r, sources: [], error: error.localizedDescription))
            }
        }
        groups = out
    }

    func add() async {
        let u = newURL
        newURL = ""
        do { try await store.addRepo(u) } catch { store.message = error.localizedDescription }
    }

    func install(_ s: RemoteSource, _ r: Repo) async {
        busy.insert(s.id)
        defer { busy.remove(s.id) }
        do { try await store.install(s, indexURL: r.url) }
        catch { store.message = "Install failed: \(error.localizedDescription)" }
    }
}
