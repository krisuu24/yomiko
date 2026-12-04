import SwiftUI

struct DownloadsView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var downloads: DownloadManager
    @State var sizes: [String: Int64] = [:]      // id tytułu -> bajty na dysku
    @State var confirmDeleteAll = false

    var downloadedItems: [LibraryItem] {
        store.library.filter { !$0.downloaded.isEmpty }
            .sorted { $0.entry.title.localizedCaseInsensitiveCompare($1.entry.title) == .orderedAscending }
    }
    var totalBytes: Int64 { sizes.values.reduce(0, +) }
    var downloadedCount: Int { store.library.reduce(0) { $0 + $1.downloaded.count } }

    var body: some View {
        NavigationStack {
            List {
                if downloads.jobs.isEmpty && downloadedItems.isEmpty {
                    Text("No downloads yet.\nSwipe a chapter left in a title's page, or use “Download all”.")
                        .foregroundColor(.secondary)
                }

                if !downloads.jobs.isEmpty {
                    Section("In progress") {
                        HStack {
                            Image(systemName: "speedometer")
                            Text(downloads.currentSpeed > 0 ? formatSpeed(downloads.currentSpeed) : "—")
                            Spacer()
                            Text("\(downloads.jobs.count) in queue").foregroundColor(.secondary)
                        }
                        ForEach(downloads.jobs) { j in
                            VStack(alignment: .leading, spacing: 6) {
                                Text(j.entry.title).font(.subheadline).lineLimit(1)
                                Text(j.chapter.name).font(.footnote).foregroundColor(.secondary).lineLimit(1)
                                if j.state == .running {
                                    if j.total > 0 { ProgressView(value: j.fraction) } else { ProgressView() }
                                } else if j.state == .queued {
                                    ProgressView(value: 0)
                                }
                                Text(j.statusText)
                                    .font(.caption)
                                    .foregroundColor(isFailed(j) ? .red : .secondary)
                            }
                            .swipeActions {
                                Button(role: .destructive) { downloads.cancel(j.id) } label: {
                                    Label("Cancel", systemImage: "xmark")
                                }
                                if isFailed(j) {
                                    Button { downloads.retry(j.id, store: store) } label: {
                                        Label("Retry", systemImage: "arrow.clockwise")
                                    }.tint(.blue)
                                }
                            }
                        }
                    }
                }

                if !downloadedItems.isEmpty {
                    Section {
                        ForEach(downloadedItems) { it in
                            NavigationLink {
                                DetailView(entry: it.entry, type: it.type)
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(it.entry.title).lineLimit(2)
                                        Text("\(it.downloaded.count) chapter\(it.downloaded.count == 1 ? "" : "s")")
                                            .font(.caption).foregroundColor(.secondary)
                                    }
                                    Spacer()
                                    Text(sizes[it.id].map { formatBytes($0) } ?? "…")
                                        .font(.footnote).foregroundColor(.secondary)
                                }
                            }
                            .swipeActions {
                                Button(role: .destructive) {
                                    store.deleteAllDownloads(it.entry)
                                } label: { Label("Delete", systemImage: "trash") }
                            }
                        }
                    } header: {
                        HStack {
                            Text("Downloaded")
                            Spacer()
                            Text("\(downloadedCount) chapters · \(formatBytes(totalBytes))")
                        }
                    }
                }
            }
            .navigationTitle("Downloads")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Menu {
                        if !downloads.jobs.isEmpty {
                            Button(role: .destructive) { downloads.cancelAll() } label: {
                                Label("Cancel all downloads", systemImage: "xmark.circle")
                            }
                        }
                        if !downloadedItems.isEmpty {
                            Button(role: .destructive) { confirmDeleteAll = true } label: {
                                Label("Delete all downloaded chapters", systemImage: "trash")
                            }
                        }
                    } label: { Image(systemName: "ellipsis.circle") }
                }
            }
            .confirmationDialog("Delete every downloaded chapter?", isPresented: $confirmDeleteAll,
                                titleVisibility: .visible) {
                Button("Delete all downloads", role: .destructive) {
                    for it in downloadedItems { store.deleteAllDownloads(it.entry) }
                }
                Button("Cancel", role: .cancel) {}
            }
            .task { await refreshSizes() }
            .onChange(of: downloadedCount) { _ in Task { await refreshSizes() } }
            .onChange(of: downloads.jobs.count) { _ in Task { await refreshSizes() } }
        }
    }

    func isFailed(_ j: DownloadManager.Job) -> Bool {
        if case .failed = j.state { return true }
        return false
    }

    func refreshSizes() async {
        let dirs: [(String, URL)] = downloadedItems.map { ($0.id, store.entryDir($0.entry)) }
        let result: [String: Int64] = await Task.detached(priority: .utility) {
            var out: [String: Int64] = [:]
            for (id, url) in dirs { out[id] = dirSize(url) }
            return out
        }.value
        sizes = result
    }
}
