import SwiftUI

struct SuwayomiPane: View {
    @EnvironmentObject var store: Store
    @State var showConnect = false
    @State var testing = false
    @State var testResult: String?

    var body: some View {
        List {
            Section("Server") {
                if let s = store.suwayomi {
                    LabeledContent("Address", value: s.url)
                    LabeledContent("Login", value: s.username.isEmpty ? "none" : s.username)
                    LabeledContent("Sources", value: "\(store.installed.filter { $0.id.hasPrefix("suwayomi:") }.count)")
                    Button {
                        Task { await test() }
                    } label: {
                        if testing { ProgressView() } else { Text("Test connection") }
                    }
                    if let r = testResult { Text(r).font(.footnote).foregroundColor(.secondary) }
                    Button("Refresh sources") {
                        Task {
                            do { try await store.refreshSuwayomi(); store.message = "Sources refreshed." }
                            catch { store.message = error.localizedDescription }
                        }
                    }
                    Button("Edit connection…") { showConnect = true }
                    Button("Disconnect", role: .destructive) { store.disconnectSuwayomi() }
                } else {
                    Text("Not connected.").foregroundColor(.secondary)
                    Button("Connect to Suwayomi server") { showConnect = true }
                }
            }
            Section("Quick setup") {
                Text("1. Install Suwayomi-Server on a PC, NAS or VPS (needs Java).")
                Text("2. Open its web UI (default http://HOST:4567) and add an extension repository, e.g. Keiyoushi. Install the extensions you want.")
                Text("3. Come back here, tap Connect and enter the server address (and login if you enabled basic auth).")
                Text("4. The server's sources show up in Browse under “Suwayomi”.")
                Text("Away from home? Use a VPN such as Tailscale, or expose the server over HTTPS with a password.")
                    .foregroundColor(.secondary)
            }
            .font(.footnote)
        }
        .sheet(isPresented: $showConnect) {
            SuwayomiConnectView().environmentObject(store)
        }
    }

    func test() async {
        guard let cfg = store.suwayomi else { return }
        testing = true
        defer { testing = false }
        let eng = SuwayomiEngine(config: cfg, password: Keychain.get("suwayomi") ?? "", sourceId: "")
        do {
            let list = try await eng.sources()
            let about = await eng.about()
            testResult = "OK – \(list.count) sources" + (about.map { " · \($0)" } ?? "")
        } catch {
            testResult = "Failed: \(error.localizedDescription)"
        }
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
            .onAppear {
                if let s = store.suwayomi { url = s.url; user = s.username }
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
