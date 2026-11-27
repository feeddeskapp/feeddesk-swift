import XCTest
@testable import FeedDeskCore

final class PIIMaskerTests: XCTestCase {
    private let masker = PIIMasker()

    func testMasksEmail() {
        XCTAssertEqual(masker.mask("contact ayse.yilmaz+test@example.com.tr now"), "contact [redacted] now")
    }

    func testMasksPhoneNumbers() {
        XCTAssertEqual(masker.mask("ara +90 532 123 45 67 lütfen"), "ara [redacted] lütfen")
        XCTAssertEqual(masker.mask("call (555) 123-4567"), "call [redacted]")
    }

    func testMasksCardNumbers() {
        XCTAssertEqual(masker.mask("card 4111 1111 1111 1111 ok"), "card [redacted] ok")
        XCTAssertEqual(masker.mask("card 5500-0000-0000-0004"), "card [redacted]")
    }

    func testMasksPasswordAssignments() {
        XCTAssertEqual(masker.mask("login password=hunter2&user=x"), "login password=[redacted]&user=x")
        XCTAssertEqual(masker.mask(#"{"password": "s3cret"}"#), #"{"password": "[redacted]"}"#)
    }

    func testKeepsHarmlessText() {
        let text = "2024-01-15 12:30:00 build 2.3.0 loaded 42 items"
        XCTAssertEqual(masker.mask(text), text)
    }

    func testCardsOnlyKeepsEmailAndPhone() {
        let text = "mail me a@b.co or 05321234567, card 4111111111111111"
        XCTAssertEqual(masker.maskCardsOnly(text), "mail me a@b.co or 05321234567, card [redacted]")
    }

    func testMasksSensitiveKeysRecursively() {
        let value: [String: FeedDeskValue] = [
            "userPassword": "abc",
            "profile": ["email": "x@y.com", "age": 30],
            "items": ["call 0532 123 45 67"]
        ]
        let masked = masker.mask(value)
        XCTAssertEqual(masked["userPassword"], .string("[redacted]"))
        XCTAssertEqual(masked["profile"], ["email": "[redacted]", "age": 30])
        XCTAssertEqual(masked["items"], ["call [redacted]"])
    }

    func testMaskQueryStripsCredentialsAndFragment() {
        XCTAssertEqual(
            masker.maskQuery(in: "https://user:pass@host.com/path?q=search&flag#top"),
            "https://host.com/path?q=[redacted]&flag"
        )
        XCTAssertEqual(masker.maskQuery(in: "https://host.com/path"), "https://host.com/path")
    }

    func testPayloadBuilderMasksLogsButOnlyCardsInMessage() {
        let logs = FeedbackLogs(
            console: [ConsoleEntry(level: .info, message: "user a@b.com", timestamp: "t")],
            network: [NetworkEntry(method: "GET", url: "https://h.com/u?id=1", status: 200, durationMs: 1, timestamp: "t", error: nil)],
            breadcrumbs: [Breadcrumb(type: .event, message: "login", timestamp: "t", data: ["password": "x", "phone": "+90 532 123 45 67"])]
        )
        let draft = FeedbackDraft(
            type: .bug,
            message: "  my mail a@b.com card 4111 1111 1111 1111  ",
            title: "Crash",
            rating: 4,
            device: DeviceSnapshot(device: "iPhone15,2", deviceModel: "iPhone", os: "iOS", osVersion: "18.1", viewport: nil),
            screen: "Pay a@b.com"
        )
        let request = FeedbackPayloadBuilder().build(
            draft: draft,
            attachmentIds: ["att"],
            environment: TestEnvironment.value,
            logs: logs,
            maskingEnabled: true
        )
        XCTAssertEqual(request.message, "my mail a@b.com card [redacted]")
        XCTAssertEqual(request.title, "Crash")
        XCTAssertNil(request.rating)
        XCTAssertEqual(request.context.screen, "Pay [redacted]")
        XCTAssertEqual(request.logs.console.first?.message, "user [redacted]")
        XCTAssertEqual(request.logs.network.first?.url, "https://h.com/u?id=[redacted]")
        XCTAssertEqual(request.logs.breadcrumbs.first?.data, ["password": "[redacted]", "phone": "[redacted]"])
    }

    func testPayloadBuilderKeepsRatingOnlyForGeneral() {
        let draft = FeedbackDraft(type: .general, message: "Nice", title: "ignored", rating: 5)
        let request = FeedbackPayloadBuilder().build(
            draft: draft,
            attachmentIds: [],
            environment: TestEnvironment.value,
            logs: FeedbackLogs(),
            maskingEnabled: true
        )
        XCTAssertEqual(request.rating, 5)
        XCTAssertNil(request.title)
        XCTAssertEqual(request.context.sdk.name, "feeddesk-swift")
    }
}
