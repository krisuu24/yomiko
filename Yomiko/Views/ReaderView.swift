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

    // ukrywanie menu (manga): dotknięcie przełącza, przewijanie chowa
    @State var barsHidden = false

    // zoom
    @State var zoom: CGFloat = 1
    @GestureState var pinch: CGFloat = 1

    // tłumaczenie
    @AppStorage("targetLang") var targetLang = "pl"
    @State var translated: [String]? = nil
    @State var boxes: [Int: [OCRBox]] = [:]
    @State var showTranslated = true
    @State var translating = false
    @State var status = ""
    @State var tTexts: [String] = []
    @State var tNonce = 0
    @State var pendingMap: [(Int, Int)] = []

    static let langs: [(String, String)] = [
        ("pl", "Polski"), ("en", "English"), ("de", "Deutsch"), ("es", "Español"),
        ("fr", "Français"), ("ru", "Русский"), ("uk", "Українська"), ("ja", "日本語")
    ]

    init(entry: Entry, type: SourceType, chapters: [Chapter], index: Int) {
        self.entry = entry
        self.type = type
        self.chapters = chapters
        _index = State(initialValue: index)
    }

    var chapter: Chapter { chapters[index] }
    var hasTranslation: Bool { translated != nil || !boxes.isEmpty }
    var shownParagraphs: [String] {
        if showTranslated, let t = translated { return t }
        return paragraphs
    }
    var zoomNow: CGFloat { min(4, max(1, zoom * pinch)) }

    var body: some View {
        Group {
            if let error = error {
                VStack(spacing: 12) {
                    Text(error).multilineTextAlignment(.center)
                    Button("Retry") { Task { await load() } }
                }.padding()
            } else if type == .manga {
                mangaView
            } else {
                novelView
            }
        }
        .overlay {
            if loading || translating {
                VStack(spacing: 8) {
                    ProgressView()
                    if translating { Text(status).font(.footnote) }
                }
                .padding(16)
                .background(.ultraThinMaterial)
                .cornerRadius(12)
            }
        }
        .navigationTitle(chapter.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(type == .manga && barsHidden ? .hidden : .visible, for: .navigationBar)
        .toolbar(type == .manga ? .hidden : .visible, for: .tabBar)
        .statusBarHidden(type == .manga && barsHidden)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Menu {
                    if type == .novel {
                        Button("Larger text") { fontSize = min(fontSize + 2, 36) }
                        Button("Smaller text") { fontSize = max(fontSize - 2, 12) }
                    } else {
                        Button { zoom = min(4, zoom + 0.5) } label: { Label("Zoom in", systemImage: "plus.magnifyingglass") }
                        Button { zoom = max(1, zoom - 0.5) } label: { Label("Zoom out", systemImage: "minus.magnifyingglass") }
                        Button { zoom = 1 } label: { Label("Reset zoom", systemImage: "arrow.up.left.and.down.right.magnifyingglass") }
                    }
                    if #available(iOS 18.0, *) {
                        Divider()
                        Button { startTranslate() } label: {
                            Label("Translate chapter", systemImage: "globe")
                        }
                        if hasTranslation {
                            Button(showTranslated ? "Show original" : "Show translation") {
                                showTranslated.toggle()
                            }
                        }
                        Picker("Translate to", selection: $targetLang) {
                            ForEach(Self.langs, id: \.0) { Text($0.1).tag($0.0) }
                        }
                    } else {
                        Text("Translation requires iOS 18")
                    }
                } label: { Image(systemName: "ellipsis.circle") }
            }
        }
        .task(id: index) { await load() }
        .translator(texts: tTexts, target: targetLang, nonce: tNonce,
                    onDone: { finishTranslate($0) },
                    onError: { failTranslate($0) })
    }

    // MARK: manga (pinch / double-tap zoom, scroll in both axes)

    var mangaView: some View {
        GeometryReader { geo in
            ScrollView([.vertical, .horizontal], showsIndicators: false) {
                LazyVStack(spacing: 0) {
                    ForEach(pages) { p in
                        RemoteImage(url: p.url, headers: headers, mode: .fit)
                            .frame(width: geo.size.width * zoomNow)
                            .overlay(translationOverlay(p.id))
                    }
                    nextButton.frame(width: geo.size.width)
                }
                .frame(width: geo.size.width * zoomNow)
            }
            .simultaneousGesture(
                MagnificationGesture()
                    .updating($pinch) { value, state, _ in state = value }
                    .onEnded { value in zoom = min(4, max(1, zoom * value)) }
            )
            .simultaneousGesture(
                DragGesture(minimumDistance: 12)
                    .onChanged { _ in
                        if !barsHidden { withAnimation { barsHidden = true } }
                    }
            )
            .onTapGesture(count: 2) {
                withAnimation { zoom = zoom > 1.05 ? 1 : 2 }
            }
            .onTapGesture {
                withAnimation { barsHidden.toggle() }
            }
            .id(index)
        }
        .ignoresSafeArea(edges: [.top, .bottom])   // bez przeskoku treści przy chowaniu menu
    }

    // MARK: novel

    var novelView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                let list = shownParagraphs
                ForEach(list.indices, id: \.self) { i in
                    Text(list[i]).font(.system(size: fontSize))
                }
                nextButton
            }
            .padding()
        }
        .simultaneousGesture(
            MagnificationGesture()
                .onEnded { value in fontSize = min(36, max(12, fontSize * Double(value))) }
        )
        .id(index)
    }

    @ViewBuilder
    func translationOverlay(_ id: Int) -> some View {
        if showTranslated, let list = boxes[id] {
            GeometryReader { geo in
                ForEach(list) { b in
                    if !b.translated.isEmpty {
                        let w = geo.size.width
                        let h = geo.size.height
                        Text(b.translated)
                            .font(.system(size: min(15, max(8, b.rect.height * h * 0.4))))
                            .minimumScaleFactor(0.4)
                            .multilineTextAlignment(.center)
                            .foregroundColor(.black)
                            .padding(2)
                            .frame(width: b.rect.width * w + 8, height: b.rect.height * h + 8)
                            .background(Color.white.opacity(0.92))
                            .cornerRadius(4)
                            .position(x: b.rect.midX * w, y: b.rect.midY * h)
                    }
                }
            }
        }
    }

    @ViewBuilder
    var nextButton: some View {
        if index + 1 < chapters.count {
            Button("Next chapter") { index += 1 }
                .buttonStyle(.borderedProminent).padding(24)
        }
    }

    // MARK: translation flow

    func startTranslate() {
        if translating { return }
        translating = true
        if type == .novel {
            guard !paragraphs.isEmpty else { translating = false; return }
            status = "Translating…"
            pendingMap = []
            tTexts = paragraphs
            tNonce += 1
        } else {
            Task { await runOCR() }
        }
    }

    func runOCR() async {
        var all: [Int: [OCRBox]] = [:]
        var texts: [String] = []
        var map: [(Int, Int)] = []
        for (n, p) in pages.enumerated() {
            status = "Recognizing text \(n + 1)/\(pages.count)…"
            guard let img = await fetchUIImage(p.url, headers: headers) else { continue }
            let found = await OCR.recognize(img)
            all[p.id] = found
            for (bi, b) in found.enumerated() {
                texts.append(b.text)
                map.append((p.id, bi))
            }
        }
        if texts.isEmpty {
            translating = false
            store.message = "No text was recognized on these pages."
            return
        }
        status = "Translating…"
        boxes = all
        pendingMap = map
        tTexts = texts
        tNonce += 1
    }

    func finishTranslate(_ out: [String]) {
        if type == .novel {
            translated = out
        } else {
            var b = boxes
            for (k, m) in pendingMap.enumerated() where k < out.count {
                if m.1 < (b[m.0]?.count ?? 0) { b[m.0]?[m.1].translated = out[k] }
            }
            boxes = b
        }
        showTranslated = true
        translating = false
    }

    func failTranslate(_ msg: String) {
        translating = false
        store.message = "Translation failed: \(msg)"
    }

    // MARK: loading

    func load() async {
        loading = true
        error = nil
        pages = []
        paragraphs = []
        translated = nil
        boxes = [:]
        zoom = 1
        barsHidden = false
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
            store.setRead(entry.id, urls: [chapter.url], read: true)
        } catch {
            self.error = error.localizedDescription
        }
    }
}
