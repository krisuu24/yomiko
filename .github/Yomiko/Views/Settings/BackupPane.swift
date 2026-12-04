import SwiftUI
import UniformTypeIdentifiers

struct BackupPane: View {
    enum ImportKind { case yomiko, mihon }

    @EnvironmentObject var store: Store
    @StateObject var importer = MihonImporter()
    @State var exporting = false
    @State var doc = BackupDocument(data: Data())
    @State var importing = false
    @State var importKind = ImportKind.yomiko

    var body: some View {
        Form {
            Section {
                Button {
                    doc = BackupDocument(data: store.makeBackup())
                    exporting = true
                } label: { Label("Export Yomiko backup", systemImage: "square.and.arrow.up") }
                Button {
                    importKind = .yomiko
                    importing = true
                } label: { Label("Import Yomiko backup", systemImage: "square.and.arrow.down") }
            } header: {
                Text("Yomiko backup")
            } footer: {
                Text("Saves your library with read marks and reading positions, repositories, favourite sources, pinned languages and the list of installed sources into a .yomiko file. Downloaded chapters and passwords are not included. Importing merges with what you already have.")
            }

            Section {
                Button {
                    importKind = .mihon
                    importing = true
                } label: { Label("Import Mihon backup (.tachibk)", systemImage: "arrow.down.doc") }
                .disabled(importer.running)

                if importer.running {
                    VStack(alignment: .leading, spacing: 6) {
                        ProgressView(value: Double(importer.done), total: Double(max(importer.total, 1)))
                        Text("\(importer.done) / \(importer.total) titles").font(.caption).foregroundColor(.secondary)
                    }
                }
                if let s = importer.summary { Text(s).font(.footnote) }
                if !importer.problems.isEmpty {
                    DisclosureGroup("\(importer.problems.count) problem\(importer.problems.count == 1 ? "" : "s")") {
                        ForEach(importer.problems, id: \.self) { p in
                            Text(p).font(.caption).foregroundColor(.secondary)
                        }
                    }
                }
            } header: {
                Text("Import from Mihon")
            } footer: {
                Text("Pick a Mihon / Tachiyomi backup (Mihon: More → Settings → Data and storage → Create backup). Yomiko reads the library and read chapters, finds each title on your Suwayomi server (same source, exact title match) and adds it to your library. Needs a connected Suwayomi server with the same extensions installed. Titles that can't be matched are listed above and in Logs.")
            }
        }
        .fileExporter(isPresented: $exporting, document: doc, contentType: .data,
                      defaultFilename: "Yomiko-backup-\(Self.dateString())") { result in
            if case .failure(let e) = result { store.message = "Export failed: \(e.localizedDescription)" }
            else { store.message = "Backup saved." }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.data, .item]) { result in
            handleImport(result)
        }
    }

    static func dateString() -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: Date()) + ".yomiko"
    }

    func handleImport(_ result: Result<URL, Error>) {
        switch result {
        case .failure(let e):
            store.message = e.localizedDescription
        case .success(let url):
            let ok = url.startAccessingSecurityScopedResource()
            defer { if ok { url.stopAccessingSecurityScopedResource() } }
            guard let data = try? Data(contentsOf: url) else {
                store.message = "Can't read the selected file."
                return
            }
            switch importKind {
            case .yomiko:
                do { store.message = try store.restoreBackup(data) }
                catch { store.message = error.localizedDescription }
            case .mihon:
                Task { await importer.run(data: data, store: store) }
            }
        }
    }
}
