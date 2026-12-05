import Foundation
import SwiftUI

func formatBytes(_ n: Int64) -> String {
    ByteCountFormatter.string(fromByteCount: n, countStyle: .file)
}
func formatSpeed(_ bytesPerSec: Double) -> String {
    ByteCountFormatter.string(fromByteCount: Int64(bytesPerSec), countStyle: .file) + "/s"
}

/// Kolejka pobierania rozdziałów z postępem i prędkością.
@MainActor
final class DownloadManager: ObservableObject {
    enum State: Equatable {
        case queued
        case running
        case failed(String)
    }

    struct Job: Identifiable {
        let id = UUID()
        let entry: Entry
        let type: SourceType
        let chapter: Chapter
        var state: State = .queued
        var done = 0
        var total = 0
        var bytes: Int64 = 0
        var speed: Double = 0

        var fraction: Double { total > 0 ? Double(done) / Double(total) : 0 }
        var statusText: String {
            switch state {
            case .queued: return "Queued"
            case .failed(let m): return "Failed: \(shortMessage(m, max: 80)) · check logs"
            case .running:
                if type == .manga && total > 0 {
                    return "\(done)/\(total) pages · \(formatBytes(bytes)) · \(formatSpeed(speed))"
                }
                return "Downloading… \(formatBytes(bytes)) · \(formatSpeed(speed))"
            }
        }
    }

    @Published var jobs: [Job] = []
    private var worker: Task<Void, Never>?

    var currentSpeed: Double { jobs.first(where: { $0.state == .running })?.speed ?? 0 }

    func job(_ entryId: String, _ chapterURL: String) -> Job? {
        jobs.first { $0.entry.id == entryId && $0.chapter.url == chapterURL }
    }

    func enqueue(entry: Entry, type: SourceType, chapter: Chapter, chapters: [Chapter], store: Store) {
        if job(entry.id, chapter.url) != nil { return }
        if store.isDownloaded(entry, chapter) { return }
        if store.item(entry.id) == nil { store.toggleLibrary(entry, type: type, chapters: chapters) }
        jobs.append(Job(entry: entry, type: type, chapter: chapter))
        pump(store)
    }

    func cancel(_ id: UUID) {
        jobs.removeAll { $0.id == id }
    }

    func cancelAll() {
        jobs.removeAll()
    }

    func retry(_ id: UUID, store: Store) {
        if let i = jobs.firstIndex(where: { $0.id == id }) {
            jobs[i].state = .queued
            jobs[i].done = 0
            jobs[i].bytes = 0
            jobs[i].speed = 0
        }
        pump(store)
    }

    private func idx(_ id: UUID) -> Int? { jobs.firstIndex { $0.id == id } }

    private func pump(_ store: Store) {
        if worker != nil { return }
        worker = Task { [weak self] in
            while true {
                guard let me = self,
                      let id = me.jobs.first(where: { $0.state == .queued })?.id else { break }
                await me.run(id, store: store)
            }
            self?.worker = nil
        }
    }

    private func run(_ id: UUID, store: Store) async {
        guard let i0 = idx(id) else { return }
        jobs[i0].state = .running
        let job = jobs[i0]
        let dir = store.chapterDir(job.entry, job.chapter)
        do {
            let eng = try store.engine(for: job.entry.sourceId)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let start = Date()
            var bytes: Int64 = 0

            if job.type == .manga {
                let pages = try await eng.pages(job.chapter.url)
                if let i = idx(id) { jobs[i].total = pages.count }
                let headers = eng.headers
                var offset = 0
                while offset < pages.count {
                    guard idx(id) != nil else {          // anulowano
                        try? FileManager.default.removeItem(at: dir)
                        return
                    }
                    let end = min(offset + 3, pages.count)
                    let chunk = Array(offset..<end)
                    let sizes: [Int64] = try await withThrowingTaskGroup(of: Int64.self) { group in
                        for i in chunk {
                            let p = pages[i]
                            group.addTask { try await DownloadManager.fetchPage(p, i, dir, headers) }
                        }
                        var out: [Int64] = []
                        for try await n in group { out.append(n) }
                        return out
                    }
                    bytes += sizes.reduce(0, +)
                    offset = end
                    if let i = idx(id) {
                        jobs[i].done = end
                        jobs[i].bytes = bytes
                        jobs[i].speed = Double(bytes) / max(0.3, Date().timeIntervalSince(start))
                    }
                }
            } else {
                if let i = idx(id) { jobs[i].total = 1 }
                let html = try await eng.content(job.chapter.url)
                try html.write(to: dir.appendingPathComponent("content.html"), atomically: true, encoding: .utf8)
                bytes = Int64(html.utf8.count)
                if let i = idx(id) {
                    jobs[i].done = 1
                    jobs[i].bytes = bytes
                    jobs[i].speed = Double(bytes) / max(0.3, Date().timeIntervalSince(start))
                }
            }

            guard idx(id) != nil else {
                try? FileManager.default.removeItem(at: dir)
                return
            }
            store.update(job.entry.id) { $0.downloaded.insert(job.chapter.url) }
            jobs.removeAll { $0.id == id }
        } catch {
            try? FileManager.default.removeItem(at: dir)
            if let i = idx(id) { jobs[i].state = .failed(error.localizedDescription) }
            appLog("error", "download", source: job.entry.sourceId, operation: "download", error.localizedDescription,
                   details: "title: \(job.entry.title)\nchapter: \(job.chapter.name)\nchapter url: \(job.chapter.url)")
        }
    }

    nonisolated static func fetchPage(_ s: String, _ i: Int, _ dir: URL, _ headers: [String: String]) async throws -> Int64 {
        guard let u = URL(string: s) else { return 0 }
        var req = URLRequest(url: u)
        req.setValue(defaultUserAgent, forHTTPHeaderField: "User-Agent")
        for (k, v) in headers { req.setValue(v, forHTTPHeaderField: k) }
        // ponawia z rosnącym odstępem aż do skutku (maks. 12 prób)
        var lastError = "unknown error"
        for attempt in 0..<12 {
            if Task.isCancelled { break }
            do {
                let (data, resp) = try await URLSession.shared.data(for: req)
                if let h = resp as? HTTPURLResponse, h.statusCode >= 400 {
                    lastError = "HTTP \(h.statusCode)"
                } else if data.isEmpty {
                    lastError = "empty response"
                } else {
                    try data.write(to: dir.appendingPathComponent(String(format: "%04d.img", i)))
                    return Int64(data.count)
                }
            } catch {
                lastError = error.localizedDescription
            }
            let delay = min(15.0, pow(1.7, Double(attempt + 1)))
            try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
        }
        throw AppError("Page \(i + 1) failed after retries: \(lastError)")
    }
}
