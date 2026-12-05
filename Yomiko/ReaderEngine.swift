import SwiftUI
import UIKit
import ImageIO

enum ReaderMode: String {
    case scroll    // ciągłe przewijanie
    case tap       // przewijanie + kliknięcie lewo/prawo przeskakuje do kolejnego obrazu
    case paged     // jeden obraz na ekranie, wyśrodkowany, bez przesuwania
}

// MARK: - Image probing / loading

enum PageImages {
    static let cache: NSCache<NSString, UIImage> = {
        let c = NSCache<NSString, UIImage>()
        c.totalCostLimit = 220 * 1024 * 1024
        return c
    }()

    static func cost(_ img: UIImage) -> Int {
        Int(img.size.width * img.scale * img.size.height * img.scale * 4)
    }

    static func pixelSize(_ src: CGImageSource) -> CGSize? {
        guard let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any],
              let w = props[kCGImagePropertyPixelWidth] as? Int,
              let h = props[kCGImagePropertyPixelHeight] as? Int,
              w > 0, h > 0 else { return nil }
        return CGSize(width: w, height: h)
    }

    /// Czyta tylko początek pliku, żeby poznać wymiary (układ strony bez pobierania całego obrazu).
    static func probe(_ s: String, headers: [String: String]) async -> CGSize? {
        guard let url = URL(string: s) else { return nil }
        if url.isFileURL {
            guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
            return pixelSize(src)
        }
        var req = URLRequest(url: url)
        req.timeoutInterval = 20
        req.setValue(defaultUserAgent, forHTTPHeaderField: "User-Agent")
        for (k, v) in headers { req.setValue(v, forHTTPHeaderField: k) }
        req.setValue("bytes=0-65535", forHTTPHeaderField: "Range")
        do {
            let (bytes, resp) = try await URLSession.shared.bytes(for: req)
            if let h = resp as? HTTPURLResponse, h.statusCode >= 400 { return nil }
            let src = CGImageSourceCreateIncremental(nil)
            var data = Data()
            var n = 0
            for try await b in bytes {
                data.append(b)
                n += 1
                if n % 2048 == 0 {
                    CGImageSourceUpdateData(src, data as CFData, false)
                    if let sz = pixelSize(src) { return sz }
                }
                if n >= 400_000 { break }
            }
            CGImageSourceUpdateData(src, data as CFData, true)
            return pixelSize(src)
        } catch {
            return nil
        }
    }

    /// Pobiera i dekoduje stronę (zmniejszoną do rozsądnej szerokości). Zwraca nil przy błędzie.
    static func fetch(_ s: String, headers: [String: String]) async -> UIImage? {
        if let c = cache.object(forKey: s as NSString) { return c }
        guard let url = URL(string: s) else { return nil }
        let data: Data
        do {
            if url.isFileURL {
                data = try Data(contentsOf: url, options: .mappedIfSafe)
            } else {
                var req = URLRequest(url: url)
                req.timeoutInterval = 45
                req.setValue(defaultUserAgent, forHTTPHeaderField: "User-Agent")
                for (k, v) in headers { req.setValue(v, forHTTPHeaderField: k) }
                let (d, resp) = try await URLSession.shared.data(for: req)
                if let h = resp as? HTTPURLResponse, h.statusCode >= 400 { return nil }
                data = d
            }
        } catch {
            return nil
        }
        let img = await Task.detached(priority: .userInitiated) { () -> UIImage? in
            PageImages.decode(data)
        }.value
        if let img = img { cache.setObject(img, forKey: s as NSString, cost: cost(img)) }
        return img
    }

    static func decode(_ data: Data) -> UIImage? {
        guard let src = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary),
              let size = pixelSize(src) else { return nil }
        let w = size.width, h = size.height
        var scale = min(1.0, 2000.0 / w)             // szerokość do ok. 2000 px
        if h * scale > 15000 { scale = 15000 / h }   // limit tekstur GPU
        let maxDim = Int(max(w, h) * scale)
        let opts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxDim
        ]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) else { return nil }
        return UIImage(cgImage: cg)
    }
}

// MARK: - Page cell

final class PageCell: UIView {
    let imageView = UIImageView()
    let spinner = UIActivityIndicatorView(style: .large)
    let label = UILabel()
    var task: Task<Void, Never>?
    var loaded = false
    var boxes: [OCRBox] = []
    private var overlays: [UILabel] = []
    var fit = false {
        didSet {
            imageView.contentMode = fit ? .scaleAspectFit : .scaleToFill
            setNeedsLayout()
        }
    }

    /// Prostokąt, który faktycznie zajmuje obraz (przy trybie „fit” jest wyśrodkowany).
    private var displayRect: CGRect {
        guard fit, let img = imageView.image, img.size.width > 0, img.size.height > 0 else { return bounds }
        let s = min(bounds.width / img.size.width, bounds.height / img.size.height)
        let w = img.size.width * s
        let h = img.size.height * s
        return CGRect(x: (bounds.width - w) / 2, y: (bounds.height - h) / 2, width: w, height: h)
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = UIColor(white: 0.09, alpha: 1)
        imageView.contentMode = .scaleToFill
        imageView.clipsToBounds = true
        addSubview(imageView)
        spinner.color = .lightGray
        addSubview(spinner)
        label.textColor = .lightGray
        label.font = .systemFont(ofSize: 12)
        label.textAlignment = .center
        label.numberOfLines = 0
        addSubview(label)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layoutSubviews() {
        super.layoutSubviews()
        imageView.frame = bounds
        let cy = min(bounds.height / 2, 160)
        spinner.center = CGPoint(x: bounds.midX, y: cy)
        label.frame = CGRect(x: 12, y: cy + 28, width: max(0, bounds.width - 24), height: 40)
        let d = displayRect
        for (i, l) in overlays.enumerated() where i < boxes.count {
            let r = boxes[i].rect
            l.frame = CGRect(x: d.minX + r.minX * d.width - 4, y: d.minY + r.minY * d.height - 4,
                             width: r.width * d.width + 8, height: r.height * d.height + 8)
            l.font = .systemFont(ofSize: max(8, min(18, r.height * d.height * 0.4)))
        }
    }

    func showLoading(_ text: String?) {
        if imageView.image == nil { spinner.startAnimating() }
        label.text = text
    }

    func showImage(_ img: UIImage) {
        imageView.image = img
        spinner.stopAnimating()
        label.text = nil
        setNeedsLayout()
    }

    func reset() {
        task?.cancel()
        task = nil
        imageView.image = nil
        loaded = false
        spinner.stopAnimating()
        label.text = nil
    }

    func setBoxes(_ b: [OCRBox], visible: Bool) {
        overlays.forEach { $0.removeFromSuperview() }
        overlays = []
        boxes = visible ? b.filter { !$0.translated.isEmpty } : []
        for box in boxes {
            let l = UILabel()
            l.text = box.translated
            l.numberOfLines = 0
            l.textAlignment = .center
            l.textColor = .black
            l.backgroundColor = UIColor.white.withAlphaComponent(0.92)
            l.adjustsFontSizeToFitWidth = true
            l.minimumScaleFactor = 0.4
            l.layer.cornerRadius = 4
            l.clipsToBounds = true
            addSubview(l)
            overlays.append(l)
        }
        setNeedsLayout()
    }
}

// MARK: - The reader (UIScrollView based: stable layout, no jumps, pinch zoom, tap zones)

final class MangaReaderScrollView: UIScrollView, UIScrollViewDelegate, UIGestureRecognizerDelegate {
    var mode: ReaderMode = .scroll {
        didSet { if oldValue != mode { modeChanged() } }
    }
    var rtl = false
    var onPage: ((Int, Double) -> Void)?
    var onTap: (() -> Void)?
    var onScrollBegan: (() -> Void)?

    private var urls: [String] = []
    private var headers: [String: String] = [:]
    private var cells: [PageCell] = []
    private var ratios: [CGFloat?] = []
    private var zoom: CGFloat = 1
    private var pinchStartZoom: CGFloat = 1
    private var needsInitialLayout = false
    private var pendingStart: (page: Int, frac: Double) = (0, 0)
    private var lastReport: (Int, Double) = (-1, -1)
    private var probeQueue: [Int] = []
    private var probing = 0
    private var probeAttempts: [Int: Int] = [:]
    private var gen = 0
    private var lastBoxesKey = ""

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .black
        delegate = self
        contentInsetAdjustmentBehavior = .never
        showsHorizontalScrollIndicator = false
        showsVerticalScrollIndicator = true
        isDirectionalLockEnabled = true
        alwaysBounceHorizontal = false

        let pinch = UIPinchGestureRecognizer(target: self, action: #selector(handlePinch(_:)))
        pinch.delegate = self
        addGestureRecognizer(pinch)
        let dbl = UITapGestureRecognizer(target: self, action: #selector(handleDouble(_:)))
        dbl.numberOfTapsRequired = 2
        addGestureRecognizer(dbl)
        let single = UITapGestureRecognizer(target: self, action: #selector(handleTap(_:)))
        single.require(toFail: dbl)
        addGestureRecognizer(single)
        for dir in [UISwipeGestureRecognizer.Direction.left, .right] {
            let sw = UISwipeGestureRecognizer(target: self, action: #selector(handleSwipe(_:)))
            sw.direction = dir
            sw.delegate = self
            addGestureRecognizer(sw)
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // MARK: configuration

    func configure(urls newURLs: [String], headers newHeaders: [String: String], start: (Int, Double)) {
        guard urls != newURLs else { return }
        teardown()
        gen += 1
        urls = newURLs
        headers = newHeaders
        ratios = Array(repeating: nil, count: newURLs.count)
        cells = newURLs.map { _ in
            let c = PageCell()
            addSubview(c)
            return c
        }
        zoom = 1
        for c in cells { c.fit = (mode == .paged) }
        updateScrollEnabled()
        lastReport = (-1, -1)
        pendingStart = (min(max(0, start.0), max(0, newURLs.count - 1)), min(max(0, start.1), 1))
        needsInitialLayout = true
        setNeedsLayout()
    }

    func shutdown() {
        gen += 1
        teardown()
    }

    private func teardown() {
        for c in cells {
            c.reset()
            c.removeFromSuperview()
        }
        cells = []
        ratios = []
        probeQueue = []
        probing = 0
        probeAttempts = [:]
        contentOffset = .zero
    }

    func setTranslations(_ boxes: [Int: [OCRBox]], visible: Bool) {
        let key = "\(visible)|" + boxes.keys.sorted().map { "\($0):\(boxes[$0]?.filter { !$0.translated.isEmpty }.count ?? 0)" }.joined(separator: ",")
        if key == lastBoxesKey { return }
        lastBoxesKey = key
        for (i, c) in cells.enumerated() { c.setBoxes(boxes[i] ?? [], visible: visible) }
    }

    // MARK: layout

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 0, !cells.isEmpty else { return }
        if needsInitialLayout {
            needsInitialLayout = false
            relayout(keepAnchor: false)
            let p = pendingStart
            let f = cells[p.page].frame
            let y = mode == .paged ? f.minY : f.minY + CGFloat(p.frac) * f.height - bounds.height * 0.4
            contentOffset = CGPoint(x: 0, y: max(0, y))
            clampOffset()
            queueProbes(around: p.page)
            updateVisible()
            reportPage()
        } else if abs(contentSize.width - bounds.width * zoom) > 1
                    || (mode == .paged && abs((cells.first?.frame.height ?? 0) - bounds.height * zoom) > 1) {
            relayout(keepAnchor: true)       // obrót ekranu itp.
            updateVisible()
        }
    }

    private var estimate: CGFloat {
        let known = ratios.compactMap { $0 }.sorted()
        return known.isEmpty ? 1.45 : known[known.count / 2]
    }

    private func pageIndex(atY y: CGFloat) -> Int {
        var lo = 0
        var hi = cells.count - 1
        while lo < hi {
            let mid = (lo + hi + 1) / 2
            if cells[mid].frame.minY <= y { lo = mid } else { hi = mid - 1 }
        }
        return lo
    }

    private func currentAnchor() -> (page: Int, frac: CGFloat)? {
        guard !cells.isEmpty else { return nil }
        let i = pageIndex(atY: max(0, contentOffset.y))
        let f = cells[i].frame
        guard f.height > 0 else { return nil }
        return (i, (contentOffset.y - f.minY) / f.height)
    }

    /// Przelicza układ; z `keepAnchor` utrzymuje na miejscu stronę widoczną u góry (brak przeskoków).
    private func relayout(keepAnchor: Bool) {
        let anchor = keepAnchor ? currentAnchor() : nil
        let w = bounds.width * zoom
        let est = estimate
        var y: CGFloat = 0
        for i in cells.indices {
            let h = mode == .paged ? (bounds.height * zoom).rounded() : (w * (ratios[i] ?? est)).rounded()
            cells[i].frame = CGRect(x: 0, y: y, width: w, height: h)
            y += h
        }
        contentSize = CGSize(width: w, height: y)
        if let a = anchor, cells.indices.contains(a.page) {
            let f = cells[a.page].frame
            let newY = f.minY + a.frac * f.height
            if abs(newY - contentOffset.y) > 0.5 { contentOffset.y = newY }
        }
        clampOffset(onlyIfInvalid: true)
    }

    private func clampOffset(onlyIfInvalid: Bool = false) {
        let maxX = max(0, contentSize.width - bounds.width)
        let maxY = max(0, contentSize.height - bounds.height)
        let x = min(max(contentOffset.x, 0), maxX)
        let y = min(max(contentOffset.y, 0), maxY)
        if x != contentOffset.x || y != contentOffset.y { contentOffset = CGPoint(x: x, y: y) }
    }

    private func setRatio(_ i: Int, _ r: CGFloat) {
        guard cells.indices.contains(i), r > 0.01 else { return }
        if let old = ratios[i], abs(old - r) < 0.001 { return }
        ratios[i] = r
        relayout(keepAnchor: true)
        updateVisible()
    }

    // MARK: probing sizes (so that the layout is known before the images arrive)

    private func queueProbes(around page: Int) {
        var order: [Int] = []
        var d = 0
        while order.count < urls.count {
            if page + d < urls.count { order.append(page + d) }
            if d > 0, page - d >= 0 { order.append(page - d) }
            d += 1
            if d > urls.count { break }
        }
        probeQueue = order
        pumpProbes()
    }

    private func pumpProbes() {
        while probing < 4, !probeQueue.isEmpty {
            let i = probeQueue.removeFirst()
            guard cells.indices.contains(i), ratios[i] == nil else { continue }
            probing += 1
            let url = urls[i]
            let hdrs = headers
            let g = gen
            Task { [weak self] in
                let size = await PageImages.probe(url, headers: hdrs)
                guard let self = self, self.gen == g else { return }
                self.probing -= 1
                if let s = size {
                    self.setRatio(i, s.height / s.width)
                } else {
                    let n = (self.probeAttempts[i] ?? 0) + 1
                    self.probeAttempts[i] = n
                    if n < 4 {
                        Task { [weak self] in
                            try? await Task.sleep(nanoseconds: UInt64(Double(n) * 2_000_000_000))
                            guard let self = self, self.gen == g else { return }
                            self.probeQueue.append(i)
                            self.pumpProbes()
                        }
                    }
                }
                self.pumpProbes()
            }
        }
    }

    // MARK: loading pages (retry until success)

    private func updateVisible() {
        guard !cells.isEmpty, bounds.height > 0 else { return }
        let top = contentOffset.y
        let bottom = top + bounds.height
        let loadFrom = top - bounds.height * 1.5
        let loadTo = bottom + bounds.height * 2.5
        let keepFrom = top - bounds.height * 3
        let keepTo = bottom + bounds.height * 4
        let first = pageIndex(atY: max(0, loadFrom))
        for i in first..<cells.count {
            let f = cells[i].frame
            if f.minY > loadTo { break }
            if f.maxY >= loadFrom { ensureLoaded(i) }
        }
        for i in cells.indices {
            let f = cells[i].frame
            if (f.maxY < keepFrom || f.minY > keepTo), cells[i].loaded || cells[i].task != nil {
                cells[i].reset()
            }
        }
    }

    private func ensureLoaded(_ i: Int) {
        guard cells.indices.contains(i), !cells[i].loaded, cells[i].task == nil else { return }
        let url = urls[i]
        let hdrs = headers
        let g = gen
        cells[i].showLoading(nil)
        cells[i].task = Task { [weak self] in
            var attempt = 0
            while !Task.isCancelled {
                if let img = await PageImages.fetch(url, headers: hdrs) {
                    guard let self = self, self.gen == g else { return }
                    self.apply(img, at: i)
                    return
                }
                attempt += 1
                guard let me = self, me.gen == g, me.cells.indices.contains(i) else { return }
                me.cells[i].showLoading("Couldn’t load this page – retrying… (\(attempt))")
                let delay = min(15.0, pow(1.7, Double(attempt)))
                try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            }
        }
    }

    private func apply(_ img: UIImage, at i: Int) {
        guard cells.indices.contains(i) else { return }
        cells[i].task = nil
        cells[i].loaded = true
        cells[i].showImage(img)
        setRatio(i, img.size.height / img.size.width)
    }

    // MARK: reporting position

    private func reportPage() {
        guard !cells.isEmpty, bounds.height > 0 else { return }
        let y = max(0, contentOffset.y) + bounds.height * 0.4
        var i = pageIndex(atY: min(y, max(0, contentSize.height - 1)))
        let atBottom = contentOffset.y + bounds.height >= contentSize.height - 2
        if atBottom { i = cells.count - 1 }
        let f = cells[i].frame
        let frac = f.height > 0 ? Double(min(max((y - f.minY) / f.height, 0), 1)) : 0
        if i != lastReport.0 || abs(frac - lastReport.1) > 0.02 {
            lastReport = (i, frac)
            onPage?(i, frac)
        }
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        updateVisible()
        reportPage()
    }

    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
        onScrollBegan?()
    }

    // MARK: gestures

    func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }

    private func viewLocation(_ g: UIGestureRecognizer) -> CGPoint {
        let p = g.location(in: self)
        return CGPoint(x: p.x - contentOffset.x, y: p.y - contentOffset.y)
    }

    @objc private func handlePinch(_ g: UIPinchGestureRecognizer) {
        switch g.state {
        case .began: pinchStartZoom = zoom
        case .changed: setZoom(pinchStartZoom * g.scale, around: viewLocation(g))
        default: break
        }
    }

    @objc private func handleDouble(_ g: UITapGestureRecognizer) {
        setZoom(zoom > 1.05 ? 1 : 2.2, around: viewLocation(g))
    }

    private func setZoom(_ z: CGFloat, around loc: CGPoint) {
        let nz = min(4, max(1, z))
        guard abs(nz - zoom) > 0.001, !cells.isEmpty else { return }
        let ratio = nz / zoom
        let ox = (contentOffset.x + loc.x) * ratio - loc.x
        let oy = (contentOffset.y + loc.y) * ratio - loc.y
        let pg = currentPageIndex()
        zoom = nz
        relayout(keepAnchor: false)
        if mode == .paged && nz <= 1.01 {
            contentOffset = CGPoint(x: 0, y: cells[pg].frame.minY)
        } else {
            contentOffset = CGPoint(x: ox, y: oy)
        }
        clampOffset()
        updateScrollEnabled()
        updateVisible()
        reportPage()
    }

    @objc private func handleTap(_ g: UITapGestureRecognizer) {
        let p = viewLocation(g)
        let third = bounds.width / 3
        switch mode {
        case .scroll:
            onTap?()
        case .tap:
            if p.x < third { rtl ? stepForward() : stepBackward() }
            else if p.x > third * 2 { rtl ? stepBackward() : stepForward() }
            else { onTap?() }
        case .paged:
            if zoom > 1.01 { onTap?(); return }
            if p.x < third { rtl ? nextPage() : prevPage() }
            else if p.x > third * 2 { rtl ? prevPage() : nextPage() }
            else { onTap?() }
        }
    }

    @objc private func handleSwipe(_ g: UISwipeGestureRecognizer) {
        guard mode == .paged, zoom <= 1.01 else { return }
        let forward = (g.direction == .left) != rtl      // przesunięcie w lewo = następna strona (LTR)
        if forward { nextPage() } else { prevPage() }
    }

    // MARK: paged mode helpers

    private func currentPageIndex() -> Int {
        guard !cells.isEmpty else { return 0 }
        let y = max(0, contentOffset.y) + bounds.height * 0.4
        return pageIndex(atY: min(y, max(0, contentSize.height - 1)))
    }

    private func updateScrollEnabled() {
        isScrollEnabled = (mode != .paged) || zoom > 1.01
        showsVerticalScrollIndicator = mode != .paged
    }

    private func modeChanged() {
        updateScrollEnabled()
        guard !cells.isEmpty, bounds.width > 0 else {
            for c in cells { c.fit = (mode == .paged) }
            return
        }
        let pg = currentPageIndex()
        zoom = 1
        for c in cells { c.fit = (mode == .paged) }
        relayout(keepAnchor: false)
        contentOffset = CGPoint(x: 0, y: cells[pg].frame.minY)
        clampOffset()
        updateScrollEnabled()
        updateVisible()
        reportPage()
    }

    private func goToPage(_ i: Int) {
        guard cells.indices.contains(i) else { return }
        onScrollBegan?()
        setContentOffset(CGPoint(x: 0, y: cells[i].frame.minY), animated: false)
    }

    private func nextPage() { goToPage(currentPageIndex() + 1) }
    private func prevPage() { goToPage(currentPageIndex() - 1) }

    private func scrollY(to y: CGFloat) {
        let maxY = max(0, contentSize.height - bounds.height)
        setContentOffset(CGPoint(x: contentOffset.x, y: min(max(0, y), maxY)), animated: true)
    }

    /// Klik w prawo: najpierw przewija wysoką stronę, potem przechodzi do następnej.
    private func stepForward() {
        guard !cells.isEmpty else { return }
        onScrollBegan?()
        let i = pageIndex(atY: contentOffset.y + 1)
        let f = cells[i].frame
        let target = min(contentOffset.y + bounds.height * 0.9, f.maxY - bounds.height)
        if f.maxY - (contentOffset.y + bounds.height) > 8, target > contentOffset.y + 1 {
            scrollY(to: target)
        } else if i + 1 < cells.count {
            scrollY(to: cells[i + 1].frame.minY)
        }
    }

    private func stepBackward() {
        guard !cells.isEmpty else { return }
        onScrollBegan?()
        let i = pageIndex(atY: contentOffset.y + 1)
        let f = cells[i].frame
        if contentOffset.y - f.minY > 8 {
            scrollY(to: max(contentOffset.y - bounds.height * 0.9, f.minY))
        } else if i > 0 {
            let pf = cells[i - 1].frame
            scrollY(to: pf.height > bounds.height ? pf.maxY - bounds.height : pf.minY)
        }
    }
}

// MARK: - SwiftUI wrapper

struct MangaReaderView: UIViewRepresentable {
    let urls: [String]
    let headers: [String: String]
    let mode: ReaderMode
    let rtl: Bool
    let startPage: Int
    let startFrac: Double
    let boxes: [Int: [OCRBox]]
    let showTranslation: Bool
    let onPage: (Int, Double) -> Void
    let onTap: () -> Void
    let onScrollBegan: () -> Void

    func makeUIView(context: Context) -> MangaReaderScrollView {
        let v = MangaReaderScrollView(frame: .zero)
        apply(v)
        v.configure(urls: urls, headers: headers, start: (startPage, startFrac))
        return v
    }

    func updateUIView(_ v: MangaReaderScrollView, context: Context) {
        apply(v)
        v.configure(urls: urls, headers: headers, start: (startPage, startFrac))
        v.setTranslations(boxes, visible: showTranslation)
    }

    private func apply(_ v: MangaReaderScrollView) {
        v.mode = mode
        v.rtl = rtl
        v.onPage = onPage
        v.onTap = onTap
        v.onScrollBegan = onScrollBegan
    }

    static func dismantleUIView(_ uiView: MangaReaderScrollView, coordinator: ()) {
        uiView.shutdown()
    }
}
