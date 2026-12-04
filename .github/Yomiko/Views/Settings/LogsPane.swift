import SwiftUI

struct LogsPane: View {
    @EnvironmentObject var store: Store
    @ObservedObject var logs = LogStore.shared
    @State var onlyErrors = false
    @State var copied = false

    var entries: [LogEntry] {
        let all = logs.entries
        return onlyErrors ? all.filter { $0.level == "error" } : all
    }

    var body: some View {
        List {
            Section {
                Toggle("Errors only", isOn: $onlyErrors)
                ShareLink(item: diagnosticsReport(store: store, entries: entries)) {
                    Label("Share report", systemImage: "square.and.arrow.up")
                }
                Button {
                    UIPasteboard.general.string = diagnosticsReport(store: store, entries: entries)
                    copied = true
                } label: {
                    Label(copied ? "Copied" : "Copy report", systemImage: "doc.on.doc")
                }
                Button(role: .destructive) { logs.clear() } label: {
                    Label("Clear logs", systemImage: "trash")
                }
            } footer: {
                Text("The report contains app and iOS versions, your sources and each logged error with the server's response – paste it into a chat or issue to get it diagnosed. It never contains passwords.")
            }

            Section("\(entries.count) entr\(entries.count == 1 ? "y" : "ies")") {
                if entries.isEmpty {
                    Text("No errors logged.").foregroundColor(.secondary)
                }
                ForEach(entries) { e in
                    DisclosureGroup {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(e.message).font(.footnote).textSelection(.enabled)
                            if let d = e.details {
                                Text(d).font(.caption2.monospaced()).foregroundColor(.secondary).textSelection(.enabled)
                            }
                            Button {
                                UIPasteboard.general.string = "\(e.category) \(e.source ?? "") \(e.operation ?? "")\n\(e.message)\n\(e.details ?? "")"
                            } label: { Label("Copy entry", systemImage: "doc.on.doc") }
                                .font(.caption)
                        }
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Image(systemName: icon(e.level)).foregroundColor(color(e.level)).font(.caption)
                                Text(e.category + (e.operation.map { " · " + $0 } ?? "")).font(.caption.bold())
                                Spacer()
                                Text(e.date, style: .time).font(.caption2).foregroundColor(.secondary)
                            }
                            if let s = e.source { Text(s).font(.caption2).foregroundColor(.secondary).lineLimit(1) }
                            Text(e.message).font(.footnote).lineLimit(2)
                        }
                    }
                }
            }
        }
    }

    func icon(_ level: String) -> String {
        switch level {
        case "error": return "xmark.octagon.fill"
        case "warning": return "exclamationmark.triangle.fill"
        default: return "info.circle.fill"
        }
    }

    func color(_ level: String) -> Color {
        switch level {
        case "error": return .red
        case "warning": return .orange
        default: return .blue
        }
    }
}
