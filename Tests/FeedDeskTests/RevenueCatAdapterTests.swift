import XCTest
@testable import FeedDesk
@testable import FeedDeskCore
@testable import FeedDeskRevenueCat

private struct FakeFetcher: OfferingFetching {
    let available: Set<String>

    func offering(identifier: String) async throws -> String? {
        available.contains(identifier) ? identifier : nil
    }
}

private struct FailingFetcher: OfferingFetching {
    func offering(identifier: String) async throws -> String? {
        throw URLError(.notConnectedToInternet)
    }
}

@MainActor
private final class FakePaywall: PaywallPresenting {
    var presented: [String] = []
    var outcome: FeedDeskOfferOutcome = .purchased

    func presentPaywall(for offering: String) async -> FeedDeskOfferOutcome {
        presented.append(offering)
        return outcome
    }
}

private struct FakeIdentity: RevenueCatIdentityProviding {
    let appUserID: String?
}

@MainActor
final class RevenueCatAdapterTests: XCTestCase {
    private func offer(_ offeringId: String) -> FeedDeskOffer {
        FeedDeskOffer(offerId: "o1", offeringId: offeringId, title: "t", message: "m", impressionId: "imp")
    }

    override func tearDown() async throws {
        await MainActor.run {
            FeedDeskRevenueCat.uninstall()
            FeedDesk.profile.withLock { $0 = UserProfile() }
        }
    }

    func testPresentsPaywallForKnownOffering() async {
        let paywall = FakePaywall()
        let flow = PaywallFlow(fetcher: FakeFetcher(available: ["winback"]), presenter: paywall)
        let outcome = await flow.handle(offer("winback"))
        XCTAssertEqual(outcome, .purchased)
        XCTAssertEqual(paywall.presented, ["winback"])

        paywall.outcome = .cancelled
        let cancelled = await flow.handle(offer("winback"))
        XCTAssertEqual(cancelled, .cancelled)
    }

    func testUnknownOrFailingOfferingIsUnavailable() async {
        let paywall = FakePaywall()
        let missing = await PaywallFlow(fetcher: FakeFetcher(available: []), presenter: paywall).handle(offer("winback"))
        let empty = await PaywallFlow(fetcher: FakeFetcher(available: [""]), presenter: paywall).handle(offer(""))
        let failing = await PaywallFlow(fetcher: FailingFetcher(), presenter: paywall).handle(offer("winback"))
        XCTAssertEqual([missing, empty, failing], [.unavailable, .unavailable, .unavailable])
        XCTAssertTrue(paywall.presented.isEmpty)
    }

    func testInstallRegistersHandlerAndRevenueCatUserId() async {
        let paywall = FakePaywall()
        FeedDeskRevenueCat.install(fetcher: FakeFetcher(available: ["winback"]), presenter: paywall, identity: FakeIdentity(appUserID: "$RCAnonymousID:abc"))
        XCTAssertNotNil(FeedDesk.offerHandler)
        XCTAssertEqual(FeedDesk.resolvedProfile().revenueCatAppUserId, "$RCAnonymousID:abc")

        FeedDesk.profile.withLock { $0.revenueCatAppUserId = "explicit" }
        XCTAssertEqual(FeedDesk.resolvedProfile().revenueCatAppUserId, "explicit")

        let outcome = await FeedDesk.offerHandler?.handle(offer("winback"))
        XCTAssertEqual(outcome, .purchased)

        FeedDeskRevenueCat.uninstall()
        FeedDesk.profile.withLock { $0.revenueCatAppUserId = nil }
        XCTAssertNil(FeedDesk.offerHandler)
        XCTAssertNil(FeedDesk.resolvedProfile().revenueCatAppUserId)
    }

    func testPurchasesIdentityIsNilWhenNotConfigured() {
        XCTAssertNil(PurchasesIdentity().appUserID)
    }
}
