import XCTest

@testable import Fitgram

@MainActor
final class PurchaseTrackingTests: XCTestCase {
    func testTrackingIsOffWithoutAnAppStoreKey() {
        XCTAssertNil(RevenueCatPurchaseTracker(apiKey: nil))
        XCTAssertNil(RevenueCatPurchaseTracker(apiKey: ""))
        XCTAssertNil(RevenueCatPurchaseTracker(apiKey: "test_abc"))
        XCTAssertNil(RevenueCatPurchaseTracker(apiKey: "sk_abc"))
        XCTAssertNotNil(RevenueCatPurchaseTracker(apiKey: "appl_abc"))
    }

    func testCustomerIsTheAccountIDInLowerCase() {
        XCTAssertEqual(
            RevenueCatPurchaseTracker.customerID(for: "3E8AB7F1-0000-4000-8000-00000000000A"),
            "3e8ab7f1-0000-4000-8000-00000000000a"
        )
    }

    func testSignedOutOrFakeAccountsAreNotTracked() {
        XCTAssertNil(RevenueCatPurchaseTracker.customerID(for: ""))
        XCTAssertNil(RevenueCatPurchaseTracker.customerID(for: "debug-user"))
    }
}
