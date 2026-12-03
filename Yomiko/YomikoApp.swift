import SwiftUI

@main
struct YomikoApp: App {
    @StateObject private var store = Store()
    @StateObject private var downloads = DownloadManager()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .environmentObject(downloads)
                .preferredColorScheme(.dark)
                .onOpenURL { store.handleURL($0) }
        }
    }
}
