import SwiftUI

struct ReaderPane: View {
    @EnvironmentObject var store: Store
    @AppStorage("readerMode") var readerMode = "scroll"      // scroll | tap | paged
    @AppStorage("readerRTL") var readerRTL = false
    @AppStorage("novelFontSize") var fontSize = 18.0
    @AppStorage("targetLang") var targetLang = "pl"

    var languageChoices: [String] {
        var set = Set(store.installed.map { langCanon($0.lang) })
        set.formUnion(store.pinnedLangs)
        set.insert("English")
        set.remove("Other")
        return set.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    var body: some View {
        Form {
            Section {
                Picker("Default reading mode", selection: $readerMode) {
                    Text("Scroll").tag("scroll")
                    Text("Tap").tag("tap")
                    Text("Per page").tag("paged")
                }
                .pickerStyle(.segmented)
                if readerMode != "scroll" {
                    Toggle("Right-to-left (left tap / right swipe = next page)", isOn: $readerRTL)
                }
            } header: {
                Text("Manga / manhwa")
            } footer: {
                Text("Scroll: swipe through the chapter. Tap: like scroll, but tapping the right side goes forward and the left side back (tall pages scroll first, then the next image opens). Per page: only one image is shown, centred and fitted to the screen – tap the sides or swipe to change it. In every mode: tap the middle to show or hide the menu, pinch or double-tap to zoom. Your position is saved per chapter. A collection or a single title can override this (Library → Collections & reading mode).")
            }

            Section("Novels") {
                HStack {
                    Text("Text size")
                    Slider(value: $fontSize, in: 12...36, step: 1)
                    Text("\(Int(fontSize))").monospacedDigit()
                }
                Text("The quick brown fox jumps over the lazy dog.").font(.system(size: fontSize))
            }

            Section {
                Picker("Translate to", selection: $targetLang) {
                    ForEach(ReaderView.langs, id: \.0) { Text($0.1).tag($0.0) }
                }
            } header: {
                Text("Translation")
            } footer: {
                Text("On-device translation needs iOS 18 or newer.")
            }

            Section {
                ForEach(languageChoices, id: \.self) { l in
                    Toggle(l, isOn: Binding(get: { store.pinnedLangs.contains(l) },
                                            set: { _ in store.togglePinned(l) }))
                }
            } header: {
                Text("Pinned languages")
            } footer: {
                Text("Pinned languages are listed first (and expanded) in Browse, Search and Extensions. Global search runs only in pinned languages right away; other languages start when you expand them.")
            }

            Section("Favourite sources") {
                Text("\(store.favoriteSources.count) favourite source\(store.favoriteSources.count == 1 ? "" : "s") – swipe a source right in Browse to add one.")
                    .font(.footnote).foregroundColor(.secondary)
                if !store.favoriteSources.isEmpty {
                    Button("Clear favourites", role: .destructive) { store.favoriteSources = [] }
                }
            }
        }
    }
}
