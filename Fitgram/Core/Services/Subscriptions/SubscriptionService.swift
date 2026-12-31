import Foundation
import OSLog

/// Provider-agnostic interface for the premium-subscription feature.
/// `StoreKitSubscriptionService` powers production purchases; the mock
/// implementation stays available for previews, DEBUG bypasses, and tests.
@MainActor
protocol SubscriptionService: Sendable {
    /// Currently published entitlement snapshot. Views @Observable-bind
    /// to its `isPremium` for gating.
    var snapshot: SubscriptionSnapshot { get }

    /// Refresh from the provider (cached customer info or remote pull).
    func refresh() async

    /// Fetches available offerings — packages the user can buy.
    func offerings() async throws -> [SubscriptionOffering]

    /// Initiates purchase. Implementation handles StoreKit interaction
    /// + receipt validation via the provider.
    func purchase(_ offering: SubscriptionOffering) async throws -> SubscriptionSnapshot

    /// "Restore Purchases" — required by App Store guideline 3.1.1.
    func restore() async throws -> SubscriptionSnapshot
}

/// Snapshot of the user's subscription state. Views read `isPremium` to
/// gate features.
struct SubscriptionSnapshot: Equatable, Sendable {
    var isPremium: Bool
    var activeProductID: String?
    var expirationDate: Date?
    var willRenew: Bool
    var isTrial: Bool

    static let free = SubscriptionSnapshot(
        isPremium: false,
        activeProductID: nil,
        expirationDate: nil,
        willRenew: false,
        isTrial: false
    )

    static let premiumMock = SubscriptionSnapshot(
        isPremium: true,
        activeProductID: "fitgram_premium_monthly",
        expirationDate: Date().addingTimeInterval(30 * 24 * 3600),
        willRenew: true,
        isTrial: false
    )
}

/// A purchasable plan surfaced from the provider's offerings.
struct SubscriptionOffering: Identifiable, Equatable, Sendable {
    let id: String
    let productID: String
    let title: String
    let priceLabel: String
    let periodLabel: String
    let isFeatured: Bool
    var trialDays: Int?
    /// Zero in the store currency ("0 zł"), shown as the price of the trial.
    var zeroPriceLabel: String?
    /// Annual plans: the price spread per month (e.g. "16,67 zł").
    var monthlyEquivalentLabel: String?
    /// Annual plans: percent saved versus paying monthly for a year.
    var savingsPercent: Int?

    static let monthlyTitle = "Fitgram Pro Monthly"
    static let yearlyTitle = "Fitgram Pro Yearly"

    /// Plans for `MockSubscriptionService` (previews and tests) only. The real
    /// paywall takes its prices from App Store Connect via
    /// `Product.displayPrice` and never falls back to these.
    static let stockMonthly = SubscriptionOffering(
        id: "monthly",
        productID: "fitgram_premium_monthly",
        title: monthlyTitle,
        priceLabel: "$4.99",
        periodLabel: L("/ month"),
        isFeatured: false,
        trialDays: 7,
        zeroPriceLabel: "$0"
    )

    static let stockAnnual = SubscriptionOffering(
        id: "annual",
        productID: "fitgram_premium_yearly",
        title: yearlyTitle,
        priceLabel: "$44.99",
        periodLabel: L("/ year"),
        isFeatured: true,
        trialDays: 7,
        zeroPriceLabel: "$0",
        monthlyEquivalentLabel: "$3.75",
        savingsPercent: 25
    )
}

extension [SubscriptionOffering] {
    /// Monthly is preselected: the smaller amount is the easier first step.
    var preselectedID: String? {
        first { $0.id == "monthly" }?.id ?? first?.id
    }
}

/// Development-only implementation. Lets the paywall UI render full state
/// machines in previews and tests without talking to App Store servers.
/// New accounts must still start free; tests and previews that need Pro
/// opt into the premium snapshot explicitly.
@MainActor
@Observable
final class MockSubscriptionService: SubscriptionService {
    private(set) var snapshot: SubscriptionSnapshot

    init(initialSnapshot: SubscriptionSnapshot = .free) {
        self.snapshot = initialSnapshot
    }

    func refresh() async {
        // Inert. Mock starts from its injected snapshot; tests/previews
        // bump it manually or call `purchase(_:)`.
    }

    func offerings() async throws -> [SubscriptionOffering] {
        try? await Task.sleep(nanoseconds: 200_000_000)
        return [SubscriptionOffering.stockAnnual, SubscriptionOffering.stockMonthly]
    }

    func purchase(_ offering: SubscriptionOffering) async throws -> SubscriptionSnapshot {
        try? await Task.sleep(nanoseconds: 400_000_000)
        snapshot = SubscriptionSnapshot(
            isPremium: true,
            activeProductID: offering.productID,
            expirationDate: Date().addingTimeInterval(offering.id == "annual" ? 365 : 30 * 24 * 3600),
            willRenew: true,
            isTrial: offering.trialDays != nil
        )
        Logger.persistence.notice("Mock purchase \(offering.productID, privacy: .public)")
        return snapshot
    }

    func restore() async throws -> SubscriptionSnapshot {
        try? await Task.sleep(nanoseconds: 300_000_000)
        return snapshot
    }
}
