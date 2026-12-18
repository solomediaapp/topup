import Foundation
import StoreKit

// MARK: - TopUp Unlock: one-time non-consumable purchase (StoreKit 2).
// Product id must be created in App Store Connect (In-App Purchases)
// with exactly this id before a purchase can succeed; until then the
// button reports "not available yet" instead of failing silently.
// Pattern follows Dan's other apps (School Tomorrow PurchaseManager).

@MainActor
final class PurchaseManager: ObservableObject {
    static let productId = "com.solomediaapps.topup.unlock"

    @Published var unlocked = false
    @Published private(set) var entitlementChecked = false
    @Published var productPrice: String?
    @Published var purchaseError: String?
    private var product: Product?
    private var lastFetchFailed = false
    private var verifiedThisSession = false

    init() {
        unlocked = UserDefaults.standard.bool(forKey: "topUpUnlocked")
        Task { await loadProduct() }
        Task { await listenForTransactions() }
        Task { await refreshEntitlements() }
    }

    func refreshEntitlements() async {
        var entitled = false
        var sawRevocation = false
        for await result in Transaction.currentEntitlements {
            if case .verified(let transaction) = result,
               transaction.productID == Self.productId {
                if transaction.revocationDate == nil { entitled = true }
                else { sawRevocation = true }
            }
        }
        if entitled {
            verifiedThisSession = true
            setAdsRemoved(true)
        } else if sawRevocation {
            setAdsRemoved(false)
        } else if !verifiedThisSession && !unlocked {
            setAdsRemoved(false)
        }
        entitlementChecked = true
    }

    func loadProduct() async {
        do {
            let products = try await Product.products(for: [Self.productId])
            product = products.first
            productPrice = product?.displayPrice
            lastFetchFailed = false
        } catch {
            lastFetchFailed = true
        }
    }

    func purchase() async {
        purchaseError = nil
        if product == nil { await loadProduct() }
        guard let product else {
            purchaseError = lastFetchFailed
                ? "TopUp Unlock could not be loaded. Check your connection and try again."
                : "TopUp Unlock is not available yet. Nothing was charged."
            return
        }
        do {
            let result = try await product.purchase()
            switch result {
            case .success(let verification):
                if case .verified(let transaction) = verification {
                    verifiedThisSession = true
                    setAdsRemoved(true)
                    await transaction.finish()
                } else {
                    purchaseError = "Purchase could not be verified. Nothing was charged."
                }
            case .userCancelled:
                purchaseError = "Purchase cancelled. Nothing was charged."
            case .pending:
                purchaseError = "Purchase is waiting for approval."
            @unknown default:
                purchaseError = "Purchase did not go through. Nothing was charged."
            }
        } catch {
            purchaseError = "Purchase did not go through. Nothing was charged."
        }
    }

    func restore() async {
        purchaseError = nil
        do {
            try await AppStore.sync()
        } catch {
            purchaseError = "Restore could not reach the App Store. Try again later."
            return
        }
        await refreshEntitlements()
        if !unlocked {
            purchaseError = "No previous TopUp Unlock purchase was found for this Apple ID."
        }
    }

    private func listenForTransactions() async {
        for await update in Transaction.updates {
            if case .verified(let transaction) = update,
               transaction.productID == Self.productId {
                if transaction.revocationDate == nil {
                    verifiedThisSession = true
                    setAdsRemoved(true)
                } else {
                    setAdsRemoved(false)
                }
                await transaction.finish()
            }
        }
    }

    private func setAdsRemoved(_ value: Bool) {
        unlocked = value
        UserDefaults.standard.set(value, forKey: "topUpUnlocked")
    }
}
