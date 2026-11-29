import XCTest
@testable import FeedDeskCore

final class NotificationPayloadTests: XCTestCase {
    func testParsesAPNsDictionaryPayload() throws {
        let userInfo: [AnyHashable: Any] = [
            "aps": ["alert": ["title": "Yanıt", "body": "Merhaba"]],
            "feeddesk": [
                "type": "chat",
                "id": "conv-1",
                "messageId": "inapp-9",
                "deepLink": "feeddesk://chat/conv-1"
            ]
        ]
        let payload = try XCTUnwrap(FeedDeskNotificationPayload(userInfo: userInfo))
        XCTAssertEqual(payload.type, "chat")
        XCTAssertEqual(payload.id, "conv-1")
        XCTAssertEqual(payload.messageId, "inapp-9")
        XCTAssertEqual(payload.deepLink, FeedDeskDeepLink(type: "chat", id: "conv-1"))
        XCTAssertEqual(payload.destination, .chat)
    }

    func testParsesJSONStringPayload() throws {
        let userInfo: [AnyHashable: Any] = [
            "feeddesk": #"{"type":"roadmap","id":"rm-1","messageId":"inapp-2","deepLink":"feeddesk://roadmap/rm-1"}"#
        ]
        let payload = try XCTUnwrap(FeedDeskNotificationPayload(userInfo: userInfo))
        XCTAssertEqual(payload.type, "roadmap")
        XCTAssertEqual(payload.messageId, "inapp-2")
        XCTAssertEqual(payload.destination, .tab(.roadmap))
    }

    func testFallsBackToDeepLinkWhenTypeMissing() throws {
        let payload = try XCTUnwrap(FeedDeskNotificationPayload(userInfo: ["feeddesk": ["deepLink": "feeddesk://feedback/fb-3"]]))
        XCTAssertEqual(payload.type, "feedback")
        XCTAssertEqual(payload.id, "fb-3")
        XCTAssertNil(payload.messageId)
        XCTAssertEqual(payload.destination, .feedbackItem("fb-3"))
    }

    func testIgnoresForeignPayloads() {
        XCTAssertNil(FeedDeskNotificationPayload(userInfo: ["aps": ["alert": "x"]]))
        XCTAssertNil(FeedDeskNotificationPayload(userInfo: ["feeddesk": "not json"]))
        XCTAssertNil(FeedDeskNotificationPayload(userInfo: ["feeddesk": ["id": "x"]]))
    }

    func testDeepLinkParsing() {
        XCTAssertEqual(FeedDeskDeepLink(url: URL(string: "feeddesk://chat/abc")!), FeedDeskDeepLink(type: "chat", id: "abc"))
        XCTAssertEqual(FeedDeskDeepLink(url: URL(string: "FeedDesk://Changelog")!), FeedDeskDeepLink(type: "changelog", id: nil))
        XCTAssertEqual(FeedDeskDeepLink(url: URL(string: "feeddesk:///roadmap/r1")!), FeedDeskDeepLink(type: "roadmap", id: "r1"))
        XCTAssertNil(FeedDeskDeepLink(url: URL(string: "https://example.com/chat/abc")!))
        XCTAssertEqual(FeedDeskDeepLink(type: "chat", id: "abc").url?.absoluteString, "feeddesk://chat/abc")
    }

    func testDestinations() {
        XCTAssertEqual(FeedDeskDeepLink(type: "chat", id: nil).destination, .chat)
        XCTAssertEqual(FeedDeskDeepLink(type: "chat", id: "c1").destination, .chat)
        XCTAssertEqual(FeedDeskDeepLink(type: "changelog", id: "c1").destination, .tab(.changelog))
        XCTAssertEqual(FeedDeskDeepLink(type: "feedback", id: nil).destination, .tab(.feedback))
        XCTAssertEqual(FeedDeskDeepLink(type: "board", id: "b1").destination, .boardItem("b1"))
        XCTAssertEqual(FeedDeskDeepLink(type: "survey", id: "s1").destination, .survey("s1"))
        XCTAssertEqual(FeedDeskDeepLink(type: "offer", id: "o1").destination, .offer("o1"))
    }

    func testInboxItemLink() {
        let item = InboxItem(id: "i1", kind: "chat_reply", title: "t", deepLink: "feeddesk://chat/c-1")
        XCTAssertEqual(item.link, FeedDeskDeepLink(type: "chat", id: "c-1"))
        XCTAssertTrue(item.isChatReply)
    }

    func testPushTokenHexEncoding() {
        XCTAssertEqual(PushTokenFormatter.hex(Data([0x00, 0x0f, 0xab, 0xff])), "000fabff")
    }

    func testSurveyNotificationRoutesToSurvey() throws {
        let payload = try XCTUnwrap(FeedDeskNotificationPayload(userInfo: [
            "feeddesk": ["type": "survey", "id": "case-1", "messageId": "m-1", "deepLink": "feeddesk://survey/case-1"]
        ]))
        XCTAssertEqual(payload.destination, .survey("case-1"))
        XCTAssertEqual(payload.messageId, "m-1")
    }

    func testOfferNotificationCarriesOffer() throws {
        let payload = try XCTUnwrap(FeedDeskNotificationPayload(userInfo: [
            "feeddesk": [
                "type": "offer",
                "id": "o1",
                "offerId": "o1",
                "offeringId": "winback",
                "title": "Size özel",
                "message": "%50 indirim",
                "impressionId": "imp-1",
                "messageId": "m-2",
                "deepLink": "feeddesk://offer/o1"
            ]
        ]))
        XCTAssertEqual(payload.destination, .offer("o1"))
        XCTAssertEqual(payload.messageId, "m-2")
        XCTAssertEqual(payload.offer, FeedDeskOffer(offerId: "o1", offeringId: "winback", title: "Size özel", message: "%50 indirim", impressionId: "imp-1"))
    }

    func testDirectOfferNotificationCarriesPurchaseMode() throws {
        let payload = try XCTUnwrap(FeedDeskNotificationPayload(userInfo: [
            "feeddesk": [
                "type": "offer",
                "id": "o1",
                "offeringId": "credits",
                "impressionId": "imp-1",
                "purchaseMode": "direct",
                "packageId": "song_credit"
            ]
        ]))
        XCTAssertEqual(payload.offer?.purchaseMode, .direct)
        XCTAssertEqual(payload.offer?.packageId, "song_credit")

        let legacy = try XCTUnwrap(FeedDeskNotificationPayload(userInfo: [
            "feeddesk": ["type": "offer", "id": "o1", "offeringId": "winback", "impressionId": "imp-1"]
        ]))
        XCTAssertEqual(legacy.offer?.purchaseMode, .paywall)
        XCTAssertNil(legacy.offer?.packageId)
    }

    func testOfferNotificationWithoutPayloadHasNoOffer() throws {
        let payload = try XCTUnwrap(FeedDeskNotificationPayload(userInfo: [
            "feeddesk": ["type": "offer", "id": "o1", "deepLink": "feeddesk://offer/o1"]
        ]))
        XCTAssertEqual(payload.destination, .offer("o1"))
        XCTAssertNil(payload.offer)
        XCTAssertNil(FeedDeskNotificationPayload(userInfo: ["feeddesk": ["type": "chat", "id": "c1"]])?.offer)
    }

    func testOfferInboxItemParsesPayload() throws {
        let json = #"{"items":[{"id":"n1","kind":"offer","title":"Size özel","body":"%50","deepLink":"feeddesk://offer/o1","payload":{"offerId":"o1","offeringId":"winback","title":"Size özel","message":"%50","impressionId":"imp-1","type":"offer","id":"o1"}},{"id":"n3","kind":"offer","title":"y","deepLink":"feeddesk://offer/o3","payload":{"offeringId":"credits","impressionId":"imp-3","purchaseMode":"direct","packageId":"song_credit"}},{"id":"n2","kind":"offer","title":"x","deepLink":"feeddesk://offer/o2"}]}"#
        let page = try JSONDecoder().decode(InboxPage.self, from: Data(json.utf8))
        XCTAssertEqual(page.items[0].link?.destination, .offer("o1"))
        XCTAssertEqual(page.items[0].offer, FeedDeskOffer(offerId: "o1", offeringId: "winback", title: "Size özel", message: "%50", impressionId: "imp-1"))
        XCTAssertEqual(page.items[1].offer?.purchaseMode, .direct)
        XCTAssertEqual(page.items[1].offer?.packageId, "song_credit")
        XCTAssertNil(page.items[2].offer)
    }
}
