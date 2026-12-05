import SwiftUI

enum SettingsTab: String, CaseIterable, Identifiable {
    case extensions = "Extensions"
    case suwayomi = "Suwayomi"
    case library = "Library"
    case history = "History"
    case reader = "Reader"
    case backup = "Backup"
    case logs = "Logs"
    case about = "About"
    var id: String { rawValue }
    var icon: String {
        switch self {
        case .extensions: return "puzzlepiece.extension"
        case .suwayomi: return "server.rack"
        case .library: return "folder"
        case .history: return "clock.arrow.circlepath"
        case .reader: return "book"
        case .backup: return "externaldrive"
        case .logs: return "exclamationmark.bubble"
        case .about: return "info.circle"
        }
    }
}

struct SettingsView: View {
    @State var tab: SettingsTab = .extensions

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(SettingsTab.allCases) { t in
                            Button {
                                tab = t
                            } label: {
                                Label(t.rawValue, systemImage: t.icon)
                                    .font(.subheadline)
                                    .padding(.horizontal, 12).padding(.vertical, 7)
                                    .background(tab == t ? Color.accentColor : Color.gray.opacity(0.25))
                                    .foregroundColor(tab == t ? .white : .primary)
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal)
                    .padding(.vertical, 8)
                }
                Group {
                    switch tab {
                    case .extensions: ExtensionsPane()
                    case .suwayomi: SuwayomiPane()
                    case .library: LibraryPane()
                    case .history: HistoryPane()
                    case .reader: ReaderPane()
                    case .backup: BackupPane()
                    case .logs: LogsPane()
                    case .about: AboutPane()
                    }
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}
