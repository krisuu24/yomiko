import SwiftUI

struct DetailView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var downloads: DownloadManager
    let entry: Entry
    let type: SourceType
    @State var info: Entry?
    @State var chapters: [Chapter] = []
    @State var loading = false
    @State var error: String?
    @State var showPicker = false

    var current: Entry { info ?? entry }
    var item: LibraryItem? { store.item(entry.id) }

    /// Rozdział do kontynuacji: pierwszy po ostatnio przeczytanym (albo pierwszy, albo ostatni gdy wszystko przeczytane).
    var continueIndex: Int? {
        guard !chapters.isEmpty else { return nil }
        let read = item?.read ?? []
        // rozdział w trakcie czytania (zapisana strona/pozycja) ma pierwszeństwo
        if let i = chapters.lastIndex(where: { !read.contains($0.url) && store.progressFor(entry.id, $0.url) != nil }) {
            return i
        }
        guard let lastRead = chapters.lastIndex(where: { read.contains($0.url) }) else { return 0 }
        return lastRead + 1 < chapters.count ? lastRead + 1 : lastRead
    }
    var continueLabel: String {
        guard let i = continueIndex else { return "" }
        let read = item?.read ?? []
        if !read.contains(chapters[i].url), let p = store.progressFor(entry.id, chapters[i].url), p.page > 0 {
            if type == .novel, p.total > 0 { return "Continue reading · \((p.page + 1) * 100 / p.total)%" }
            return "Continue reading · page \(p.page + 1)/\(p.total)"
        }
        if !chapters.contains(where: { read.contains($0.url) }) { return "Start reading" }
        return read.contains(chapters[i].url) ? "Read again" : "Continue reading"
    }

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
                if let ci = continueIndex {
                    NavigationLink {
                        ReaderView(entry: current, type: type, chapters: chapters, index: ci)
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "play.fill")
                            VStack(alignment: .leading, spacing: 2) {
                                Text(continueLabel).bold()
                                Text(chapters[ci].name).font(.caption).foregroundColor(.secondary).lineLimit(1)
                            }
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
                    Button { downloadAll() } label: {
                        Label("Download all", systemImage: "arrow.down.circle")
                    }
                    Button { downloadUnread() } label: {
                        Label("Download unread", systemImage: "arrow.down.circle.dotted")
                    }
                    Button {
                        if item == nil { store.toggleLibrary(current, type: type, chapters: chapters) }
                        showPicker = true
                    } label: { Label("Collections & reading mode…", systemImage: "folder") }
                    if let link = store.shareLink(for: current, type: type) {
                        ShareLink(item: link) { Label("Share link", systemImage: "square.and.arrow.up") }
                    }
                    Divider()
                    Button { markAll(true) } label: { Label("Mark all as read", systemImage: "eye") }
                    Button { markAll(false) } label: { Label("Mark all as unread", systemImage: "eye.slash") }
                } label: { Image(systemName: "ellipsis.circle") }
            }
        }
        .task { await load() }
        .refreshable { await load() }
        .sheet(isPresented: $showPicker) {
            CollectionPickerSheet(entry: current).environmentObject(store)
        }
    }

    @ViewBuilder
    func row(_ i: Int) -> some View {
        let ch = chapters[i]
        let isRead = item?.read.contains(ch.url) ?? false
        let isDl = item?.downloaded.contains(ch.url) ?? false
        let isNew = !isRead && (item?.fresh?.contains(ch.url) ?? false)
        let isLocked = chapterLocked(ch)
        let job = downloads.job(entry.id, ch.url)
        NavigationLink {
            ReaderView(entry: current, type: type, chapters: chapters, index: i)
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    VStack(alignment: .leading) {
                        HStack(spacing: 6) {
                            Text(ch.name).foregroundColor(isRead ? .secondary : .primary)
                            if isNew {
                                Text("NEW").font(.system(size: 9, weight: .heavy))
                                    .padding(.horizontal, 5).padding(.vertical, 2)
                                    .background(Color.green).foregroundColor(.black).cornerRadius(5)
                            }
                        }
                        if let d = ch.date, !d.isEmpty { Text(d).font(.caption2).foregroundColor(.secondary) }
                    }
                    Spacer()
                    if isLocked {
                        Image(systemName: "lock.fill").font(.caption).foregroundColor(.yellow)
                    }
                    if isDl {
                        Image(systemName: "arrow.down.circle.fill").foregroundColor(.green)
                    } else if job != nil {
                        Image(systemName: "arrow.down.circle").foregroundColor(.blue)
                    }
                }
                if let j = job {
                    if j.state == .running && j.total > 0 { ProgressView(value: j.fraction) }
                    Text(j.statusText).font(.caption2).foregroundColor(.secondary)
                }
            }
        }
        .swipeActions(edge: .trailing) {
            if isDl {
                Button(role: .destructive) { store.deleteDownload(current, ch) } label: {
                    Label("Delete", systemImage: "trash")
                }
            } else if let j = job {
                Button(role: .destructive) { downloads.cancel(j.id) } label: {
                    Label("Cancel", systemImage: "xmark")
                }
            } else {
                Button { enqueue(ch) } label: {
                    Label("Download", systemImage: "arrow.down.circle")
                }.tint(.blue)
            }
        }
        .swipeActions(edge: .leading) {
            Button {
                store.setRead(entry.id, urls: [ch.url], read: !isRead)
            } label: {
                Label(isRead ? "Unread" : "Read", systemImage: isRead ? "eye.slash" : "eye")
            }.tint(.orange)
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
            let ch = try await eng.chapters(entry.url).map { Chapter(url: $0.url, name: $0.name, date: $0.date, number: $0.number, locked: $0.locked) }
            chapters = ch
            store.applyChapters(entry.id, ch, entry: merged)
            store.noteChapters(entry.id, ch)
        } catch {
            self.error = error.localizedDescription
        }
    }

    func enqueue(_ ch: Chapter) {
        downloads.enqueue(entry: current, type: type, chapter: ch, chapters: chapters, store: store)
    }

    func downloadAll() {
        for ch in chapters where !chapterLocked(ch) { enqueue(ch) }
    }

    func downloadUnread() {
        let read = item?.read ?? []
        for ch in chapters where !read.contains(ch.url) && !chapterLocked(ch) { enqueue(ch) }
    }

    func markAll(_ read: Bool) {
        if item == nil { store.toggleLibrary(current, type: type, chapters: chapters) }
        store.setRead(entry.id, urls: chapters.map { $0.url }, read: read)
    }
}
