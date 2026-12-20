import XCTest
@testable import FeedDeskCore

final class PurchaseLinkTests: XCTestCase {
    private func route(endUserId: String = "eu-1", links: MockResponse = .json(200, #"{"ok":true}"#)) {
        MockURLProtocol.reset { request in
            switch request.path {
            case "/sdk/v1/identify":
                let base = String(decoding: Fixtures.identify(token: "tok").body, as: UTF8.self)
                return .json(200, base.replacingOccurrences(of: "\"eu-1\"", with: "\"\(endUserId)\""))
            case "/sdk/v1/subscriber-links":
                return links
            default:
                return .json(404, "{}")
            }
        }
    }

    private func linkRequests() throws -> [SubscriberLinkRequest] {
        try MockURLProtocol.requests.value
            .filter { $0.path == "/sdk/v1/subscriber-links" }
            .map { try JSONDecoder().decode(SubscriberLinkRequest.self, from: $0.body) }
    }

    func testStoreMapping() {
        XCTAssertEqual(FeedDeskPurchaseStore.appStore.rawValue, "app_store")
        XCTAssertEqual(FeedDeskPurchaseStore.playStore.rawValue, "play_store")
        XCTAssertEqual(FeedDeskPurchaseStore.adapty.rawValue, "adapty")
    }

    func testIdentifySendsAdaptyProfileId() async throws {
        route()
        let harness = EngineHarness()
        harness.profile.withLock {
            $0.userId = "user-1"
            $0.revenueCatAppUserId = "rc-1"
            $0.adaptyProfileId = "adapty-1"
        }
        _ = try await harness.engine.sessions.token()
        let request = try XCTUnwrap(MockURLProtocol.requests.value.first { $0.path == "/sdk/v1/identify" })
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: request.body) as? [String: Any])
        XCTAssertEqual(json["adaptyProfileId"] as? String, "adapty-1")
        XCTAssertEqual(json["revenueCatAppUserId"] as? String, "rc-1")
    }

    func testLinkPurchaseSendsBodyWithSession() async throws {
        route()
        let harness = EngineHarness()
        let sent = await harness.engine.purchases.link(store: .appStore, id: " 2000000123456789 ")
        XCTAssertTrue(sent)
        let requests = MockURLProtocol.requests.value
        XCTAssertEqual(requests.map(\.path), ["/sdk/v1/identify", "/sdk/v1/subscriber-links"])
        XCTAssertEqual(requests[1].method, "POST")
        XCTAssertEqual(requests[1].headers["Authorization"], "Bearer tok")
        XCTAssertEqual(requests[1].headers["X-FeedDesk-Key"], "pk_test_123")
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: requests[1].body) as? [String: String])
        XCTAssertEqual(json, ["provider": "app_store", "subscriberKey": "2000000123456789"])
    }

    func testLinkPurchaseDeduplicatesPerEndUser() async throws {
        route()
        let harness = EngineHarness()
        let purchases = harness.engine.purchases
        let first = await purchases.link(store: .appStore, id: "100")
        let second = await purchases.link(store: .appStore, id: "100")
        let otherStore = await purchases.link(store: .adapty, id: "100")
        XCTAssertTrue(first)
        XCTAssertFalse(second)
        XCTAssertTrue(otherStore)
        XCTAssertEqual(try linkRequests().map(\.provider), ["app_store", "adapty"])
    }

    func testLedgerPersistsAcrossInstances() async throws {
        route()
        let secure = InMemoryStorage()
        let cache = InMemoryStorage()
        let store = IdentityStore(secure: secure, cache: cache)
        PurchaseLinkLedger(store: store).insert("app_store:100", endUserId: "eu-1")
        let reloaded = PurchaseLinkLedger(store: IdentityStore(secure: secure, cache: cache))
        XCTAssertTrue(reloaded.contains("app_store:100", endUserId: "eu-1"))
        XCTAssertFalse(reloaded.contains("app_store:100", endUserId: "eu-2"))
        XCTAssertFalse(reloaded.contains("adapty:100", endUserId: "eu-1"))
    }

    func testNewEndUserLinksAgain() async throws {
        route(endUserId: "eu-1")
        let harness = EngineHarness()
        await harness.engine.purchases.link(store: .appStore, id: "100")
        route(endUserId: "eu-2")
        harness.profile.withLock { $0.userId = "someone-else" }
        let sent = await harness.engine.purchases.link(store: .appStore, id: "100")
        XCTAssertTrue(sent)
        XCTAssertEqual(try linkRequests().count, 1)
    }

    func testFailedLinkIsNotRecordedAndDoesNotThrow() async throws {
        route(links: .json(500, "{}"))
        let harness = EngineHarness()
        let failed = await harness.engine.purchases.link(store: .appStore, id: "100")
        XCTAssertFalse(failed)
        route()
        let retried = await harness.engine.purchases.link(store: .appStore, id: "100")
        XCTAssertTrue(retried)
    }

    func testInvalidIdsAreIgnored() async throws {
        route()
        let harness = EngineHarness()
        let empty = await harness.engine.purchases.link(store: .adapty, id: "   ")
        let tooLong = await harness.engine.purchases.link(store: .adapty, id: String(repeating: "a", count: 513))
        XCTAssertFalse(empty)
        XCTAssertFalse(tooLong)
        XCTAssertTrue(MockURLProtocol.requests.value.isEmpty)
    }

    func testSessionObserverAndAccountToken() async throws {
        let uuid = "0F8C2C8E-5D1B-4C35-9F6A-1B2C3D4E5F60"
        route(endUserId: uuid)
        let harness = EngineHarness()
        XCTAssertNil(harness.engine.purchaseAccountToken)
        let observed = Locked<[String]>([])
        harness.engine.observeSession { id in observed.withLock { $0.append(id) } }
        _ = try await harness.engine.sessions.token()
        XCTAssertEqual(observed.value, [uuid])
        XCTAssertEqual(harness.engine.purchaseAccountToken, UUID(uuidString: uuid))
    }
}
