import Foundation
@testable import FeedDeskCore

enum TestEnvironment {
    static let value = ClientEnvironment(
        locale: "tr-TR",
        timezone: "Europe/Istanbul",
        platform: "ios",
        appVersion: "2.3.0",
        buildNumber: "230",
        sdk: SDKInfo(name: "feeddesk-swift", version: "0.1.0")
    )
}

struct EngineHarness {
    let engine: FeedDeskEngine
    let profile: Locked<UserProfile>
    let secure: InMemoryStorage

    init(secure: InMemoryStorage = InMemoryStorage()) {
        let profile = Locked(UserProfile())
        self.profile = profile
        self.secure = secure
        engine = FeedDeskEngine(
            key: "pk_test_123",
            apiURL: URL(string: "https://api.feeddesk.test")!,
            recorder: ContextRecorder(),
            profile: { profile.value },
            environment: { TestEnvironment.value },
            session: MockURLProtocol.session(),
            secureStorage: secure,
            cacheStorage: InMemoryStorage()
        )
    }
}

enum Fixtures {
    static func identify(token: String) -> MockResponse {
        .json(200, """
        {"endUserId":"eu-1","token":"\(token)","expiresAt":"2099-01-01T00:00:00.000Z",
         "config":{"project":{"id":"p1","name":"Demo","brandColor":"#14213D","defaultLanguage":"tr"},
         "features":{"feedback":true,"chat":false,"board":false,"changelog":false},
         "privacy":{"piiMasking":true},
         "widget":{"position":"bottom-right","theme":"auto","showLauncher":true,"shakeToOpen":false}}}
        """)
    }

    static let feedbackCreated = MockResponse.json(201, #"{"id":"fb-1","number":42}"#)
    static let attachmentCreated = MockResponse.json(201, #"{"id":"att-1","url":"https://cdn/x","width":10,"height":20}"#)
    static let chatMessage = MockResponse.json(201, #"{"id":"m2","conversationId":"c1","sender":"end_user","kind":"text","body":"2","createdAt":"2026-12-24T10:00:00.000Z","attachments":[]}"#)
    static let sessionExpired = MockResponse.json(401, #"{"statusCode":401,"code":"SDK_SESSION_EXPIRED","message":"expired"}"#)
    static let planLimit = MockResponse.json(402, #"{"statusCode":402,"code":"PLAN_LIMIT_REACHED","message":"limit"}"#)
}
