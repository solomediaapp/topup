import SwiftUI
import GoogleMobileAds

// MARK: - AdMob banner (free version only)
// v1 uses Google's TEST ad units only, like Dan's other apps did at
// this stage. Swap AdConfig.bannerAdUnitID (and the app id in
// Info.plist) for Dan's real TopUp units before any public release.
// The banner shows only while Remove Ads has not been bought; if the
// banner fails to load, the strip collapses instead of leaving a
// blank band on screen.

enum AdConfig {
    /// Google TEST banner unit (ca-app-pub-3940256099942544/...).
    static let bannerAdUnitID = "ca-app-pub-3940256099942544/2934735716"
    /// Google TEST app id, also in Info.plist (GADApplicationIdentifier).
    static let testAppID = "ca-app-pub-3940256099942544~1458002511"
}

struct AdBannerView: UIViewRepresentable {
    @Binding var loadFailed: Bool

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> BannerView {
        let banner = BannerView(adSize: AdSizeBanner)
        banner.adUnitID = AdConfig.bannerAdUnitID
        banner.rootViewController = Self.topViewController()
        banner.delegate = context.coordinator
        banner.load(Request())
        return banner
    }

    func updateUIView(_ uiView: BannerView, context: Context) {}

    final class Coordinator: NSObject, BannerViewDelegate {
        private let parent: AdBannerView
        init(_ parent: AdBannerView) { self.parent = parent }

        func bannerViewDidReceiveAd(_ bannerView: BannerView) {
            DispatchQueue.main.async { self.parent.loadFailed = false }
        }

        func bannerView(_ bannerView: BannerView, didFailToReceiveAdWithError error: Error) {
            DispatchQueue.main.async { self.parent.loadFailed = true }
        }
    }

    private static func topViewController() -> UIViewController? {
        guard let scene = UIApplication.shared.connectedScenes
            .first(where: { $0.activationState == .foregroundActive }) as? UIWindowScene else { return nil }
        let window = scene.windows.first(where: { $0.isKeyWindow }) ?? scene.windows.first
        var top = window?.rootViewController
        while let presented = top?.presentedViewController { top = presented }
        return top
    }
}
