import XCTest

@testable import Fitgram

/// Guideline 3.1.2(c): the billed amount leads; the trial and per-month price
/// only appear in small print.
final class PaywallPricingTests: XCTestCase {
    func testCaptionCarriesTrialButNoPrice() {
        let annual = SubscriptionOffering.stockAnnual
        XCTAssertTrue(annual.paywallCTACaption.contains("7"))
        XCTAssertFalse(annual.paywallCTACaption.contains(annual.priceLabel))
        XCTAssertFalse(annual.paywallCTACaption.contains(annual.monthlyEquivalentLabel ?? "-"))
    }

    func testCaptionWithoutTrialOnlySaysCancelAnytime() {
        var annual = SubscriptionOffering.stockAnnual
        annual.trialDays = nil
        XCTAssertEqual(annual.paywallCTACaption, L("Anuluj kiedy chcesz"))
    }
}
