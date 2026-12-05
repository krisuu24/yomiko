import SwiftUI

struct LibraryPane: View {
    @EnvironmentObject var store: Store
    @AppStorage("shareBase") var shareBase = ""

    var titleOverrides: Int { store.readerOverrides.keys.filter { $0.hasPrefix("t:") }.count }

    var body: some View {
        Form {
            CollectionsManagerView()

            Section {
                TextField("https://example.com/yomiko", text: $shareBase)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            } header: {
                Text("Sharing")
            } footer: {
                Text("Address of your share page (see docs/SHARING.md). Share link on a title or repository then creates https://…/yomiko/t?… or …/r?… which opens Yomiko on the other person's phone. Leave empty to share direct yomiko:// links (they only work for people who already have the app).")
            }

            Section {
                Text("\(titleOverrides) title\(titleOverrides == 1 ? "" : "s") with their own reading mode")
                if titleOverrides > 0 {
                    Button("Reset all per-title reading modes", role: .destructive) {
                        for k in store.readerOverrides.keys where k.hasPrefix("t:") { store.setReaderOverride(k, nil) }
                    }
                }
            } header: {
                Text("Reading mode overrides")
            } footer: {
                Text("A title's own mode wins over its collection's mode, which wins over Settings → Reader.")
            }
        }
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) { EditButton() }
        }
    }
}
