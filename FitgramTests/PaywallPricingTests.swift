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

    func testTrialLineShowsZeroThenTheBilledPrice() throws {
        let line = try XCTUnwrap(SubscriptionOffering.stockMonthly.trialPriceLine)
        XCTAssertTrue(line.contains("$0"))
        XCTAssertTrue(line.contains("7"))
        XCTAssertTrue(line.contains("$4.99"))
        let annual = try XCTUnwrap(SubscriptionOffering.stockAnnual.trialPriceLine)
        XCTAssertTrue(annual.contains("$44.99"))
    }

    func testNoTrialLineWhenTheAppleIDAlreadyUsedTheTrial() {
        var monthly = SubscriptionOffering.stockMonthly
        monthly.trialDays = nil
        XCTAssertNil(monthly.trialPriceLine)
    }

    func testMonthlyPlanIsPreselected() {
        XCTAssertEqual([SubscriptionOffering.stockAnnual, .stockMonthly].preselectedID, "monthly")
        XCTAssertEqual([SubscriptionOffering.stockAnnual].preselectedID, "annual")
        XCTAssertNil([SubscriptionOffering]().preselectedID)
    }
}
