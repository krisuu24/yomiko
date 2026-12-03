import SwiftUI

struct DownloadsView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var downloads: DownloadManager

    var body: some View {
        NavigationStack {
            List {
                if downloads.jobs.isEmpty {
                    Text("No active downloads.\nSwipe a chapter left in a title's page, or use “Download all”.")
                        .foregroundColor(.secondary)
                } else {
                    Section {
                        HStack {
                            Image(systemName: "speedometer")
                            Text(downloads.currentSpeed > 0 ? formatSpeed(downloads.currentSpeed) : "—")
                            Spacer()
                            Text("\(downloads.jobs.count) in queue").foregroundColor(.secondary)
                        }
                    }
                    Section {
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
            }
            .navigationTitle("Downloads")
            .toolbar {
                if !downloads.jobs.isEmpty {
                    ToolbarItem(placement: .navigationBarTrailing) {
                        Button("Cancel all", role: .destructive) { downloads.cancelAll() }
                    }
                }
            }
        }
    }

    func isFailed(_ j: DownloadManager.Job) -> Bool {
        if case .failed = j.state { return true }
        return false
    }
}
