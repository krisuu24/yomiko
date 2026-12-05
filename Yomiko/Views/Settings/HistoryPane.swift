import SwiftUI

struct HistoryPane: View {
    @EnvironmentObject var store: Store
    @State var tick = 0
    @State var confirmClear = false

    struct DayGroup: Identifiable {
        let day: Date
        let items: [HistoryItem]
        var id: Date { day }
    }

    var groups: [DayGroup] {
        _ = tick
        let cal = Calendar.current
        let dict = Dictionary(grouping: store.history) { cal.startOfDay(for: $0.date) }
        return dict.keys.sorted(by: >).map { DayGroup(day: $0, items: (dict[$0] ?? []).sorted { $0.date > $1.date }) }
    }

    func title(for day: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(day) { return "Today" }
        if cal.isDateInYesterday(day) { return "Yesterday" }
        let f = DateFormatter()
        f.dateStyle = .medium
        return f.string(from: day)
    }

    var body: some View {
        List {
            if groups.isEmpty {
                Text("Nothing read yet. Chapters you open appear here.").foregroundColor(.secondary)
            } else {
                Section {
                    Button(role: .destructive) { confirmClear = true } label: {
                        Label("Clear history", systemImage: "trash")
                    }
                }
            }
            ForEach(groups) { g in
                Section(title(for: g.day)) {
                    ForEach(g.items) { h in
                        NavigationLink {
                            DetailView(entry: h.entry, type: h.type)
                        } label: {
                            HStack(spacing: 10) {
                                Color.clear.aspectRatio(2/3, contentMode: .fit).frame(width: 40)
                                    .overlay(RemoteImage(url: h.entry.cover, headers: store.headers(for: h.entry.sourceId), mode: .fill))
                                    .clipped().cornerRadius(5)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(h.entry.title).lineLimit(2)
                                    Text(detail(h)).font(.caption).foregroundColor(.secondary).lineLimit(1)
                                }
                                Spacer()
                                Text(h.date, style: .time).font(.caption2).foregroundColor(.secondary)
                            }
                        }
                        .swipeActions {
                            Button(role: .destructive) {
                                store.removeHistory(h.id)
                                tick += 1
                            } label: { Label("Remove", systemImage: "trash") }
                        }
                    }
                }
            }
        }
        .onAppear { tick += 1 }
        .confirmationDialog("Clear the whole reading history?", isPresented: $confirmClear, titleVisibility: .visible) {
            Button("Clear history", role: .destructive) {
                store.clearHistory()
                tick += 1
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    func detail(_ h: HistoryItem) -> String {
        var s = h.chapterName
        if let p = h.page, let t = h.total { s += " · page \(p)/\(t)" }
        return s
    }
}
