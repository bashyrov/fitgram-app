import Foundation

/// Decides when to offer the free trial again: once per account, after the
/// first few meals, when the user already knows what the diary is for.
struct TrialOfferPolicy {
    static let requiredMeals = 3

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func isDue(savedMeals: Int, isPremium: Bool, userID: String) -> Bool {
        !isPremium && savedMeals >= Self.requiredMeals && !defaults.bool(forKey: Self.key(userID))
    }

    func markShown(userID: String) {
        defaults.set(true, forKey: Self.key(userID))
    }

    private static func key(_ userID: String) -> String {
        "trialOffer.shown.\(userID)"
    }
}
