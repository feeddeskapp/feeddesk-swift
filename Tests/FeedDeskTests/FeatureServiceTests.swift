import XCTest
@testable import FeedDeskCore

final class FeatureServiceTests: XCTestCase {
    private func route(_ handler: @escaping @Sendable (RecordedRequest) -> MockResponse) {
        MockURLProtocol.reset { request in
            request.path == "/sdk/v1/identify" ? Fixtures.identify(token: "tok") : handler(request)
        }
    }

    func testBoardListSendsQueryAndVoteMethods() async throws {
        let urls = Locked<[String]>([])
        MockURLProtocol.reset { request in
            if request.path == "/sdk/v1/identify" { return Fixtures.identify(token: "tok") }
            urls.withLock { $0.append(request.method + " " + request.path) }
            switch request.path {
            case "/sdk/v1/board": return .json(200, #"{"items":[],"nextCursor":"n2","total":0}"#)
            default: return .json(201, #"{"id":"x","voteCount":2,"voted":true}"#)
            }
        }
        let engine = EngineHarness().engine
        let page = try await engine.board.list(sort: .newest, query: " koyu ", cursor: "abc")
        XCTAssertEqual(page.nextCursor, "n2")
        let vote = try await engine.board.vote(id: "x")
        XCTAssertEqual(vote, VoteResult(id: "x", voteCount: 2, voted: true))
        _ = try await engine.board.unvote(id: "x")
        XCTAssertEqual(urls.value, ["GET /sdk/v1/board", "POST /sdk/v1/board/x/vote", "DELETE /sdk/v1/board/x/vote"])
    }

    func testAuthorUnvoteMapsToValidationError() async {
        route { _ in .json(400, #"{"message":"Authors cannot remove their own vote","error":"Bad Request","statusCode":400}"#) }
        do {
            _ = try await EngineHarness().engine.board.unvote(id: "x")
            XCTFail("Expected failure")
        } catch {
            XCTAssertEqual(error as? FeedDeskError, .validation("Authors cannot remove their own vote"))
        }
    }

    func testPushTokenRegistrationAndRemoval() async throws {
        let bodies = Locked<[(String, Data)]>([])
        route { request in
            bodies.withLock { $0.append((request.method, request.body)) }
            return .json(201, #"{"id":"d1","provider":"apns","platform":"ios"}"#)
        }
        let harness = EngineHarness()
        try await harness.engine.push.register(deviceToken: Data([0xde, 0xad, 0xbe, 0xef]), sandbox: true)
        let sent = try JSONDecoder().decode(PushTokenRequest.self, from: bodies.value[0].1)
        XCTAssertEqual(sent, PushTokenRequest(token: "deadbeef", platform: "ios", provider: "apns", sandbox: true, locale: "tr-TR", timezone: "Europe/Istanbul"))
        XCTAssertEqual(harness.engine.push.storedToken, StoredPushToken(token: "deadbeef", sandbox: true))

        try await harness.engine.push.removeToken()
        XCTAssertEqual(bodies.value[1].0, "DELETE")
        XCTAssertEqual(try JSONDecoder().decode(PushTokenRemoval.self, from: bodies.value[1].1).token, "deadbeef")
        XCTAssertNil(harness.engine.push.storedToken)
    }

    func testMarketingOptInPatchesPreferences() async throws {
        route { request in
            XCTAssertEqual(request.method, "PATCH")
            XCTAssertEqual(request.path, "/sdk/v1/preferences")
            return .json(200, #"{"marketingOptIn":true,"marketingOptInAt":"2026-11-25T04:43:27.096Z"}"#)
        }
        let engine = EngineHarness().engine
        XCTAssertNil(engine.push.marketingOptIn)
        let response = try await engine.push.setMarketingOptIn(true)
        XCTAssertTrue(response.marketingOptIn)
        XCTAssertEqual(engine.push.marketingOptIn, true)
    }

    func testInboxAndChatEndpoints() async throws {
        let paths = Locked<[String]>([])
        route { request in
            paths.withLock { $0.append(request.method + " " + request.path) }
            switch request.path {
            case "/sdk/v1/inbox":
                return .json(200, #"{"items":[{"id":"i1","kind":"chat_reply","title":"t","body":"b","deepLink":"feeddesk://chat/c1","payload":{"id":"c1"},"createdAt":"2026-11-25T04:43:27.035Z"}]}"#)
            case "/sdk/v1/chat/status":
                return .json(200, #"{"enabled":true,"online":false,"businessHours":null}"#)
            case "/sdk/v1/chat/messages" where request.method == "GET":
                return .json(200, #"{"items":[{"id":"m1","conversationId":"c1","sender":"team","kind":"text","body":"Hi","createdAt":"2026-11-25T04:43:27.035Z","attachments":[]}],"hasMore":true,"nextBefore":"m1","unread":3}"#)
            case "/sdk/v1/chat/messages":
                let body = try? JSONSerialization.jsonObject(with: request.body) as? [String: Any]
                XCTAssertEqual(body?["body"] as? String, "Selam")
                XCTAssertNil(body?["attachmentIds"])
                return .json(201, #"{"id":"m2","conversationId":"c2","sender":"end_user","kind":"text","body":"Selam","createdAt":"2026-11-25T04:44:27.035Z","attachments":[]}"#)
            default:
                return .json(200, #"{"ok":true}"#)
            }
        }
        let engine = EngineHarness().engine
        let items = try await engine.inbox.unseen()
        XCTAssertEqual(items.first?.link, FeedDeskDeepLink(type: "chat", id: "c1"))
        try await engine.inbox.markSeen(ids: ["i1"])
        try await engine.inbox.markSeen(ids: [])
        let status = try await engine.chat.status()
        XCTAssertEqual(status, ChatStatus(enabled: true, online: false))
        let page = try await engine.chat.messages(before: "m9", limit: 30)
        XCTAssertEqual(page.unread, 3)
        XCTAssertEqual(page.items.map(\.conversationId), ["c1"])
        let sent = try await engine.chat.send(body: "Selam", attachmentIds: [], context: nil, logs: nil)
        XCTAssertEqual(sent.conversationId, "c2")
        try await engine.chat.markRead()
        XCTAssertEqual(paths.value, [
            "GET /sdk/v1/inbox",
            "POST /sdk/v1/inbox/seen",
            "GET /sdk/v1/chat/status",
            "GET /sdk/v1/chat/messages",
            "POST /sdk/v1/chat/messages",
            "POST /sdk/v1/chat/read"
        ])
    }

    func testChatStatusParsesAIAndHandoff() async throws {
        let requests = Locked<[RecordedRequest]>([])
        route { request in
            requests.withLock { $0.append(request) }
            switch request.path {
            case "/sdk/v1/chat/status":
                return .json(200, #"{"enabled":true,"online":true,"ai":{"enabled":true,"personaName":"Asistan"}}"#)
            case "/sdk/v1/chat/handoff":
                return .json(200, #"{"ok":true,"handedOff":true}"#)
            default:
                return .json(404, "{}")
            }
        }
        let engine = EngineHarness().engine
        let status = try await engine.chat.status()
        XCTAssertEqual(status.ai, ChatAIStatus(enabled: true, personaName: "Asistan"))
        XCTAssertTrue(status.isAIEnabled)
        let handoff = try await engine.chat.handoff()
        XCTAssertEqual(handoff, ChatHandoffResponse(ok: true, handedOff: true))
        let handoffRequest = try XCTUnwrap(requests.value.first { $0.path == "/sdk/v1/chat/handoff" })
        XCTAssertEqual(handoffRequest.method, "POST")
        XCTAssertNotNil(handoffRequest.headers["Authorization"])
        XCTAssertTrue(requests.value.allSatisfy { $0.headers["X-FeedDesk-Features"] == "ai-sender" })
    }

    func testChatStatusWithoutAIFromOlderServer() throws {
        let status = try JSONDecoder().decode(ChatStatus.self, from: Data(#"{"enabled":true,"online":false}"#.utf8))
        XCTAssertNil(status.ai)
        XCTAssertFalse(status.isAIEnabled)
        let nullAI = try JSONDecoder().decode(ChatStatus.self, from: Data(#"{"enabled":true,"online":false,"ai":null}"#.utf8))
        XCTAssertFalse(nullAI.isAIEnabled)
        let disabled = try JSONDecoder().decode(ChatStatus.self, from: Data(#"{"enabled":true,"online":false,"ai":{"enabled":false,"personaName":null}}"#.utf8))
        XCTAssertEqual(disabled.ai, ChatAIStatus(enabled: false, personaName: nil))
    }
}
