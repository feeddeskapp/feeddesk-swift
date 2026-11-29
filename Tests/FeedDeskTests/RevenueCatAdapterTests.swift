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

private struct FakePackage: Equatable {
    let id: String
    let price: String
}

private struct PackageFetcher: OfferingFetching {
    let offerings: [String: [FakePackage]]

    func offering(identifier: String) async throws -> [FakePackage]? {
        offerings[identifier]
    }
}

@MainActor
private final class FakeListPaywall: PaywallPresenting {
    var presented = 0

    func presentPaywall(for offering: [FakePackage]) async -> FeedDeskOfferOutcome {
        presented += 1
        return .purchased
    }
}

@MainActor
private final class FakePurchaser: PackagePurchasing {
    var purchased: [String] = []
    var outcome: FeedDeskOfferOutcome = .purchased

    func packages(in offering: [FakePackage]) -> [FakePackage] { offering }
    func identifier(of package: FakePackage) -> String { package.id }
    func localizedPrice(of package: FakePackage) -> String? { package.price }

    func purchase(_ package: FakePackage) async -> FeedDeskOfferOutcome {
        purchased.append(package.id)
        return outcome
    }
}

@MainActor
private final class LegacyHandler: FeedDeskOfferHandling {
    func handle(_ offer: FeedDeskOffer) async -> FeedDeskOfferOutcome { .cancelled }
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

    private func directOffer(_ offeringId: String, packageId: String?) -> FeedDeskOffer {
        FeedDeskOffer(offerId: "o1", offeringId: offeringId, title: "t", message: "m", impressionId: "imp", purchaseMode: .direct, packageId: packageId)
    }

    private let catalog: [String: [FakePackage]] = [
        "credits": [FakePackage(id: "monthly", price: "₺99,99"), FakePackage(id: "song_credit", price: "₺19,99")],
        "empty": []
    ]

    func testDirectPurchaseSelectsPackageById() async {
        let paywall = FakeListPaywall()
        let purchaser = FakePurchaser()
        let flow = PaywallFlow(fetcher: PackageFetcher(offerings: catalog), presenter: paywall, purchaser: purchaser)
        let outcome = await flow.handle(directOffer("credits", packageId: "song_credit"))
        let price = await flow.price(for: directOffer("credits", packageId: "song_credit"))
        XCTAssertEqual(outcome, .purchased)
        XCTAssertEqual(purchaser.purchased, ["song_credit"])
        XCTAssertEqual(price, "₺19,99")
        XCTAssertEqual(paywall.presented, 0)
    }

    func testDirectPurchaseFallsBackToFirstPackage() async {
        let purchaser = FakePurchaser()
        let flow = PaywallFlow(fetcher: PackageFetcher(offerings: catalog), presenter: FakeListPaywall(), purchaser: purchaser)
        let missing = await flow.handle(directOffer("credits", packageId: "gone"))
        let none = await flow.handle(directOffer("credits", packageId: nil))
        let price = await flow.price(for: directOffer("credits", packageId: "gone"))
        XCTAssertEqual([missing, none], [.purchased, .purchased])
        XCTAssertEqual(purchaser.purchased, ["monthly", "monthly"])
        XCTAssertEqual(price, "₺99,99")
    }

    func testDirectPurchaseWithoutPackagesIsUnavailable() async {
        let purchaser = FakePurchaser()
        let flow = PaywallFlow(fetcher: PackageFetcher(offerings: catalog), presenter: FakeListPaywall(), purchaser: purchaser)
        let empty = await flow.handle(directOffer("empty", packageId: "song_credit"))
        let unknown = await flow.handle(directOffer("nope", packageId: nil))
        let price = await flow.price(for: directOffer("empty", packageId: nil))
        XCTAssertEqual([empty, unknown], [.unavailable, .unavailable])
        XCTAssertNil(price)
        XCTAssertTrue(purchaser.purchased.isEmpty)
    }

    func testDirectPurchaseCancelled() async {
        let purchaser = FakePurchaser()
        purchaser.outcome = .cancelled
        let flow = PaywallFlow(fetcher: PackageFetcher(offerings: catalog), presenter: FakeListPaywall(), purchaser: purchaser)
        let outcome = await flow.handle(directOffer("credits", packageId: "song_credit"))
        XCTAssertEqual(outcome, .cancelled)
    }

    func testPaywallOffersIgnorePurchaserAndHaveNoPrice() async {
        let paywall = FakeListPaywall()
        let purchaser = FakePurchaser()
        let flow = PaywallFlow(fetcher: PackageFetcher(offerings: catalog), presenter: paywall, purchaser: purchaser)
        let outcome = await flow.handle(offer("credits"))
        let price = await flow.price(for: offer("credits"))
        XCTAssertEqual(outcome, .purchased)
        XCTAssertEqual(paywall.presented, 1)
        XCTAssertTrue(purchaser.purchased.isEmpty)
        XCTAssertNil(price)
    }

    func testFlowWithoutPurchaserShowsPaywallForDirectOffers() async {
        let paywall = FakeListPaywall()
        let flow = PaywallFlow(fetcher: PackageFetcher(offerings: catalog), presenter: paywall)
        let outcome = await flow.handle(directOffer("credits", packageId: "song_credit"))
        let price = await flow.price(for: directOffer("credits", packageId: "song_credit"))
        XCTAssertEqual(outcome, .purchased)
        XCTAssertEqual(paywall.presented, 1)
        XCTAssertNil(price)
    }

    func testCustomHandlerDefaultsToNoPrice() async {
        let price = await LegacyHandler().price(for: directOffer("credits", packageId: nil))
        XCTAssertNil(price)
    }

    func testPurchasesIdentityIsNilWhenNotConfigured() {
        XCTAssertNil(PurchasesIdentity().appUserID)
    }
}
