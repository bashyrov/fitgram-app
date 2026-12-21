import Foundation

/// Decides when to ask for an App Store rating: right after a photo scan was
/// saved, once the user has saved a few, and at most once per app version.
/// StoreKit still has the last word (max. three prompts a year).
struct ReviewPromptPolicy {
    static let requiredScans = 2

    private static let scanCountKey = "review.savedScanCount"
    private static let promptedVersionKey = "review.promptedVersion"

    private let defaults: UserDefaults
    private let appVersion: String

    init(
        defaults: UserDefaults = .standard,
        appVersion: String = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    ) {
        self.defaults = defaults
        self.appVersion = appVersion
    }

    /// Records a saved scan and returns `true` when this is the moment to ask.
    /// Returning `true` uses up the prompt for this app version.
    func registerSavedScan() -> Bool {
        let count = defaults.integer(forKey: Self.scanCountKey) + 1
        defaults.set(count, forKey: Self.scanCountKey)
        guard
            count >= Self.requiredScans,
            defaults.string(forKey: Self.promptedVersionKey) != appVersion
        else { return false }
        defaults.set(appVersion, forKey: Self.promptedVersionKey)
        return true
    }
}
