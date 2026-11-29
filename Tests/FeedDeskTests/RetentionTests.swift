import XCTest
@testable import FeedDeskCore

final class RetentionTests: XCTestCase {
    private let offer = FeedDeskOffer(offerId: "o1", offeringId: "winback", title: "Size özel", message: "%50", impressionId: "imp-1")

    private func route(_ handler: @escaping @Sendable (RecordedRequest) -> MockResponse) {
        MockURLProtocol.reset { request in
            request.path == "/sdk/v1/identify" ? Fixtures.identify(token: "tok") : handler(request)
        }
    }

    private func decodeAnswer(_ json: String) throws -> SurveyAnswerResponse {
        try JSONDecoder().decode(SurveyAnswerResponse.self, from: Data(json.utf8))
    }

    func testSurveyBranching() throws {
        let offerJSON = #"{"next":"offer","offer":{"offerId":"o1","offeringId":"winback","title":"Size özel","message":"%50","impressionId":"imp-1"},"feedbackId":"f1"}"#
        XCTAssertEqual(SurveyStep(response: try decodeAnswer(offerJSON)), .offer(offer))
        XCTAssertEqual(SurveyStep(response: try decodeAnswer(#"{"next":"offer","offer":null,"feedbackId":"f1"}"#)), .thanks)
        XCTAssertEqual(SurveyStep(response: try decodeAnswer(#"{"next":"bug_report","offer":null,"feedbackId":"f1"}"#)), .bugReport)
        XCTAssertEqual(SurveyStep(response: try decodeAnswer(#"{"next":"feature_request","offer":null}"#)), .featureRequest)
        XCTAssertEqual(SurveyStep(response: try decodeAnswer(#"{"next":"thanks","offer":null}"#)), .thanks)
        XCTAssertEqual(SurveyStep(response: try decodeAnswer(#"{"next":"something_new"}"#)), .thanks)
    }

    func testSurveyEndpoints() async throws {
        let requests = Locked<[RecordedRequest]>([])
        route { request in
            requests.withLock { $0.append(request) }
            switch request.path {
            case "/sdk/v1/surveys/pending":
                return .json(200, #"{"survey":{"id":"case-1","reasons":["too_expensive","not_using","missing_feature","technical_issue","other"],"sentAt":"2026-11-25T05:00:00.000Z"}}"#)
            case "/sdk/v1/surveys/case-1/open":
                return .json(200, #"{"id":"case-1","reasons":["too_expensive","other"]}"#)
            case "/sdk/v1/surveys/case-1/answer":
                return .json(201, #"{"next":"thanks","offer":null,"feedbackId":"f9"}"#)
            default:
                return .json(404, "{}")
            }
        }
        let retention = EngineHarness().engine.retention
        let pending = try await retention.pendingSurvey()
        XCTAssertEqual(pending?.id, "case-1")
        XCTAssertEqual(pending?.reasons.count, 5)
        XCTAssertFalse(pending?.reasons.contains("discount") ?? true)
        let opened = try await retention.openSurvey(id: "case-1")
        XCTAssertEqual(opened.reasons, ["too_expensive", "other"])
        let answer = try await retention.answerSurvey(id: "case-1", reason: "other", text: "  ")
        XCTAssertEqual(answer.feedbackId, "f9")
        _ = try await retention.answerSurvey(id: "case-1", reason: "other", text: " Pahalı geldi ")

        let answers = requests.value.filter { $0.path.hasSuffix("/answer") }
        XCTAssertEqual(try JSONDecoder().decode(SurveyAnswerRequest.self, from: answers[0].body), SurveyAnswerRequest(reason: "other", text: nil))
        XCTAssertEqual(try JSONDecoder().decode(SurveyAnswerRequest.self, from: answers[1].body), SurveyAnswerRequest(reason: "other", text: "Pahalı geldi"))
        XCTAssertEqual(requests.value.first(where: { $0.path.hasSuffix("/open") })?.method, "POST")
    }

    func testNoPendingSurvey() async throws {
        route { _ in .json(200, #"{"survey":null}"#) }
        let pending = try await EngineHarness().engine.retention.pendingSurvey()
        XCTAssertNil(pending)
    }

    func testOfferEventsAreDedupedAndDismissalPersists() async throws {
        let events = Locked<[String]>([])
        route { request in
            let type = (try? JSONDecoder().decode(OfferEventRequest.self, from: request.body).type.rawValue) ?? "?"
            events.withLock { $0.append(request.path + " " + type) }
            return .json(200, #"{"ok":true}"#)
        }
        let cache = InMemoryStorage()
        let harness = EngineHarness(secure: InMemoryStorage())
        let tracker = OfferTracker(service: harness.engine.retention, store: IdentityStore(secure: InMemoryStorage(), cache: cache))

        let firstShown = await tracker.record(.shown, for: offer)
        let secondShown = await tracker.record(.shown, for: offer)
        XCTAssertTrue(firstShown)
        XCTAssertFalse(secondShown)
        await tracker.record(.tapped, for: offer)
        await tracker.record(.tapped, for: offer)
        await tracker.record(.purchased, for: offer)
        XCTAssertFalse(tracker.isDismissed(offer))
        await tracker.record(.dismissed, for: offer)
        XCTAssertTrue(tracker.isDismissed(offer))

        let reloaded = OfferTracker(service: harness.engine.retention, store: IdentityStore(secure: InMemoryStorage(), cache: cache))
        XCTAssertTrue(reloaded.isDismissed(offer))
        XCTAssertEqual(events.value, [
            "/sdk/v1/offers/imp-1/event shown",
            "/sdk/v1/offers/imp-1/event tapped",
            "/sdk/v1/offers/imp-1/event tapped",
            "/sdk/v1/offers/imp-1/event purchased",
            "/sdk/v1/offers/imp-1/event dismissed"
        ])
    }

    func testFailedShownEventCanBeRetried() async {
        let calls = Locked(0)
        route { _ in
            let count = calls.withLock { value -> Int in value += 1; return value }
            return count == 1 ? .json(503, "{}") : .json(200, #"{"ok":true}"#)
        }
        let tracker = EngineHarness().engine.offers
        let failed = await tracker.record(.shown, for: offer)
        let retried = await tracker.record(.shown, for: offer)
        XCTAssertFalse(failed)
        XCTAssertTrue(retried)
    }

    func testOfferFromChatPayload() {
        let payload: FeedDeskValue = ["offerId": "o1", "offeringId": "winback", "title": "Size özel", "message": "%50", "impressionId": "imp-1"]
        XCTAssertEqual(FeedDeskOffer(payload: payload), offer)
        XCTAssertNil(FeedDeskOffer(payload: ["offerId": "o1"]))
        XCTAssertNil(FeedDeskOffer(payload: nil))
    }

    func testOfferPurchaseModeParsing() throws {
        XCTAssertEqual(offer.purchaseMode, .paywall)
        XCTAssertNil(offer.packageId)

        let direct: FeedDeskValue = ["offeringId": "credits", "impressionId": "imp-2", "purchaseMode": "direct", "packageId": "song_credit"]
        let parsed = try XCTUnwrap(FeedDeskOffer(payload: direct))
        XCTAssertEqual(parsed.purchaseMode, .direct)
        XCTAssertEqual(parsed.packageId, "song_credit")

        let unknown = try XCTUnwrap(FeedDeskOffer(payload: ["offeringId": "x", "impressionId": "i", "purchaseMode": "magic", "packageId": .null]))
        XCTAssertEqual(unknown.purchaseMode, .paywall)
        XCTAssertNil(unknown.packageId)

        let json = #"{"next":"offer","offer":{"offerId":"o1","offeringId":"credits","title":"t","message":"m","impressionId":"imp-3","purchaseMode":"direct","packageId":null}}"#
        let answer = try decodeAnswer(json)
        XCTAssertEqual(answer.offer?.purchaseMode, .direct)
        XCTAssertNil(answer.offer?.packageId)

        let legacy = try decodeAnswer(#"{"next":"offer","offer":{"offeringId":"winback","impressionId":"imp-4","purchaseMode":"later"}}"#)
        XCTAssertEqual(legacy.offer?.purchaseMode, .paywall)
        XCTAssertEqual(legacy.offer?.offerId, "")
    }

    func testMyFeedbackDecoding() async throws {
        route { request in
            if request.path == "/sdk/v1/feedback" {
                return .json(200, #"{"items":[{"id":"f1","number":3,"type":"bug","status":"in_review","title":"Çöküyor","preview":"Ödeme","createdAt":"2026-11-25T05:00:00.000Z","updatedAt":"2026-11-25T05:00:00.000Z","replyCount":2}]}"#)
            }
            return .json(200, #"{"id":"f1","number":3,"type":"bug","status":"closed","title":"Çöküyor","message":"Ödeme ekranı","createdAt":"2026-11-25T05:00:00.000Z","mergedInto":null,"roadmapItem":{"id":"r1","title":"Ödeme","status":"released"},"comments":[{"id":"c1","body":"Düzelttik","createdAt":"2026-11-25T05:00:00.000Z","fromTeam":true,"authorName":"Demo"}]}"#)
        }
        let service = EngineHarness().engine.myFeedback
        let list = try await service.list()
        XCTAssertEqual(list.first?.replyCount, 2)
        let detail = try await service.detail(id: "f1")
        XCTAssertEqual(detail.roadmapItem?.status, "released")
        XCTAssertEqual(detail.comments.first?.fromTeam, true)
    }

    func testPreferencesRefreshCachesValue() async throws {
        route { request in
            XCTAssertEqual(request.method, "GET")
            return .json(200, #"{"marketingOptIn":true,"marketingOptInAt":null}"#)
        }
        let push = EngineHarness().engine.push
        let value = try await push.refreshMarketingOptIn()
        XCTAssertTrue(value)
        XCTAssertEqual(push.marketingOptIn, true)
    }
}
