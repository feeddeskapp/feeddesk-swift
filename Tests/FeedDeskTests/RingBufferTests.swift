import XCTest
@testable import FeedDeskCore

final class RingBufferTests: XCTestCase {
    func testKeepsInsertionOrderBelowCapacity() {
        var buffer = RingBuffer<Int>(capacity: 3)
        buffer.append(1)
        buffer.append(2)
        XCTAssertEqual(buffer.elements, [1, 2])
    }

    func testDropsOldestWhenFull() {
        var buffer = RingBuffer<Int>(capacity: 3)
        (1...5).forEach { buffer.append($0) }
        XCTAssertEqual(buffer.elements, [3, 4, 5])
        XCTAssertEqual(buffer.count, 3)
    }

    func testRecorderKeepsLastFiftyEntries() {
        let recorder = ContextRecorder()
        (0..<80).forEach { recorder.log("log \($0)", level: .info) }
        (0..<70).forEach { recorder.track("event \($0)", data: [:]) }
        let logs = recorder.snapshot()
        XCTAssertEqual(logs.console.count, 50)
        XCTAssertEqual(logs.console.first?.message, "log 30")
        XCTAssertEqual(logs.console.last?.message, "log 79")
        XCTAssertEqual(logs.breadcrumbs.count, 50)
        XCTAssertEqual(logs.breadcrumbs.last?.message, "event 69")
    }

    func testRecorderTruncatesLongMessagesAndTracksScreens() {
        let recorder = ContextRecorder()
        recorder.log(String(repeating: "a", count: 3000), level: .warn)
        recorder.setScreen("Home")
        recorder.setScreen("Home")
        recorder.setScreen("Payment")
        let logs = recorder.snapshot()
        XCTAssertEqual(logs.console.first?.message.count, 2000)
        XCTAssertEqual(logs.breadcrumbs.map(\.message), ["Home", "Payment"])
        XCTAssertEqual(logs.breadcrumbs.first?.type, .navigation)
        XCTAssertEqual(recorder.currentScreen, "Payment")
    }

    func testNetworkEntriesHaveMaskedQuery() {
        let recorder = ContextRecorder()
        recorder.recordNetwork(
            method: "get",
            url: URL(string: "https://api.example.com/v1/items?token=abc&page=2#frag"),
            status: 200,
            duration: 0.1234,
            error: nil
        )
        let entry = recorder.snapshot().network.first
        XCTAssertEqual(entry?.method, "GET")
        XCTAssertEqual(entry?.url, "https://api.example.com/v1/items?token=[redacted]&page=[redacted]")
        XCTAssertEqual(entry?.durationMs, 123)
    }
}
