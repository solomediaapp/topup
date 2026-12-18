import SwiftUI
import GoogleMobileAds

@main
struct TopUpApp: App {
    @StateObject private var store = Store()
    @StateObject private var purchases = PurchaseManager()

    init() {
        MobileAds.shared.start()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .environmentObject(purchases)
        }
    }
}
