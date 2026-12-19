import Foundation

struct UpdateInfo: Identifiable {
    var id: String { version }
    let version: String
    let notes: String
    let pageURL: URL
}

private struct GHRelease: Decodable {
    let tag_name: String
    let html_url: String
    let body: String?
    let draft: Bool
    let prerelease: Bool
}

/// Looks for a newer iOS release on GitHub (tags `v1.0.N`; Android releases use `android-v…` and are ignored here).
enum Updater {
    static let repo = "krisuu24/yomiko"

    static func currentVersion() -> String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
    }

    private static func parts(_ v: String) -> [Int] {
        v.trimmingCharacters(in: .whitespaces)
            .replacingOccurrences(of: "v", with: "", options: .anchored)
            .split(whereSeparator: { ".- ".contains($0) })
            .compactMap { Int($0) }
    }

    static func isNewer(_ latest: String, than current: String) -> Bool {
        let a = parts(latest), b = parts(current)
        for i in 0..<max(a.count, b.count) {
            let x = i < a.count ? a[i] : 0
            let y = i < b.count ? b[i] : 0
            if x != y { return x > y }
        }
        return false
    }

    static func latest() async throws -> UpdateInfo? {
        guard let url = URL(string: "https://api.github.com/repos/\(repo)/releases?per_page=30") else { return nil }
        var req = URLRequest(url: url)
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        req.setValue("Yomiko", forHTTPHeaderField: "User-Agent")
        let (data, resp) = try await URLSession.shared.data(for: req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard code == 200 else { throw AppError("GitHub answered HTTP \(code). Check Settings → Logs.", detail: String(data: data, encoding: .utf8)) }
        let list = try JSONDecoder().decode([GHRelease].self, from: data)
            .filter { !$0.draft && !$0.prerelease && !$0.tag_name.hasPrefix("android-") }
        var best: GHRelease?
        for r in list {
            if best == nil || isNewer(r.tag_name, than: best!.tag_name) { best = r }
        }
        guard let b = best, let page = URL(string: b.html_url) else { return nil }
        let version = b.tag_name.hasPrefix("v") ? String(b.tag_name.dropFirst()) : b.tag_name
        return UpdateInfo(version: version, notes: String((b.body ?? "").trimmingCharacters(in: .whitespacesAndNewlines).prefix(500)), pageURL: page)
    }
}

extension Store {
    /// Automatic checks run at most every 6 hours and respect "Skip this version".
    @MainActor
    func checkForUpdate(manual: Bool) async {
        let d = UserDefaults.standard
        if !manual {
            if !(d.object(forKey: "autoUpdateCheck") as? Bool ?? true) { return }
            if Date().timeIntervalSince1970 - d.double(forKey: "lastUpdateCheck") < 6 * 3600 { return }
        }
        do {
            let info = try await Updater.latest()
            d.set(Date().timeIntervalSince1970, forKey: "lastUpdateCheck")
            if let info = info, Updater.isNewer(info.version, than: Updater.currentVersion()) {
                if manual || d.string(forKey: "skippedUpdate") != info.version { update = info }
            } else if manual {
                message = "You're on the latest version (\(Updater.currentVersion()))."
            }
        } catch {
            LogStore.shared.add(LogEntry(level: "warning", category: "update", operation: "checkForUpdate", message: error.localizedDescription))
            if manual { message = error.localizedDescription }
        }
    }

    func skipUpdate(_ u: UpdateInfo) {
        UserDefaults.standard.set(u.version, forKey: "skippedUpdate")
        update = nil
    }
}
