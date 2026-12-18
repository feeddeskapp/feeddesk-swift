import XCTest
@testable import FeedDeskCore

final class RetentionTests: XCTestCase {
    private func route(_ handler: @escaping @Sendable (RecordedRequest) -> MockResponse) {
        MockURLProtocol.reset { request in
            request.path == "/sdk/v1/identify" ? Fixtures.identify(token: "tok") : handler(request)
        }
    }

    private func decodeAnswer(_ json: String) throws -> SurveyAnswerResponse {
        try JSONDecoder().decode(SurveyAnswerResponse.self, from: Data(json.utf8))
    }

    func testSurveyBranching() throws {
        XCTAssertEqual(SurveyStep(response: try decodeAnswer(#"{"next":"bug_report","feedbackId":"f1"}"#)), .bugReport)
        XCTAssertEqual(SurveyStep(response: try decodeAnswer(#"{"next":"feature_request","feedbackId":null}"#)), .featureRequest)
        XCTAssertEqual(SurveyStep(response: try decodeAnswer(#"{"next":"thanks"}"#)), .thanks)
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
                return .json(201, #"{"next":"thanks","feedbackId":"f9"}"#)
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
