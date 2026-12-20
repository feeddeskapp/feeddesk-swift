import XCTest
@testable import FeedDeskCore

final class ChatTimelineTests: XCTestCase {
    private func message(_ id: String, _ sender: ChatSender, _ second: Int, body: String? = nil, readAt: String? = nil, conversationId: String = "c1") -> ChatMessage {
        ChatMessage(
            id: id,
            conversationId: conversationId,
            sender: sender,
            body: body ?? id,
            createdAt: String(format: "2026-11-25T10:00:%02d.000Z", second),
            readAt: readAt
        )
    }

    func testMergeSortsAndDeduplicates() {
        var timeline = ChatTimeline()
        timeline.replace(with: MessagePage(items: [message("b", .team, 2), message("a", .endUser, 1)], hasMore: true, nextBefore: "a"))
        timeline.merge([message("c", .team, 3), message("b", .team, 2, readAt: "2026-11-25T10:01:00.000Z")])
        XCTAssertEqual(timeline.messages.map(\.id), ["a", "b", "c"])
        XCTAssertEqual(timeline.messages[1].readAt, "2026-11-25T10:01:00.000Z")
        XCTAssertTrue(timeline.hasMoreBefore)
        XCTAssertEqual(timeline.nextBefore, "a")
    }

    func testPrependOlderPage() {
        var timeline = ChatTimeline()
        timeline.replace(with: MessagePage(items: [message("c", .team, 3), message("d", .endUser, 4)], hasMore: true, nextBefore: "c"))
        timeline.prepend(MessagePage(items: [message("a", .endUser, 1), message("b", .team, 2), message("c", .team, 3)], hasMore: false, nextBefore: nil))
        XCTAssertEqual(timeline.messages.map(\.id), ["a", "b", "c", "d"])
        XCTAssertFalse(timeline.hasMoreBefore)
        XCTAssertNil(timeline.nextBefore)
    }

    func testSocketEchoResolvesPendingAndConfirmDoesNotDuplicate() {
        var timeline = ChatTimeline()
        let pending = PendingChatMessage(id: "local-1", body: "Merhaba ")
        timeline.addPending(pending)
        XCTAssertEqual(timeline.pending.count, 1)

        let server = message("m1", .endUser, 5, body: "Merhaba")
        XCTAssertTrue(timeline.insert(server))
        XCTAssertTrue(timeline.pending.isEmpty)

        timeline.confirmPending(id: "local-1", with: server)
        XCTAssertFalse(timeline.insert(server))
        XCTAssertEqual(timeline.messages.map(\.id), ["m1"])
    }

    func testConfirmBeforeEcho() {
        var timeline = ChatTimeline()
        timeline.addPending(PendingChatMessage(id: "local-1", body: "Selam"))
        let server = message("m1", .endUser, 5, body: "Selam")
        timeline.confirmPending(id: "local-1", with: server)
        XCTAssertTrue(timeline.pending.isEmpty)
        XCTAssertFalse(timeline.insert(server))
        XCTAssertEqual(timeline.messages.count, 1)
    }

    func testTeamMessageDoesNotResolvePending() {
        var timeline = ChatTimeline()
        timeline.addPending(PendingChatMessage(id: "local-1", body: "Selam"))
        timeline.insert(message("t1", .team, 5, body: "Selam"))
        XCTAssertEqual(timeline.pending.count, 1)
    }

    func testFailedPendingStays() {
        var timeline = ChatTimeline()
        timeline.addPending(PendingChatMessage(id: "local-1", body: "x"))
        timeline.failPending(id: "local-1")
        XCTAssertTrue(timeline.pending[0].failed)
        timeline.removePending(id: "local-1")
        XCTAssertTrue(timeline.isEmpty)
    }

    func testReadReceiptsMarkOwnMessagesUpToTimestamp() {
        var timeline = ChatTimeline()
        timeline.merge([message("a", .endUser, 1), message("b", .team, 2), message("c", .endUser, 3), message("d", .endUser, 9)])
        timeline.markRead(upTo: "2026-11-25T10:00:05.000Z")
        XCTAssertNotNil(timeline.messages.first(where: { $0.id == "a" })?.readAt)
        XCTAssertNil(timeline.messages.first(where: { $0.id == "b" })?.readAt)
        XCTAssertNil(timeline.messages.first(where: { $0.id == "d" })?.readAt)
        XCTAssertEqual(timeline.lastReadOwnMessageId, "c")
    }

    func testConversationStartsMarkMessagesWhereConversationChanges() {
        var timeline = ChatTimeline()
        timeline.merge([
            message("a", .endUser, 1),
            message("b", .team, 2),
            message("c", .endUser, 3, conversationId: "c2"),
            message("d", .team, 4, conversationId: "c2"),
            message("e", .endUser, 5, conversationId: "c3")
        ])
        XCTAssertEqual(timeline.conversationStartIds, ["c", "e"])
    }

    func testMessagePageDecodesUnreadAndDefaults() throws {
        let page = try JSONDecoder().decode(MessagePage.self, from: Data(#"{"items":[],"hasMore":false,"nextBefore":null,"unread":4}"#.utf8))
        XCTAssertEqual(page.unread, 4)
        let legacy = try JSONDecoder().decode(MessagePage.self, from: Data(#"{"items":[],"hasMore":false}"#.utf8))
        XCTAssertEqual(legacy.unread, 0)
    }

    func testSystemConvertedEvent() {
        var system = message("s", .system, 1)
        system.kind = "system"
        system.payload = ["event": "converted", "type": "feature", "number": 4]
        XCTAssertEqual(system.systemEvent, ChatMessage.SystemEvent(event: "converted", type: "feature"))
        XCTAssertTrue(system.isSystem)
        XCTAssertNil(message("t", .team, 1).systemEvent)
    }

    func testAISenderDecodingAndClassification() throws {
        let json = #"{"id":"m1","conversationId":"c1","sender":"ai","kind":"text","body":"Selam","payload":{"persona":"  "},"senderName":"Asistan","createdAt":"2026-11-25T10:00:00.000Z"}"#
        let decoded = try JSONDecoder().decode(ChatMessage.self, from: Data(json.utf8))
        XCTAssertEqual(decoded.sender, .ai)
        XCTAssertTrue(decoded.isAI)
        XCTAssertTrue(decoded.isIncoming)
        XCTAssertNil(decoded.aiPersona)
        XCTAssertTrue(message("t", .team, 1).isIncoming)
        XCTAssertFalse(message("t", .team, 1).isAI)
        XCTAssertFalse(message("u", .endUser, 1).isIncoming)
        let unknown = try JSONDecoder().decode(ChatMessage.self, from: Data(#"{"id":"m2","sender":"robot"}"#.utf8))
        XCTAssertEqual(unknown.sender, .system)
    }

    func testAIMessagesCarryActions() {
        var ai = message("a", .ai, 1)
        ai.payload = ["persona": "Asistan", "actions": [["type": "open", "target": "bug"]]]
        XCTAssertEqual(ai.actions, [.feedbackForm(.bug)])
    }

    func testHandoffNeededOnlyForCurrentConversationWithAIAndNoHandoff() {
        var timeline = ChatTimeline()
        timeline.merge([message("a", .endUser, 1), message("b", .team, 2)])
        XCTAssertFalse(timeline.currentConversationNeedsHandoff)

        timeline.merge([message("c", .ai, 3)])
        XCTAssertTrue(timeline.currentConversationNeedsHandoff)
        XCTAssertEqual(timeline.currentConversationId, "c1")

        var handoff = message("d", .system, 4, body: "Ekibe aktardık")
        handoff.kind = "system"
        handoff.payload = ["event": "ai_handoff"]
        XCTAssertTrue(handoff.isAIHandoff)
        timeline.merge([handoff])
        XCTAssertFalse(timeline.currentConversationNeedsHandoff)

        timeline.merge([message("e", .endUser, 5, conversationId: "c2")])
        XCTAssertFalse(timeline.currentConversationNeedsHandoff)
        timeline.merge([message("f", .ai, 6, conversationId: "c2")])
        XCTAssertTrue(timeline.currentConversationNeedsHandoff)
        XCTAssertEqual(timeline.currentConversationId, "c2")
    }
}
