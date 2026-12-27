import Foundation
import OSLog
import RevenueCat
import StoreKit

/// Reports purchases to an analytics backend. Never decides who has
/// Premium: StoreKit and the Worker do.
@MainActor
protocol PurchaseTracking: AnyObject {
    /// A purchase the app has just made for `userID`.
    func record(_ result: Product.PurchaseResult, for userID: String) async
    /// A subscription that already belongs to `userID` (bought before
    /// tracking existed, restored, or bought on another device).
    func syncExisting(originalTransactionID: UInt64, for userID: String) async
}

/// RevenueCat as an observer: the app keeps buying and finishing
/// transactions with its own StoreKit 2 code, RevenueCat only counts them.
@MainActor
final class RevenueCatPurchaseTracker: PurchaseTracking {
    private static let syncedKey = "revenuecat.syncedPurchases"

    private let apiKey: String
    private let defaults: UserDefaults

    /// `nil` when no App Store key is set, which turns tracking off.
    init?(apiKey: String? = AppConfig.revenueCatAPIKey, defaults: UserDefaults = .standard) {
        guard let apiKey, Self.isAppStoreKey(apiKey) else { return nil }
        self.apiKey = apiKey
        self.defaults = defaults
    }

    /// Only public App Store keys. RevenueCat's `test_` keys belong to its
    /// simulated store and `sk_` keys are secret: neither may ship.
    nonisolated static func isAppStoreKey(_ key: String) -> Bool {
        key.hasPrefix("appl_")
    }

    /// Supabase ids are UUIDs, sent in lower case so that an account is
    /// always the same customer. Anything else is not a real account.
    nonisolated static func customerID(for userID: String) -> String? {
        UUID(uuidString: userID)?.uuidString.lowercased()
    }

    func record(_ result: Product.PurchaseResult, for userID: String) async {
        guard case .success = result, await identify(userID) else { return }
        do {
            _ = try await Purchases.shared.recordPurchase(result)
        } catch {
            log("record", error)
        }
    }

    func syncExisting(originalTransactionID: UInt64, for userID: String) async {
        guard let customer = Self.customerID(for: userID) else { return }
        let entry = "\(customer):\(originalTransactionID)"
        guard !syncedEntries.contains(entry), await identify(userID) else { return }
        do {
            _ = try await Purchases.shared.syncPurchases()
            defaults.set(syncedEntries + [entry], forKey: Self.syncedKey)
        } catch {
            // Tried again on the next refresh.
            log("sync", error)
        }
    }

    private var syncedEntries: [String] {
        defaults.stringArray(forKey: Self.syncedKey) ?? []
    }

    /// Starts the SDK on first use, always with an account, so RevenueCat
    /// never creates anonymous customers.
    private func identify(_ userID: String) async -> Bool {
        guard let customer = Self.customerID(for: userID) else { return false }
        guard Purchases.isConfigured else {
            Purchases.configure(
                with: Configuration.Builder(withAPIKey: apiKey)
                    .with(appUserID: customer)
                    .with(purchasesAreCompletedBy: .myApp, storeKitVersion: .storeKit2)
                    .with(showStoreMessagesAutomatically: false)
                    .build()
            )
            return true
        }
        guard Purchases.shared.appUserID != customer else { return true }
        do {
            _ = try await Purchases.shared.logIn(customer)
            return true
        } catch {
            log("login", error)
            return false
        }
    }

    private func log(_ step: String, _ error: any Error) {
        Logger.networking.notice(
            "RevenueCat \(step, privacy: .public) deferred: \(String(describing: error), privacy: .public)"
        )
    }
}
