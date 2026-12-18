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

    // ustawienia czytnika
    @AppStorage("readerRTL") var readerRTL = false

    // pozycja (manga)
    @State var barsHidden = false
    @State var curPage = 0
    @State var startPage = 0
    @State var startFrac = 0.0
    @State var readMarked = false

    // pozycja (nowele): akapit u góry ekranu, zapisywany na bieżąco; rozdział jest "przeczytany" dopiero po dojściu do końca
    @State var novelStart = 0
    @State var novelTop = 0
    @State var novelReady = false
    @State var novelEndVisible = false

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
    /// tryb czytania: tytuł > katalog > ustawienie globalne
    var mode: ReaderMode { ReaderMode(rawValue: store.readerMode(for: entry)) ?? .scroll }

    var titleModeBinding: Binding<String> {
        Binding(get: { store.readerOverrides["t:" + entry.id] ?? "" },
                set: { store.setReaderOverride("t:" + entry.id, $0.isEmpty ? nil : $0) })
    }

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
            if type == .manga, !pages.isEmpty {
                ToolbarItem(placement: .principal) {
                    VStack(spacing: 0) {
                        Text(chapter.name).font(.subheadline).lineLimit(1)
                        Text("\(min(curPage + 1, pages.count)) / \(pages.count)")
                            .font(.caption2).foregroundColor(.secondary)
                    }
                }
            }
            ToolbarItem(placement: .navigationBarTrailing) {
                Menu {
                    if type == .novel {
                        Button("Larger text") { fontSize = min(fontSize + 2, 36) }
                        Button("Smaller text") { fontSize = max(fontSize - 2, 12) }
                    } else {
                        Picker("Reading mode (this title)", selection: titleModeBinding) {
                            Text("Default").tag("")
                            Text("Scroll").tag("scroll")
                            Text("Tap left / right").tag("tap")
                            Text("One page at a time").tag("paged")
                        }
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
        .onDisappear {
            store.flushProgress()
            store.flushHistory()
        }
        .translator(texts: tTexts, target: targetLang, nonce: tNonce,
                    onDone: { finishTranslate($0) },
                    onError: { failTranslate($0) })
    }

    // MARK: manga

    var mangaView: some View {
        MangaReaderView(
            urls: pages.map { $0.url },
            headers: headers,
            mode: mode,
            rtl: readerRTL,
            startPage: startPage,
            startFrac: startFrac,
            boxes: boxes,
            showTranslation: showTranslated,
            onPage: { p, f in handlePage(p, f) },
            onTap: { withAnimation { barsHidden.toggle() } },
            onScrollBegan: { if !barsHidden { withAnimation { barsHidden = true } } }
        )
        .ignoresSafeArea()
        .overlay(alignment: .bottom) {
            VStack(spacing: 10) {
                if !pages.isEmpty, curPage >= pages.count - 1, index + 1 < chapters.count {
                    Button { index += 1 } label: {
                        Label("Next chapter", systemImage: "chevron.right.circle.fill")
                    }
                    .buttonStyle(.borderedProminent)
                }
                if !pages.isEmpty {
                    Text("\(min(curPage + 1, pages.count)) / \(pages.count)")
                        .font(.caption.monospacedDigit())
                        .padding(.horizontal, 10).padding(.vertical, 4)
                        .background(.ultraThinMaterial)
                        .clipShape(Capsule())
                }
            }
            .padding(.bottom, 14)
        }
    }

    func handlePage(_ p: Int, _ f: Double) {
        curPage = p
        guard !pages.isEmpty else { return }
        store.setProgress(entry.id, chapter.url, page: p, frac: f, total: pages.count)
        store.touchHistory(entry, type, chapter, page: p + 1, total: pages.count)
        if p >= pages.count - 1, !readMarked {
            readMarked = true
            store.setRead(entry.id, urls: [chapter.url], read: true)
        }
    }

    // MARK: novel

    var novelView: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 14) {
                    let list = shownParagraphs
                    ForEach(list.indices, id: \.self) { i in
                        Text(list[i]).font(.system(size: fontSize))
                            .id(i)
                            .onAppear {
                                novelAppeared(i)
                                if i == list.count - 1 { novelEnd(true) }
                            }
                            .onDisappear {
                                novelDisappeared(i)
                                if i == list.count - 1 { novelEnd(false) }
                            }
                    }
                    if index + 1 < chapters.count {
                        Button("Next chapter") { index += 1 }
                            .buttonStyle(.borderedProminent).padding(24)
                    }
                }
                .padding()
            }
            .onChange(of: loading) { isLoading in
                if !isLoading { restoreNovelPosition(proxy) }
            }
        }
        .id(index)
    }

    /// Po załadowaniu rozdziału skacze do zapisanego miejsca i dopiero wtedy zaczyna śledzić pozycję.
    func restoreNovelPosition(_ proxy: ScrollViewProxy) {
        guard type == .novel, !paragraphs.isEmpty else { return }
        novelReady = false
        let target = novelStart
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            if target > 0 { proxy.scrollTo(target, anchor: .top) }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                novelTop = target
                novelReady = true
                if novelEndVisible { novelEnd(true) }
            }
        }
    }

    func novelAppeared(_ i: Int) {
        guard novelReady, i < novelTop else { return }      // przewijanie w górę: górny widoczny akapit
        novelTop = i
        novelSave()
    }

    func novelDisappeared(_ i: Int) {
        guard novelReady, i + 1 > novelTop, i + 1 < paragraphs.count else { return }   // przewijanie w dół
        novelTop = i + 1
        novelSave()
    }

    func novelSave() {
        guard !readMarked, !paragraphs.isEmpty else { return }
        store.setProgress(entry.id, chapter.url, page: novelTop, frac: 0, total: paragraphs.count)
        store.touchHistory(entry, type, chapter, page: novelTop + 1, total: paragraphs.count)
    }

    /// Koniec tekstu widoczny przez chwilę = rozdział przeczytany.
    func novelEnd(_ visible: Bool) {
        novelEndVisible = visible
        guard visible, novelReady else { return }
        Task {
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            if novelEndVisible, !readMarked {
                readMarked = true
                store.setRead(entry.id, urls: [chapter.url], read: true)
            }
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
        appLog("error", "translate", source: entry.sourceId, operation: "translate", msg,
               details: "chapter: \(chapter.name)\ntarget: \(targetLang)")
    }

    // MARK: loading

    func load() async {
        loading = true
        error = nil
        pages = []
        paragraphs = []
        translated = nil
        boxes = [:]
        barsHidden = false
        curPage = 0
        readMarked = false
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
                // pozycja startowa: zapisany postęp (jeśli rozdział nieskończony), inaczej od góry
                let isRead = store.item(entry.id)?.read.contains(chapter.url) ?? false
                if !isRead, let pr = store.progressFor(entry.id, chapter.url), pr.page < urls.count {
                    startPage = pr.page
                    startFrac = pr.frac
                } else {
                    startPage = 0
                    startFrac = 0
                }
                curPage = startPage
                pages = urls.enumerated().map { ReaderPage(id: $0.offset, url: $0.element) }
                store.touchHistory(entry, type, chapter, page: startPage + 1, total: urls.count)
            } else {
                var html = local ? store.localContent(entry, chapter) : nil
                if html == nil {
                    guard let eng = eng else { throw AppError("Source is not installed.") }
                    html = try await eng.content(chapter.url)
                }
                let paras = htmlToParagraphs(html ?? "")
                // pozycja startowa: zapisany akapit (jeśli rozdział nieskończony), inaczej od góry
                let isRead = store.item(entry.id)?.read.contains(chapter.url) ?? false
                if !isRead, let pr = store.progressFor(entry.id, chapter.url), pr.page < paras.count {
                    novelStart = pr.page
                } else {
                    novelStart = 0
                }
                novelTop = novelStart
                novelReady = false
                paragraphs = paras
                store.touchHistory(entry, type, chapter, page: novelStart + 1, total: paras.count)
            }
        } catch {
            self.error = error.localizedDescription
        }
    }
}
