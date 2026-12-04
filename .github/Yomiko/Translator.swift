import SwiftUI
import UIKit
import Vision
import Translation

// MARK: - Tłumaczenie tekstu (Apple Translation, iOS 18+, na urządzeniu)

@available(iOS 18.0, *)
struct TranslateModifier: ViewModifier {
    let texts: [String]
    let target: String
    let nonce: Int
    let onDone: ([String]) -> Void
    let onError: (String) -> Void
    @State private var config: TranslationSession.Configuration?

    func body(content: Content) -> some View {
        content
            .onChange(of: nonce) { _ in
                guard nonce > 0 else { return }
                let t = Locale.Language(identifier: target)
                if config?.target == t {
                    config?.invalidate()
                } else {
                    config = TranslationSession.Configuration(source: nil, target: t)
                }
            }
            .translationTask(config) { session in
                do {
                    let reqs = texts.enumerated().map {
                        TranslationSession.Request(sourceText: $0.element, clientIdentifier: String($0.offset))
                    }
                    let res = try await session.translations(from: reqs)
                    var out = Array(repeating: "", count: texts.count)
                    for r in res {
                        if let id = r.clientIdentifier, let i = Int(id), i < out.count { out[i] = r.targetText }
                    }
                    await MainActor.run { onDone(out) }
                } catch {
                    await MainActor.run { onError(error.localizedDescription) }
                }
            }
    }
}

extension View {
    @ViewBuilder
    func translator(texts: [String], target: String, nonce: Int,
                    onDone: @escaping ([String]) -> Void,
                    onError: @escaping (String) -> Void) -> some View {
        if #available(iOS 18.0, *) {
            self.modifier(TranslateModifier(texts: texts, target: target, nonce: nonce,
                                            onDone: onDone, onError: onError))
        } else {
            self
        }
    }
}

// MARK: - OCR stron mangi (Vision)

struct OCRBox: Identifiable {
    let id = UUID()
    var rect: CGRect          // znormalizowany, początek w lewym górnym rogu
    var text: String
    var translated: String = ""
}

func isCJK(_ s: String) -> Bool {
    for u in s.unicodeScalars {
        let v = u.value
        if (0x3040...0x30FF).contains(v) || (0x4E00...0x9FFF).contains(v) || (0xAC00...0xD7AF).contains(v) {
            return true
        }
    }
    return false
}

enum OCR {
    static func recognize(_ image: UIImage) async -> [OCRBox] {
        await Task.detached(priority: .userInitiated) { () -> [OCRBox] in
            guard let cg = image.cgImage else { return [] }
            let req = VNRecognizeTextRequest()
            req.recognitionLevel = .accurate
            req.usesLanguageCorrection = false
            let wanted = ["ja-JP", "ko-KR", "zh-Hans", "zh-Hant", "en-US"]
            let supported = (try? req.supportedRecognitionLanguages()) ?? []
            let langs = wanted.filter { supported.contains($0) }
            if !langs.isEmpty { req.recognitionLanguages = langs }
            let handler = VNImageRequestHandler(cgImage: cg, options: [:])
            do { try handler.perform([req]) } catch { return [] }

            var lines: [(CGRect, String)] = []
            for o in (req.results ?? []) {
                guard let top = o.topCandidates(1).first, top.confidence > 0.3, !top.string.isEmpty else { continue }
                let bb = o.boundingBox
                lines.append((CGRect(x: bb.minX, y: 1 - bb.maxY, width: bb.width, height: bb.height), top.string))
            }
            return group(lines)
        }.value
    }

    /// Łączy sąsiadujące linie w "dymki".
    private static func group(_ lines: [(CGRect, String)]) -> [OCRBox] {
        let n = lines.count
        if n == 0 { return [] }
        var parent = Array(0..<n)
        func find(_ x: Int) -> Int {
            var x = x
            while parent[x] != x { parent[x] = parent[parent[x]]; x = parent[x] }
            return x
        }
        let pad: CGFloat = 0.015
        for i in 0..<n {
            for j in (i + 1)..<n {
                let a = lines[i].0.insetBy(dx: -pad, dy: -pad)
                let b = lines[j].0.insetBy(dx: -pad, dy: -pad)
                if a.intersects(b) { parent[find(i)] = find(j) }
            }
        }
        var groups: [Int: [Int]] = [:]
        for i in 0..<n { groups[find(i), default: []].append(i) }

        var out: [OCRBox] = []
        for (_, idxs) in groups {
            let items = idxs.map { lines[$0] }
            let cjk = items.contains { isCJK($0.1) }
            let sorted = cjk ? items.sorted { $0.0.maxX > $1.0.maxX } : items.sorted { $0.0.minY < $1.0.minY }
            let text = sorted.map { $0.1 }.joined(separator: cjk ? "" : " ")
            var rect = items[0].0
            for it in items.dropFirst() { rect = rect.union(it.0) }
            out.append(OCRBox(rect: rect, text: text))
        }
        return out.sorted { $0.rect.minY < $1.rect.minY }
    }
}
