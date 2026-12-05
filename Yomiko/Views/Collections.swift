import SwiftUI

/// Wybór trybu czytania; pusty ciąg = „Default” (dziedziczy z katalogu / ustawień).
struct ReadingModePicker: View {
    let title: String
    @Binding var selection: String
    var includeDefault = true

    var body: some View {
        Picker(title, selection: $selection) {
            if includeDefault { Text("Default").tag("") }
            Text("Scroll").tag("scroll")
            Text("Tap left / right").tag("tap")
            Text("One page at a time").tag("paged")
        }
    }
}

/// Zarządzanie katalogami: dodawanie, zmiana nazwy, kolejność, usuwanie i tryb czytania katalogu.
struct CollectionsManagerView: View {
    @EnvironmentObject var store: Store
    @State var newName = ""
    @State var renaming: LibraryCollection?
    @State var renameText = ""

    var body: some View {
        Section {
            ForEach(store.collections) { c in
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(c.name)
                        Spacer()
                        Text("\(count(c)) title\(count(c) == 1 ? "" : "s")")
                            .font(.caption).foregroundColor(.secondary)
                    }
                    ReadingModePicker(title: "Reading mode", selection: modeBinding(c))
                        .font(.footnote)
                }
                .swipeActions(edge: .trailing) {
                    Button(role: .destructive) { store.deleteCollection(c.id) } label: {
                        Label("Delete", systemImage: "trash")
                    }
                    Button {
                        renaming = c
                        renameText = c.name
                    } label: { Label("Rename", systemImage: "pencil") }.tint(.blue)
                }
            }
            .onMove { store.moveCollections(from: $0, to: $1) }
            HStack {
                TextField("New collection", text: $newName)
                Button("Add") {
                    if store.addCollection(newName) != nil { newName = "" }
                }
                .disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        } header: {
            Text("Collections")
        } footer: {
            Text("Collections are catalogues in your library. A title can be in several. Each collection can have its own reading mode (a title's own setting wins over the collection's, which wins over the global default). Swipe a collection to rename or delete it.")
        }
        .alert("Rename collection", isPresented: Binding(get: { renaming != nil },
                                                        set: { if !$0 { renaming = nil } })) {
            TextField("Name", text: $renameText)
            Button("Save") {
                if let r = renaming { store.renameCollection(r.id, renameText) }
                renaming = nil
            }
            Button("Cancel", role: .cancel) { renaming = nil }
        }
    }

    func count(_ c: LibraryCollection) -> Int {
        store.library.filter { $0.collections?.contains(c.id) ?? false }.count
    }

    func modeBinding(_ c: LibraryCollection) -> Binding<String> {
        Binding(get: { store.readerOverrides["c:" + c.id] ?? "" },
                set: { store.setReaderOverride("c:" + c.id, $0.isEmpty ? nil : $0) })
    }
}

/// Arkusz: do których katalogów należy tytuł + tryb czytania tytułu.
struct CollectionPickerSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    let entry: Entry
    @State var newName = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("Collections") {
                    if store.collections.isEmpty {
                        Text("No collections yet – create one below.").foregroundColor(.secondary)
                    }
                    ForEach(store.collections) { c in
                        Toggle(c.name, isOn: Binding(
                            get: { store.item(entry.id)?.collections?.contains(c.id) ?? false },
                            set: { _ in store.toggleCollection(entry.id, c.id) }))
                    }
                    HStack {
                        TextField("New collection", text: $newName)
                        Button("Add") {
                            if let c = store.addCollection(newName) {
                                if !(store.item(entry.id)?.collections?.contains(c.id) ?? false) {
                                    store.toggleCollection(entry.id, c.id)
                                }
                                newName = ""
                            }
                        }
                        .disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
                Section {
                    ReadingModePicker(title: "Reading mode for this title",
                                      selection: Binding(
                                        get: { store.readerOverrides["t:" + entry.id] ?? "" },
                                        set: { store.setReaderOverride("t:" + entry.id, $0.isEmpty ? nil : $0) }))
                } footer: {
                    Text("“Default” uses the collection's mode, or the global one from Settings → Reader.")
                }
            }
            .navigationTitle(entry.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }
}
