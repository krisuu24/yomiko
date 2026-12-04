import SwiftUI

struct FilterSection: Identifiable {
    let id: Int
    let title: String?
    let defs: [FilterDef]
}

struct FilterSheet: View {
    let defs: [FilterDef]
    @Binding var values: [String: FilterValue]
    var onApply: () -> Void
    @Environment(\.dismiss) var dismiss

    var sections: [FilterSection] {
        var out: [FilterSection] = []
        var cur: [FilterDef] = []
        var curTitle: String? = nil
        for d in defs {
            if !cur.isEmpty && d.group != curTitle {
                out.append(FilterSection(id: out.count, title: curTitle, defs: cur))
                cur = []
            }
            curTitle = d.group
            cur.append(d)
        }
        if !cur.isEmpty { out.append(FilterSection(id: out.count, title: curTitle, defs: cur)) }
        return out
    }

    var body: some View {
        NavigationStack {
            Form {
                ForEach(sections) { sec in
                    Section(sec.title ?? "") {
                        ForEach(sec.defs) { d in
                            FilterRow(def: d, value: binding(d))
                        }
                    }
                }
            }
            .navigationTitle("Filters")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Reset") { values = [:] }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Apply") { onApply(); dismiss() }
                }
            }
        }
    }

    func binding(_ d: FilterDef) -> Binding<FilterValue> {
        Binding(get: { values[d.key] ?? d.initial() }, set: { values[d.key] = $0 })
    }
}

struct FilterRow: View {
    let def: FilterDef
    @Binding var value: FilterValue

    var body: some View {
        switch def.type {
        case "text":
            TextField(def.label, text: textBinding)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
        case "picker":
            Picker(def.label, selection: pickBinding) {
                ForEach(def.options ?? [], id: \.self) { o in Text(o.label).tag(o.value) }
            }
        case "switch":
            Toggle(def.label, isOn: flagBinding)
        case "checkbox":
            DisclosureGroup(def.label) {
                ForEach(def.options ?? [], id: \.self) { o in
                    Toggle(o.label, isOn: multiBinding(o.value))
                }
            }
        case "xcheckbox":
            DisclosureGroup(def.label) {
                ForEach(def.options ?? [], id: \.self) { o in
                    Button {
                        cycle(o.value)
                    } label: {
                        HStack {
                            Text(o.label).foregroundColor(.primary)
                            Spacer()
                            Image(systemName: triIcon(o.value))
                                .foregroundColor(triColor(o.value))
                        }
                    }
                }
            }
        default:
            EmptyView()
        }
    }

    var textBinding: Binding<String> {
        Binding(get: { if case .text(let s) = value { return s }; return "" },
                set: { value = .text($0) })
    }
    var pickBinding: Binding<String> {
        Binding(get: { if case .pick(let s) = value { return s }; return "" },
                set: { value = .pick($0) })
    }
    var flagBinding: Binding<Bool> {
        Binding(get: { if case .flag(let b) = value { return b }; return false },
                set: { value = .flag($0) })
    }
    func multiBinding(_ v: String) -> Binding<Bool> {
        Binding(get: {
            if case .multi(let a) = value { return a.contains(v) }
            return false
        }, set: { on in
            var a: [String] = []
            if case .multi(let cur) = value { a = cur }
            a.removeAll { $0 == v }
            if on { a.append(v) }
            value = .multi(a)
        })
    }

    func triState(_ v: String) -> Int {
        if case .tri(let inc, let exc) = value {
            if inc.contains(v) { return 1 }
            if exc.contains(v) { return 2 }
        }
        return 0
    }
    func cycle(_ v: String) {
        var inc: [String] = []
        var exc: [String] = []
        if case .tri(let i, let e) = value { inc = i; exc = e }
        let s = triState(v)
        inc.removeAll { $0 == v }
        exc.removeAll { $0 == v }
        if s == 0 { inc.append(v) } else if s == 1 { exc.append(v) }
        value = .tri(include: inc, exclude: exc)
    }
    func triIcon(_ v: String) -> String {
        switch triState(v) {
        case 1: return "checkmark.square.fill"
        case 2: return "xmark.square.fill"
        default: return "square"
        }
    }
    func triColor(_ v: String) -> Color {
        switch triState(v) {
        case 1: return .green
        case 2: return .red
        default: return .secondary
        }
    }
}
