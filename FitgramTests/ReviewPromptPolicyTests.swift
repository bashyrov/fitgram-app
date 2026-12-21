import XCTest

@testable import Fitgram

final class ReviewPromptPolicyTests: XCTestCase {
    private func makeDefaults() throws -> UserDefaults {
        let suite = "ReviewPromptPolicyTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        addTeardownBlock { defaults.removePersistentDomain(forName: suite) }
        return defaults
    }

    func testAsksOnceAfterSecondSavedScan() throws {
        let policy = ReviewPromptPolicy(defaults: try makeDefaults(), appVersion: "1.0.1")
        XCTAssertFalse(policy.registerSavedScan())
        XCTAssertTrue(policy.registerSavedScan())
        XCTAssertFalse(policy.registerSavedScan())
    }

    func testAsksAgainInANewVersion() throws {
        let defaults = try makeDefaults()
        let old = ReviewPromptPolicy(defaults: defaults, appVersion: "1.0.1")
        _ = old.registerSavedScan()
        XCTAssertTrue(old.registerSavedScan())
        let new = ReviewPromptPolicy(defaults: defaults, appVersion: "1.1.0")
        XCTAssertTrue(new.registerSavedScan())
    }
}
