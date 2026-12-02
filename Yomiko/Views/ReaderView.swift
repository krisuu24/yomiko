import SwiftUI

struct ReaderPage: Identifiable {
    let id: Int
    let url: String
}

struct ReaderView: View {
    @EnvironmentObject var store: Store
    let entry: Entry
    let type: SourceType
    let chapters: [Chapter]
    @State var index: Int
    @State var pages: [ReaderPage] = []
    @State var paragraphs: [String] = []
    @State var loading = false
    @State var error: String?
    @State var headers: [String: String] = [:]
    @AppStorage("novelFontSize") var fontSize = 18.0

    init(entry: Entry, type: SourceType, chapters: [Chapter], index: Int) {
        self.entry = entry
        self.type = type
        self.chapters = chapters
        _index = State(initialValue: index)
    }

    var chapter: Chapter { chapters[index] }

    var body: some View {
        Group {
            if let error = error {
                VStack(spacing: 12) {
                    Text(error).multilineTextAlignment(.center)
                    Button("Retry") { Task { await load() } }
                }.padding()
            } else if type == .manga {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(pages) { p in
                            RemoteImage(url: p.url, headers: headers, mode: .fit)
                        }
                        nextButton
                    }
                }
                .id(index)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        ForEach(paragraphs.indices, id: \.self) { i in
                            Text(paragraphs[i]).font(.system(size: fontSize))
                        }
                        nextButton
                    }
                    .padding()
                }
                .id(index)
            }
        }
        .overlay { if loading { ProgressView() } }
        .navigationTitle(chapter.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if type == .novel {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Menu {
                        Button("Larger text") { fontSize = min(fontSize + 2, 36) }
                        Button("Smaller text") { fontSize = max(fontSize - 2, 12) }
                    } label: { Image(systemName: "textformat.size") }
                }
            }
        }
        .task(id: index) { await load() }
    }

    @ViewBuilder
    var nextButton: some View {
        if index + 1 < chapters.count {
            Button("Next chapter") { index += 1 }
                .buttonStyle(.borderedProminent).padding(24)
        }
    }

    func load() async {
        loading = true
        error = nil
        pages = []
        paragraphs = []
        defer { loading = false }
        do {
            let eng = try? store.engine(for: entry.sourceId)
            headers = eng?.headers ?? [:]
            let local = store.isDownloaded(entry, chapter)
            if type == .manga {
                var urls: [String] = []
                if local {
                    urls = store.localPages(entry, chapter).map { $0.absoluteString }
                }
                if urls.isEmpty {
                    guard let eng = eng else { throw AppError("Source is not installed.") }
                    urls = try await eng.pages(chapter.url)
                }
                pages = urls.enumerated().map { ReaderPage(id: $0.offset, url: $0.element) }
            } else {
                var html = local ? store.localContent(entry, chapter) : nil
                if html == nil {
                    guard let eng = eng else { throw AppError("Source is not installed.") }
                    html = try await eng.content(chapter.url)
                }
                paragraphs = htmlToParagraphs(html ?? "")
            }
            store.update(entry.id) { $0.read.insert(chapter.url) }
        } catch {
            self.error = error.localizedDescription
        }
    }
}
