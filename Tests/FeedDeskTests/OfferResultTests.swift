import XCTest
@testable import FeedDesk
@testable import FeedDeskCore

@MainActor
private final class StubOfferHandler: FeedDeskOfferHandling {
    let outcome: FeedDeskOfferOutcome

    init(outcome: FeedDeskOfferOutcome) {
        self.outcome = outcome
    }

    func handle(_ offer: FeedDeskOffer) async -> FeedDeskOfferOutcome { outcome }
}

@MainActor
private final class ResultRecorder {
    var results: [(FeedDeskOffer, FeedDeskOfferOutcome)] = []
}

@MainActor
final class OfferResultTests: XCTestCase {
    private let offer = FeedDeskOffer(offerId: "o1", offeringId: "credits", title: "t", message: "m", impressionId: "imp-1", purchaseMode: .direct, packageId: "song_credit")

    override func setUp() async throws {
        MockURLProtocol.reset { request in
            request.path == "/sdk/v1/identify" ? Fixtures.identify(token: "tok") : .json(200, #"{"ok":true}"#)
        }
    }

    private func coordinator(handler: FeedDeskOfferHandling?, recorder: ResultRecorder) -> OfferCoordinator {
        OfferCoordinator(
            tracker: EngineHarness().engine.offers,
            handler: { handler },
            callback: { nil },
            result: { { offer, outcome in recorder.results.append((offer, outcome)) } }
        )
    }

    func testPurchasedOutcomeIsForwardedWithOffer() async {
        let recorder = ResultRecorder()
        let handler = StubOfferHandler(outcome: .purchased)
        let outcome = await coordinator(handler: handler, recorder: recorder).tap(offer)
        XCTAssertEqual(outcome, .purchased)
        XCTAssertEqual(recorder.results.count, 1)
        XCTAssertEqual(recorder.results.first?.0, offer)
        XCTAssertEqual(recorder.results.first?.1, .purchased)
    }

    func testCancelledOutcomeIsForwarded() async {
        let recorder = ResultRecorder()
        let handler = StubOfferHandler(outcome: .cancelled)
        let outcome = await coordinator(handler: handler, recorder: recorder).tap(offer)
        XCTAssertEqual(outcome, .cancelled)
        XCTAssertEqual(recorder.results.map(\.1), [.cancelled])
        XCTAssertEqual(recorder.results.first?.0, offer)
    }

    func testMissingHandlerReportsUnavailable() async {
        let recorder = ResultRecorder()
        let coordinator = coordinator(handler: nil, recorder: recorder)
        let outcome = await coordinator.tap(offer)
        XCTAssertEqual(outcome, .unavailable)
        XCTAssertEqual(recorder.results.map(\.1), [.unavailable])
        XCTAssertEqual(recorder.results.first?.0, offer)
        XCTAssertEqual(coordinator.unavailableOfferId, offer.impressionId)
    }

    func testDefaultResultCallbackIsFeedDeskOnOfferResult() async {
        let recorder = ResultRecorder()
        FeedDesk.onOfferResult = { offer, outcome in recorder.results.append((offer, outcome)) }
        defer { FeedDesk.onOfferResult = nil }
        let coordinator = OfferCoordinator(tracker: EngineHarness().engine.offers, handler: { StubOfferHandler(outcome: .purchased) }, callback: { nil })
        await coordinator.tap(offer)
        XCTAssertEqual(recorder.results.map(\.1), [.purchased])
    }
}
