import XCTest

@testable import Fitgram

final class TrialOfferPolicyTests: XCTestCase {
    private func makePolicy() throws -> TrialOfferPolicy {
        let suite = "TrialOfferPolicyTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        addTeardownBlock { defaults.removePersistentDomain(forName: suite) }
        return TrialOfferPolicy(defaults: defaults)
    }

    func testDueFromTheThirdMeal() throws {
        let policy = try makePolicy()
        XCTAssertFalse(policy.isDue(savedMeals: 2, isPremium: false, userID: "a"))
        XCTAssertTrue(policy.isDue(savedMeals: 3, isPremium: false, userID: "a"))
        XCTAssertTrue(policy.isDue(savedMeals: 40, isPremium: false, userID: "a"))
    }

    func testNeverForPremium() throws {
        XCTAssertFalse(try makePolicy().isDue(savedMeals: 3, isPremium: true, userID: "a"))
    }

    func testOncePerAccount() throws {
        let policy = try makePolicy()
        policy.markShown(userID: "a")
        XCTAssertFalse(policy.isDue(savedMeals: 5, isPremium: false, userID: "a"))
        XCTAssertTrue(policy.isDue(savedMeals: 5, isPremium: false, userID: "b"))
    }
}
