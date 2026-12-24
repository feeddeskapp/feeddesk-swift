import XCTest
@testable import FeedDeskCore

final class APIClientTests: XCTestCase {
    func testIdentifyThenFeedbackWithScreenshot() async throws {
        MockURLProtocol.reset { request in
            switch request.path {
            case "/sdk/v1/identify": return Fixtures.identify(token: "tok-1")
            case "/sdk/v1/attachments": return Fixtures.attachmentCreated
            case "/sdk/v1/feedback": return Fixtures.feedbackCreated
            default: return .json(404, "{}")
            }
        }
        let harness = EngineHarness()
        harness.profile.withLock { $0.userId = "user-7"; $0.setTraits(["plan": "pro"]) }
        harness.engine.recorder.log("opened with a@b.com", level: .info)

        let upload = AttachmentUpload(data: Data([0xFF, 0xD8]), mimeType: "image/jpeg", fileName: "screenshot.jpg", kind: "screenshot")
        let response = try await harness.engine.submit(FeedbackDraft(type: .bug, message: "Crash", title: "Pay", attachment: upload))

        XCTAssertEqual(response.number, 42)
        let requests = MockURLProtocol.requests.value
        XCTAssertEqual(requests.map(\.path), ["/sdk/v1/identify", "/sdk/v1/attachments", "/sdk/v1/feedback"])
        XCTAssertTrue(requests.allSatisfy { $0.headers["X-FeedDesk-Key"] == "pk_test_123" })
        XCTAssertTrue(requests.allSatisfy { $0.headers["Accept-Language"] == "tr-TR" })
        XCTAssertTrue(requests.allSatisfy { $0.headers["X-FeedDesk-Features"] == "ai-sender" })
        XCTAssertNil(requests[0].headers["Authorization"])
        XCTAssertEqual(requests[1].headers["Authorization"], "Bearer tok-1")
        XCTAssertEqual(requests[2].headers["Authorization"], "Bearer tok-1")
        XCTAssertTrue(requests[1].headers["Content-Type"]?.hasPrefix("multipart/form-data; boundary=") == true)

        let identify = try JSONDecoder().decode(IdentifyRequest.self, from: requests[0].body)
        XCTAssertEqual(identify.userId, "user-7")
        XCTAssertEqual(identify.platform, "ios")
        XCTAssertEqual(identify.traits, ["plan": "pro"])
        XCTAssertFalse(identify.anonymousId.isEmpty)

        let feedback = try JSONDecoder().decode(FeedbackRequest.self, from: requests[2].body)
        XCTAssertEqual(feedback.type, .bug)
        XCTAssertEqual(feedback.attachmentIds, ["att-1"])
        XCTAssertEqual(feedback.context.appVersion, "2.3.0")
        XCTAssertEqual(feedback.context.sdk.version, "0.1.0")
        XCTAssertEqual(feedback.logs.console.first?.message, "opened with [redacted]")
        XCTAssertEqual(harness.engine.remoteConfig?.shakeToOpen, false)
    }

    func testCachedSessionSkipsIdentify() async throws {
        MockURLProtocol.reset { request in
            request.path == "/sdk/v1/identify" ? Fixtures.identify(token: "tok-1") : Fixtures.feedbackCreated
        }
        let secure = InMemoryStorage()
        _ = try await EngineHarness(secure: secure).engine.submit(FeedbackDraft(type: .feature, message: "Dark mode"))
        MockURLProtocol.requests.withLock { $0 = [] }

        _ = try await EngineHarness(secure: secure).engine.submit(FeedbackDraft(type: .feature, message: "Again"))
        XCTAssertEqual(MockURLProtocol.requests.value.map(\.path), ["/sdk/v1/feedback"])
    }

    func testProfileChangeTriggersReidentify() async throws {
        MockURLProtocol.reset { request in
            request.path == "/sdk/v1/identify" ? Fixtures.identify(token: "tok") : Fixtures.feedbackCreated
        }
        let harness = EngineHarness()
        _ = try await harness.engine.submit(FeedbackDraft(type: .general, message: "a"))
        harness.profile.withLock { $0.userId = "new-user" }
        _ = try await harness.engine.submit(FeedbackDraft(type: .general, message: "b"))
        let identifyCount = MockURLProtocol.requests.value.filter { $0.path == "/sdk/v1/identify" }.count
        XCTAssertEqual(identifyCount, 2)
    }

    func testSessionExpiredReidentifiesAndRetries() async throws {
        let feedbackCalls = Locked(0)
        let identifyCalls = Locked(0)
        MockURLProtocol.reset { request in
            if request.path == "/sdk/v1/identify" {
                let count = identifyCalls.withLock { value -> Int in value += 1; return value }
                return Fixtures.identify(token: "tok-\(count)")
            }
            let count = feedbackCalls.withLock { value -> Int in value += 1; return value }
            return count == 1 ? Fixtures.sessionExpired : Fixtures.feedbackCreated
        }
        let harness = EngineHarness()
        let response = try await harness.engine.submit(FeedbackDraft(type: .bug, message: "Crash"))

        XCTAssertEqual(response.id, "fb-1")
        let requests = MockURLProtocol.requests.value
        XCTAssertEqual(requests.map(\.path), ["/sdk/v1/identify", "/sdk/v1/feedback", "/sdk/v1/identify", "/sdk/v1/feedback"])
        XCTAssertEqual(requests[1].headers["Authorization"], "Bearer tok-1")
        XCTAssertEqual(requests[3].headers["Authorization"], "Bearer tok-2")
    }

    func testPlanLimitMapsToPlanLimitReached() async {
        MockURLProtocol.reset { request in
            request.path == "/sdk/v1/identify" ? Fixtures.identify(token: "tok") : Fixtures.planLimit
        }
        do {
            _ = try await EngineHarness().engine.submit(FeedbackDraft(type: .bug, message: "Crash"))
            XCTFail("Expected planLimitReached")
        } catch {
            XCTAssertEqual(error as? FeedDeskError, .planLimitReached)
        }
    }

    func testErrorMapping() {
        XCTAssertEqual(FeedDeskError.from(status: 401, body: Data(#"{"code":"INVALID_KEY"}"#.utf8)), .invalidKey)
        XCTAssertEqual(FeedDeskError.from(status: 429, body: Data()), .rateLimited)
        XCTAssertEqual(
            FeedDeskError.from(status: 400, body: Data(#"{"code":"VALIDATION_ERROR","message":["a","b"]}"#.utf8)),
            .validation("a\nb")
        )
        XCTAssertEqual(FeedDeskError.from(status: 503, body: Data()), .server(status: 503, code: nil))
        XCTAssertEqual(FeedDeskError.from(URLError(.notConnectedToInternet)), .offline)
    }

    func testConcurrentRequestsShareOneIdentify() async throws {
        MockURLProtocol.reset { request in
            request.path == "/sdk/v1/identify" ? Fixtures.identify(token: "tok") : Fixtures.feedbackCreated
        }
        let engine = EngineHarness().engine
        async let first = engine.submit(FeedbackDraft(type: .bug, message: "1"))
        async let second = engine.submit(FeedbackDraft(type: .bug, message: "2"))
        _ = try await (first, second)
        let identifyCount = MockURLProtocol.requests.value.filter { $0.path == "/sdk/v1/identify" }.count
        XCTAssertEqual(identifyCount, 1)
    }

    func testAnonymousIdPersistsAndRotates() {
        let storage = InMemoryStorage()
        let store = IdentityStore(secure: storage, cache: InMemoryStorage())
        let first = store.anonymousId()
        XCTAssertEqual(IdentityStore(secure: storage, cache: InMemoryStorage()).anonymousId(), first)
        store.rotateAnonymousId()
        XCTAssertNotEqual(store.anonymousId(), first)
        XCTAssertNotNil(UUID(uuidString: store.anonymousId()))
    }

    func testIdentifySendsEffectiveLanguage() async throws {
        MockURLProtocol.reset { request in
            request.path == "/sdk/v1/identify" ? Fixtures.identify(token: "tok") : Fixtures.feedbackCreated
        }
        let environment = ClientEnvironment(locale: "pt-BR", language: "pt", timezone: "UTC", platform: "ios", appVersion: nil, buildNumber: nil, sdk: SDKInfo(name: "feeddesk-swift", version: "0"))
        let engine = FeedDeskEngine(
            key: "pk_test_123",
            apiURL: URL(string: "https://api.feeddesk.test")!,
            recorder: ContextRecorder(),
            profile: { UserProfile() },
            environment: { environment },
            session: MockURLProtocol.session(),
            secureStorage: InMemoryStorage(),
            cacheStorage: InMemoryStorage()
        )
        _ = try await engine.submit(FeedbackDraft(type: .general, message: "a"))
        let requests = MockURLProtocol.requests.value
        let identify = try JSONDecoder().decode(IdentifyRequest.self, from: requests[0].body)
        XCTAssertEqual(identify.locale, "pt")
        XCTAssertEqual(requests[0].headers["Accept-Language"], "pt")
        let feedback = try JSONDecoder().decode(FeedbackRequest.self, from: requests[1].body)
        XCTAssertEqual(feedback.context.locale, "pt-BR")
    }
}
