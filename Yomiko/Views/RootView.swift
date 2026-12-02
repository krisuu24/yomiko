import SwiftUI

struct RootView: View {
    @EnvironmentObject var store: Store

    var body: some View {
        TabView {
            LibraryView().tabItem { Label("Library", systemImage: "books.vertical") }
            BrowseView().tabItem { Label("Browse", systemImage: "globe") }
            ExtensionsView().tabItem { Label("Extensions", systemImage: "puzzlepiece.extension") }
        }
        .alert("Yomiko", isPresented: Binding(get: { store.message != nil },
                                               set: { if !$0 { store.message = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(store.message ?? "")
        }
    }
}

struct LibraryView: View {
    @EnvironmentObject var store: Store
    let columns = [GridItem(.adaptive(minimum: 105), spacing: 10)]

    var body: some View {
        NavigationStack {
            ScrollView {
                if store.library.isEmpty {
                    Text("Library is empty.\nInstall a source in Extensions, browse it and add a title.")
                        .multilineTextAlignment(.center).foregroundColor(.secondary).padding(40)
                }
                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(store.library) { it in
                        NavigationLink {
                            DetailView(entry: it.entry, type: it.type)
                        } label: {
                            CoverCell(title: it.entry.title, cover: it.entry.cover,
                                      headers: store.headers(for: it.entry.sourceId),
                                      badge: it.chapters.filter { !it.read.contains($0.url) }.count)
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button(role: .destructive) {
                                store.toggleLibrary(it.entry, type: it.type, chapters: it.chapters)
                            } label: { Label("Remove from library", systemImage: "trash") }
                        }
                    }
                }
                .padding()
            }
            .navigationTitle("Library")
        }
    }
}

struct BrowseView: View {
    @EnvironmentObject var store: Store

    var body: some View {
        NavigationStack {
            List {
                if store.installed.isEmpty {
                    Text("No sources installed. Add a repository and install sources in the Extensions tab.")
                        .foregroundColor(.secondary)
                }
                ForEach(SourceType.allCases, id: \.self) { t in
                    let items = store.installed.filter { $0.type == t }
                    if !items.isEmpty {
                        Section(t == .manga ? "Manga" : "Novels") {
                            ForEach(items) { s in
                                NavigationLink(destination: SourceBrowseView(source: s)) {
                                    HStack {
                                        RemoteImage(url: s.iconUrl, headers: store.headers(for: s.id), mode: .fit)
                                            .frame(width: 32, height: 32).cornerRadius(6)
                                        VStack(alignment: .leading) {
                                            Text(s.name)
                                            Text((s.lang ?? "") + " · v" + s.version)
                                                .font(.caption).foregroundColor(.secondary)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Browse")
        }
    }
}
