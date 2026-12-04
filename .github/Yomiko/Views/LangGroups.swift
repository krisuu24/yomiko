import SwiftUI

/// Grupy językowe (zwijane) z przypiętymi językami na górze (domyślnie English).
/// Przypięte grupy są domyślnie rozwinięte; długie przytrzymanie nagłówka przypina / odpina język.
struct LangGroupsView<Item: Identifiable, Row: View>: View {
    @EnvironmentObject var store: Store
    let items: [Item]
    let langOf: (Item) -> String?
    let sortKey: (Item) -> String
    let row: (Item) -> Row
    @State var overrides: [String: Bool] = [:]

    init(items: [Item],
         langOf: @escaping (Item) -> String?,
         sortKey: @escaping (Item) -> String,
         @ViewBuilder row: @escaping (Item) -> Row) {
        self.items = items
        self.langOf = langOf
        self.sortKey = sortKey
        self.row = row
    }

    struct Bucket: Identifiable {
        let key: String
        let name: String
        let items: [Item]
        var id: String { key }
    }

    var buckets: [Bucket] {
        var dict: [String: [Item]] = [:]
        var names: [String: String] = [:]
        for it in items {
            let k = langCanon(langOf(it))
            dict[k, default: []].append(it)
            if names[k] == nil { names[k] = langName(langOf(it)) }
        }
        let pinned = store.pinnedLangs
        let keys = dict.keys.sorted { a, b in
            let ia = pinned.firstIndex(of: a)
            let ib = pinned.firstIndex(of: b)
            switch (ia, ib) {
            case (let x?, let y?): return x < y
            case (_?, nil): return true
            case (nil, _?): return false
            default:
                return (names[a] ?? a).localizedCaseInsensitiveCompare(names[b] ?? b) == .orderedAscending
            }
        }
        return keys.map { key in
            Bucket(key: key, name: names[key] ?? key,
                   items: (dict[key] ?? []).sorted { x, y in sortKey(x).localizedCaseInsensitiveCompare(sortKey(y)) == .orderedAscending })
        }
    }

    func expanded(_ key: String) -> Binding<Bool> {
        Binding(get: { overrides[key] ?? store.pinnedLangs.contains(key) },
                set: { overrides[key] = $0 })
    }

    var body: some View {
        ForEach(buckets) { b in
            let pinned = store.pinnedLangs.contains(b.key)
            DisclosureGroup(isExpanded: expanded(b.key)) {
                ForEach(b.items) { it in row(it) }
            } label: {
                HStack(spacing: 6) {
                    if pinned { Image(systemName: "pin.fill").font(.caption).foregroundColor(.orange) }
                    Text("\(b.name) (\(b.items.count))")
                }
                .contextMenu {
                    Button { store.togglePinned(b.key) } label: {
                        Label(pinned ? "Unpin language" : "Pin language to top", systemImage: pinned ? "pin.slash" : "pin")
                    }
                }
            }
        }
    }
}
