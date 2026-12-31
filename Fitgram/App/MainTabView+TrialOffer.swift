import SwiftUI
import UIKit

extension MainTabView {
    /// Offers the trial after the first meals. Skipped, and tried again on the
    /// next save, while anything else is on screen or the trial is not available.
    func offerTrialIfDue() async {
        let policy = TrialOfferPolicy()
        let userID = authUser.id
        guard isTrialOfferDue(policy, userID: userID) else { return }
        // Let the add-meal screen close and the meal show up on Today first.
        try? await Task.sleep(for: .seconds(3))
        guard
            !Task.isCancelled,
            let offerings = try? await subscriptionService.offerings(),
            offerings.contains(where: { $0.trialDays != nil }),
            // State may have changed while waiting.
            isTrialOfferDue(policy, userID: userID),
            !askedForReviewRecently,
            Self.isNothingPresented
        else { return }
        paywallCoordinator.present(.firstMeals)
        if paywallCoordinator.activeTrigger == .firstMeals {
            policy.markShown(userID: userID)
        }
    }

    private func isTrialOfferDue(_ policy: TrialOfferPolicy, userID: String) -> Bool {
        policy.isDue(
            savedMeals: mealRepository.mealCount(forUser: userID),
            isPremium: subscriptionService.snapshot.isPremium,
            userID: userID)
    }

    /// The rating prompt has the same moment; never show both.
    private var askedForReviewRecently: Bool {
        guard let reviewAskedAt else { return false }
        return Date().timeIntervalSince(reviewAskedAt) < 60
    }

    private static var isNothingPresented: Bool {
        let scene = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }
        guard let root = scene?.keyWindow?.rootViewController else { return false }
        return root.presentedViewController == nil
    }
}
