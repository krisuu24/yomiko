import SwiftUI

@main
struct YomikoApp: App {
    @StateObject private var store = Store()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .onOpenURL { store.handleURL($0) }
        }
    }
}
