import SwiftUI

@main
struct ProchainApp: App {
    @State private var store = Store()

    var body: some Scene {
        WindowGroup {
            HomeView()
                .environment(store)
        }
    }
}
