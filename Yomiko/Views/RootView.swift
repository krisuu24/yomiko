import SwiftUI

struct RootView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var downloads: DownloadManager

    var body: some View {
        TabView {
            LibraryView().tabItem { Label("Library", systemImage: "books.vertical") }
            BrowseView().tabItem { Label("Browse", systemImage: "globe") }
            GlobalSearchView().tabItem { Label("Search", systemImage: "magnifyingglass") }
            DownloadsView().tabItem { Label("Downloads", systemImage: "arrow.down.circle") }
                .badge(downloads.jobs.count)
            SettingsView().tabItem { Label("Settings", systemImage: "gearshape") }
        }
        .alert("Yomiko", isPresented: Binding(get: { store.message != nil },
                                               set: { if !$0 { store.message = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(store.message ?? "")
        }
    }
}

// MARK: - Library

struct LibraryView: View {
    @State var query = ""

    var body: some View {
        NavigationStack {
            LibraryContent(query: query)
                .navigationTitle("Library")
                .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search library")
        }
    }
}

struct LibraryContent: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismissSearch) var dismissSearch
    let query: String
    @State var askUnread = false
    let columns = [GridItem(.adaptive(minimum: 105), spacing: 10)]

    var items: [LibraryItem] {
        let q = query.trimmingCharacters(in: .whitespaces)
        if q.isEmpty { return store.library }
        return store.library.filter {
            $0.entry.title.localizedCaseInsensitiveContains(q) ||
            ($0.entry.author ?? "").localizedCaseInsensitiveContains(q)
        }
    }

    var body: some View {
        ScrollView {
            if store.library.isEmpty {
                Text("Library is empty.\nInstall a source in Settings → Extensions, browse it and add a title.")
                    .multilineTextAlignment(.center).foregroundColor(.secondary).padding(40)
            } else if items.isEmpty {
                Text("No titles match “\(query)”.").foregroundColor(.secondary).padding(40)
            }
            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(items) { it in
                    NavigationLink {
                        DetailView(entry: it.entry, type: it.type)
                    } label: {
                        CoverCell(title: it.entry.title, cover: it.entry.cover,
                                  headers: store.headers(for: it.entry.sourceId),
                                  badge: it.chapters.filter { !it.read.contains($0.url) }.count,
                                  isNew: !(it.fresh ?? []).isEmpty,
                                  chapters: it.chapters.isEmpty ? nil : it.chapters.count,
                                  locked: it.chapters.contains(where: chapterLocked))
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button {
                            store.setRead(it.id, urls: it.chapters.map { $0.url }, read: true)
                        } label: { Label("Mark all read", systemImage: "eye") }
                        Button {
                            store.setRead(it.id, urls: it.chapters.map { $0.url }, read: false)
                        } label: { Label("Mark all unread", systemImage: "eye.slash") }
                        Button(role: .destructive) {
                            store.toggleLibrary(it.entry, type: it.type, chapters: it.chapters)
                        } label: { Label("Remove from library", systemImage: "trash") }
                    }
                }
            }
            .padding()
        }
        .refreshable { await store.checkUpdates() }
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                if store.updating {
                    ProgressView()
                } else {
                    Menu {
                        Button { Task { await store.checkUpdates() } } label: {
                            Label("Check for updates", systemImage: "arrow.clockwise")
                        }
                        Divider()
                        Button { store.setAllRead(true) } label: {
                            Label("Mark everything as read", systemImage: "eye")
                        }
                        Button(role: .destructive) { askUnread = true } label: {
                            Label("Mark everything as unread", systemImage: "eye.slash")
                        }
                    } label: { Image(systemName: "ellipsis.circle") }
                }
            }
        }
        .confirmationDialog("Mark every chapter of every title in your library as unread?",
                            isPresented: $askUnread, titleVisibility: .visible) {
            Button("Mark everything as unread", role: .destructive) { store.setAllRead(false) }
            Button("Cancel", role: .cancel) {}
        }
        .onDisappear { dismissSearch() }
    }
}

// MARK: - Browse (favourites, then type > origin > language with pinned languages first)

struct BrowseView: View {
    @State var query = ""

    var body: some View {
        NavigationStack {
            BrowseContent(query: query)
                .navigationTitle("Browse")
                .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Filter sources")
        }
    }
}

struct BrowseContent: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismissSearch) var dismissSearch
    let query: String

    var filtered: [InstalledSource] {
        query.isEmpty ? store.installed : store.installed.filter { $0.name.localizedCaseInsensitiveContains(query) }
    }
    var favorites: [InstalledSource] {
        store.installed.filter { store.isFavorite($0.id) }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    var body: some View {
        List {
            if store.installed.isEmpty {
                Text("No sources installed. Add a repository and install sources in Settings → Extensions.")
                    .foregroundColor(.secondary)
            }
            if query.isEmpty && !favorites.isEmpty {
                Section("★ Favourites") {
                    ForEach(favorites) { s in SourceRow(source: s) }
                }
            }
            ForEach(SourceType.allCases, id: \.self) { t in
                let items = filtered.filter { $0.type == t }
                if !items.isEmpty {
                    Section(t == .manga ? "Manga" : "Novels") {
                        if query.isEmpty {
                            SourceGroups(items: items)
                        } else {
                            ForEach(items) { s in SourceRow(source: s) }
                        }
                    }
                }
            }
        }
        .onDisappear { dismissSearch() }
    }
}

struct SourceRow: View {
    @EnvironmentObject var store: Store
    let source: InstalledSource

    var body: some View {
        let fav = store.isFavorite(source.id)
        NavigationLink(destination: SourceBrowseView(source: source)) {
            HStack {
                RemoteImage(url: source.iconUrl, headers: store.headers(for: source.id), mode: .fit)
                    .frame(width: 32, height: 32).cornerRadius(6)
                VStack(alignment: .leading) {
                    HStack(spacing: 4) {
                        Text(source.name)
                        if fav { Image(systemName: "star.fill").font(.caption).foregroundColor(.yellow) }
                    }
                    Text(langName(source.lang) + (source.origin.map { " · " + $0 } ?? ""))
                        .font(.caption).foregroundColor(.secondary)
                }
            }
        }
        .swipeActions(edge: .leading) {
            Button { store.toggleFavorite(source.id) } label: {
                Label(fav ? "Unfavourite" : "Favourite", systemImage: fav ? "star.slash" : "star")
            }.tint(.yellow)
        }
        .contextMenu {
            Button { store.toggleFavorite(source.id) } label: {
                Label(fav ? "Remove from favourites" : "Add to favourites", systemImage: fav ? "star.slash" : "star")
            }
        }
    }
}

struct SourceGroups: View {
    let items: [InstalledSource]

    var origins: [String] { Array(Set(items.map { $0.origin ?? "Other" })).sorted() }

    var body: some View {
        ForEach(origins, id: \.self) { o in
            let inOrigin = items.filter { ($0.origin ?? "Other") == o }
            if origins.count == 1 {
                LangGroupsView(items: inOrigin, langOf: { $0.lang }, sortKey: { $0.name }) { s in
                    SourceRow(source: s)
                }
            } else {
                DisclosureGroup {
                    LangGroupsView(items: inOrigin, langOf: { $0.lang }, sortKey: { $0.name }) { s in
                        SourceRow(source: s)
                    }
                } label: {
                    Text("\(o) (\(inOrigin.count))")
                }
            }
        }
    }
}
