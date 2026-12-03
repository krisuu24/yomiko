import SwiftUI

struct AvailableGroup: Identifiable {
    var repo: Repo
    var sources: [RemoteSource]
    var error: String?
    var id: String { repo.url }
}

let lnreaderRepoURL = "https://raw.githubusercontent.com/LNReader/lnreader-plugins/plugins/v3.0.0/.dist/plugins.min.json"

struct ExtensionsView: View {
    @EnvironmentObject var store: Store
    @State var groups: [AvailableGroup] = []
    @State var showAdd = false
    @State var newURL = ""
    @State var busy: Set<String> = []
    @State var showSuwayomi = false
    @State var query = ""

    var body: some View {
        NavigationStack {
            List {
                Section("Suwayomi server (Mihon extensions)") {
                    if let s = store.suwayomi {
                        Text(s.url).font(.footnote).foregroundColor(.secondary)
                        Button("Refresh sources") {
                            Task {
                                do { try await store.refreshSuwayomi(); store.message = "Sources refreshed." }
                                catch { store.message = error.localizedDescription }
                            }
                        }
                        Button("Disconnect", role: .destructive) { store.disconnectSuwayomi() }
                    } else {
                        Button("Connect to Suwayomi server") { showSuwayomi = true }
                    }
                }

                Section("Repositories") {
                    ForEach(store.repos) { r in
                        VStack(alignment: .leading) {
                            Text(r.name)
                            Text(r.url).font(.caption2).foregroundColor(.secondary).lineLimit(1)
                        }
                    }
                    .onDelete { store.repos.remove(atOffsets: $0) }
                    Button("Add repository") { showAdd = true }
                    Button("Add LNReader repository (novels)") {
                        Task { await add(lnreaderRepoURL) }
                    }
                }

                if !groups.isEmpty {
                    Section("Available extensions") {
                        ForEach(groups) { g in
                            DisclosureGroup {
                                if let e = g.error { Text(e).foregroundColor(.red).font(.footnote) }
                                if query.isEmpty {
                                    ForEach(langs(of: g), id: \.self) { l in
                                        let inLang = g.sources.filter { langName($0.lang) == l }
                                        DisclosureGroup {
                                            ForEach(inLang) { s in row(s, g.repo) }
                                        } label: {
                                            Text("\(l) (\(inLang.count))")
                                        }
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
            .navigationTitle("Extensions")
            .searchable(text: $query, prompt: "Search extensions")
            .sheet(isPresented: $showSuwayomi) {
                SuwayomiConnectView().environmentObject(store)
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
    }

    func langs(of g: AvailableGroup) -> [String] {
        Array(Set(g.sources.map { langName($0.lang) })).sorted()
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
        HStack {
            RemoteImage(url: absoluteIcon(s.iconUrl, r), mode: .fit).frame(width: 36, height: 36).cornerRadius(8)
            VStack(alignment: .leading) {
                Text(s.name)
                Text("\(inferredType(s, r).rawValue) · v\(s.version)")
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

    func absoluteIcon(_ s: String?, _ r: Repo) -> String? {
        guard let s = s, !s.isEmpty else { return nil }
        guard let base = URL(string: r.url) else { return s }
        return URL(string: s, relativeTo: base)?.absoluteURL.absoluteString ?? s
    }

    func refresh() async {
        if store.suwayomi != nil { try? await store.refreshSuwayomi() }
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
        catch { store.message = "Install failed: \(error.localizedDescription)" }
    }
}

struct SuwayomiConnectView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    @State var url = "http://"
    @State var user = ""
    @State var pass = ""
    @State var busy = false
    @State var err: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Server URL", text: $url)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    TextField("Username (optional)", text: $user)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    SecureField("Password", text: $pass)
                } footer: {
                    Text("Address of your Suwayomi-Server, e.g. http://192.168.1.10:4567 or https://example.com/suwayomi. Leave username and password empty if the server has no authentication. Only basic auth is supported.")
                }
                if let err = err { Text(err).foregroundColor(.red).font(.footnote) }
                Button {
                    Task { await connect() }
                } label: {
                    if busy { ProgressView() } else { Text("Connect") }
                }
                .disabled(busy || url.count < 8)
            }
            .navigationTitle("Suwayomi server")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
        }
    }

    func connect() async {
        busy = true
        err = nil
        defer { busy = false }
        do {
            try await store.connectSuwayomi(url: url, user: user, password: pass)
            dismiss()
        } catch {
            err = error.localizedDescription
        }
    }
}
