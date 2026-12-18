import XCTest
@testable import FeedDeskCore

final class ChatActionTests: XCTestCase {
    private func decode(_ json: String) throws -> ChatMessage {
        try JSONDecoder().decode(ChatMessage.self, from: Data(json.utf8))
    }

    func testParsesOpenActionsInOrderAndSkipsUnknownOrDuplicate() throws {
        let message = try decode("""
        {"id":"m1","conversationId":"c1","sender":"team","kind":"text","body":null,"payload":{"actions":[
          {"type":"open","target":"roadmap"},
          {"type":"open","target":"bug"},
          {"type":"open","target":"chat"},
          {"type":"open","target":"later"},
          {"type":"close","target":"board"},
          {"type":"open","target":"roadmap"},
          {"type":"open","target":42},
          "board",
          {"type":"open","target":"feature"},
          {"type":"open","target":"changelog"}
        ]},"createdAt":"2026-11-29T10:00:00.000Z","attachments":[]}
        """)
        XCTAssertNil(message.body)
        XCTAssertEqual(message.actions, [.tab(.roadmap), .feedbackForm(.bug), .feedbackForm(.feature), .tab(.changelog)])
    }

    func testIgnoresActionsOutsideTeamTextMessages() throws {
        let payload = #"{"actions":[{"type":"open","target":"board"}]}"#
        let fromUser = try decode(#"{"id":"m1","sender":"end_user","kind":"text","payload":\#(payload)}"#)
        let nonText = try decode(#"{"id":"m2","sender":"team","kind":"image","payload":\#(payload)}"#)
        let malformed = try decode(#"{"id":"m3","sender":"team","kind":"text","payload":{"actions":"board"}}"#)
        let none = try decode(#"{"id":"m4","sender":"team","kind":"text","body":"Hi"}"#)
        XCTAssertEqual(fromUser.actions, [])
        XCTAssertEqual(nonText.actions, [])
        XCTAssertEqual(malformed.actions, [])
        XCTAssertEqual(none.actions, [])
    }

    func testTargetsMapToTabsAndFeedbackTypes() {
        XCTAssertEqual(ChatAction(target: "feedback")?.tab, .feedback)
        XCTAssertNil(ChatAction(target: "feedback")?.feedbackType)
        XCTAssertEqual(ChatAction(target: "bug")?.tab, .feedback)
        XCTAssertEqual(ChatAction(target: "bug")?.feedbackType, .bug)
        XCTAssertEqual(ChatAction(target: "feature")?.feedbackType, .feature)
        XCTAssertEqual(ChatAction(target: "board")?.tab, .board)
        XCTAssertNil(ChatAction(target: "chat"))
        XCTAssertNil(ChatAction(target: "general"))
    }

    func testAvailabilityFollowsVisibleTabs() {
        let visible: [FeedDeskTab] = [.feedback, .chat]
        XCTAssertTrue(ChatAction.feedbackForm(.bug).isAvailable(in: visible))
        XCTAssertTrue(ChatAction.tab(.feedback).isAvailable(in: visible))
        XCTAssertFalse(ChatAction.tab(.roadmap).isAvailable(in: visible))
    }
}
