import SwiftUI

struct DetailView: View {
    @EnvironmentObject var store: Store
    let entry: Entry
    let type: SourceType
    @State var info: Entry?
    @State var chapters: [Chapter] = []
    @State var loading = false
    @State var error: String?
    @State var busy: Set<String> = []

    var current: Entry { info ?? entry }
    var item: LibraryItem? { store.item(entry.id) }

    var body: some View {
        List {
            Section {
                HStack(alignment: .top, spacing: 12) {
                    Color.clear.aspectRatio(2/3, contentMode: .fit).frame(width: 110)
                        .overlay(RemoteImage(url: current.cover, headers: store.headers(for: entry.sourceId), mode: .fill))
                        .clipped().cornerRadius(8)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(current.title).font(.headline)
                        if let a = current.author, !a.isEmpty {
                            Text(a).font(.subheadline).foregroundColor(.secondary)
                        }
                    }
                }
                if let s = current.summary, !s.isEmpty { Text(s).font(.footnote) }
                Button(item == nil ? "Add to library" : "Remove from library") {
                    store.toggleLibrary(current, type: type, chapters: chapters)
                }
            }
            Section("Chapters (\(chapters.count))") {
                if loading && chapters.isEmpty { ProgressView() }
                if let error = error { Text(error).foregroundColor(.red).font(.footnote) }
                ForEach(chapters.indices.reversed(), id: \.self) { i in row(i) }
            }
        }
        .navigationTitle(current.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Menu {
                    Button("Download all") { Task { await downloadAll() } }
                    Button("Mark all as read") {
                        store.update(entry.id) { $0.read = Set($0.chapters.map { $0.url }) }
                    }
                } label: { Image(systemName: "ellipsis.circle") }
            }
        }
        .task { await load() }
        .refreshable { await load() }
    }

    @ViewBuilder
    func row(_ i: Int) -> some View {
        let ch = chapters[i]
        let isRead = item?.read.contains(ch.url) ?? false
        let isDl = item?.downloaded.contains(ch.url) ?? false
        NavigationLink {
            ReaderView(entry: current, type: type, chapters: chapters, index: i)
        } label: {
            HStack {
                VStack(alignment: .leading) {
                    Text(ch.name).foregroundColor(isRead ? .secondary : .primary)
                    if let d = ch.date, !d.isEmpty { Text(d).font(.caption2).foregroundColor(.secondary) }
                }
                Spacer()
                if busy.contains(ch.url) { ProgressView() }
                else if isDl { Image(systemName: "arrow.down.circle.fill").foregroundColor(.green) }
            }
        }
        .swipeActions {
            if isDl {
                Button(role: .destructive) { store.deleteDownload(current, ch) } label: {
                    Label("Delete", systemImage: "trash")
                }
            } else {
                Button { Task { await download(ch) } } label: {
                    Label("Download", systemImage: "arrow.down.circle")
                }.tint(.blue)
            }
        }
    }

    func load() async {
        if let saved = item?.chapters, chapters.isEmpty { chapters = saved }
        loading = true
        error = nil
        defer { loading = false }
        do {
            let eng = try store.engine(for: entry.sourceId)
            var merged = entry
            if let d = try? await eng.details(entry.url) {
                if !d.title.isEmpty { merged.title = d.title }
                merged.cover = d.cover ?? entry.cover
                merged.author = d.author ?? entry.author
                merged.summary = d.summary ?? entry.summary
            }
            info = merged
            let ch = try await eng.chapters(entry.url).map { Chapter(url: $0.url, name: $0.name, date: $0.date) }
            chapters = ch
            store.update(entry.id) { $0.entry = merged; $0.chapters = ch }
        } catch {
            self.error = error.localizedDescription
        }
    }

    func download(_ ch: Chapter) async {
        if item == nil { store.toggleLibrary(current, type: type, chapters: chapters) }
        busy.insert(ch.url)
        defer { busy.remove(ch.url) }
        do { try await store.download(entry: current, type: type, chapter: ch) }
        catch { store.message = "Download failed: \(error.localizedDescription)" }
    }

    func downloadAll() async {
        for ch in chapters where !(item?.downloaded.contains(ch.url) ?? false) {
            await download(ch)
        }
    }
}
