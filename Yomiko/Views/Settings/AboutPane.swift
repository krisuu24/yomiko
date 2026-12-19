import SwiftUI

struct AboutPane: View {
    @EnvironmentObject var store: Store
    @AppStorage("autoUpdateCheck") private var autoUpdateCheck = true

    var version: String {
        let info = Bundle.main.infoDictionary
        let v = info?["CFBundleShortVersionString"] as? String ?? "?"
        let b = info?["CFBundleVersion"] as? String ?? "?"
        return "\(v) (\(b))"
    }

    var body: some View {
        List {
            Section {
                VStack(spacing: 10) {
                    Image("Logo")
                        .resizable().scaledToFit()
                        .frame(width: 104, height: 104)
                        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                    Text("Yomiko").font(.title.bold())
                    Text("Manga & novel reader for iOS").foregroundColor(.secondary)
                    Text("Version \(version)").font(.footnote).foregroundColor(.secondary)
                    Text("Created by Krisuu24").font(.headline).padding(.top, 4)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
            }

            Section("Updates") {
                Button("Check for updates") { Task { await store.checkForUpdate(manual: true) } }
                Toggle("Check automatically", isOn: $autoUpdateCheck)
                Text("Updates are installed through AltStore. The popup tells you when a newer version is on GitHub.")
                    .font(.footnote).foregroundColor(.secondary)
            }

            Section("Credits") {
                credit("Krisuu24", "Author and maintainer of Yomiko")
                credit("Suwayomi", "Server that runs Mihon extensions (Suwayomi-Server)")
                credit("Mihon & Keiyoushi", "Extension ecosystem the Suwayomi sources come from")
                credit("LNReader", "Plugin format for novel sources")
                credit("SwiftUI · SwiftSoup", "UI and HTML parsing")
                credit("Apple Vision & Translation", "Text recognition and on-device translation")
            }

            Section {
                Text("Yomiko is an independent project and is not affiliated with Mihon, Suwayomi, Keiyoushi, LNReader or any content provider. You are responsible for the sources and content you use with it.")
                    .font(.footnote).foregroundColor(.secondary)
            }

            Section {
                Text("Problems? Open Settings → Logs, tap Share report and send it along with a short description.")
                    .font(.footnote).foregroundColor(.secondary)
            }
        }
    }

    func credit(_ name: String, _ what: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(name)
            Text(what).font(.caption).foregroundColor(.secondary)
        }
    }
}
