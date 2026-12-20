import XCTest
@testable import FeedDeskCore

final class SocketPacketTests: XCTestCase {
    func testDecodesEngineHandshake() throws {
        let packet = EngineIOPacket.decode(#"0{"sid":"abc","upgrades":[],"pingInterval":25000,"pingTimeout":20000,"maxPayload":1000000}"#)
        XCTAssertEqual(packet, .open(EngineIOHandshake(sid: "abc", pingInterval: 25000, pingTimeout: 20000, maxPayload: 1_000_000)))
    }

    func testEnginePingPongAndMessage() {
        XCTAssertEqual(EngineIOPacket.decode("2"), .ping(""))
        XCTAssertEqual(EngineIOPacket.pong("").encoded, "3")
        XCTAssertEqual(EngineIOPacket.decode("3probe"), .pong("probe"))
        XCTAssertEqual(EngineIOPacket.decode("40/sdk,"), .message("0/sdk,"))
        XCTAssertEqual(EngineIOPacket.decode("1"), .close)
        XCTAssertEqual(EngineIOPacket.decode("6"), .noop)
        XCTAssertNil(EngineIOPacket.decode(""))
        XCTAssertNil(EngineIOPacket.decode("9x"))
    }

    func testEncodesNamespaceConnectWithAuth() throws {
        let packet = SocketIOPacket.connect(namespace: "/sdk", auth: ["key": "pk_1"])
        XCTAssertEqual(packet.engineEncoded, #"40/sdk,{"key":"pk_1"}"#)
    }

    func testDecodesNamespacedEvent() throws {
        let packet = try XCTUnwrap(SocketIOPacket.decode(#"2/sdk,["typing",{"conversationId":"c1","name":"Ayşe"}]"#))
        XCTAssertEqual(packet.kind, .event)
        XCTAssertEqual(packet.namespace, "/sdk")
        XCTAssertNil(packet.ackId)
        XCTAssertEqual(packet.eventName, "typing")
        XCTAssertEqual(ChatRealtimeEvent.decode(packet), .typing(conversationId: "c1", name: "Ayşe", from: nil))
    }

    func testDecodesTypingFromAI() throws {
        let ai = try XCTUnwrap(SocketIOPacket.decode(#"2/sdk,["typing",{"conversationId":"c1","name":"Asistan","from":"ai"}]"#))
        XCTAssertEqual(ChatRealtimeEvent.decode(ai), .typing(conversationId: "c1", name: "Asistan", from: .ai))
        let team = try XCTUnwrap(SocketIOPacket.decode(#"2/sdk,["typing",{"conversationId":"c1","name":"Ayşe","from":"team"}]"#))
        XCTAssertEqual(ChatRealtimeEvent.decode(team), .typing(conversationId: "c1", name: "Ayşe", from: .team))
        let unknown = try XCTUnwrap(SocketIOPacket.decode(#"2/sdk,["typing",{"conversationId":"c1","name":null,"from":"bot"}]"#))
        XCTAssertEqual(ChatRealtimeEvent.decode(unknown), .typing(conversationId: "c1", name: nil, from: nil))
    }

    func testDecodesAIChatMessageEvent() throws {
        let text = #"2/sdk,["message",{"conversationId":"c1","message":{"id":"m1","conversationId":"c1","sender":"ai","kind":"text","body":"Merhaba","payload":{"persona":"Asistan"},"createdAt":"2026-11-25T04:43:27.025Z","readAt":null,"senderName":null,"attachments":[]}}]"#
        guard case .message(_, let message)? = ChatRealtimeEvent.decode(try XCTUnwrap(SocketIOPacket.decode(text))) else {
            return XCTFail("Expected message event")
        }
        XCTAssertEqual(message.sender, .ai)
        XCTAssertTrue(message.isAI)
        XCTAssertTrue(message.isIncoming)
        XCTAssertEqual(message.aiPersona, "Asistan")
    }

    func testDecodesAckIdAndDefaultNamespace() throws {
        let packet = try XCTUnwrap(SocketIOPacket.decode(#"212["ready",{"endUserId":"u1"}]"#))
        XCTAssertEqual(packet.namespace, "/")
        XCTAssertEqual(packet.ackId, 12)
        XCTAssertEqual(packet.eventName, "ready")

        let namespaced = try XCTUnwrap(SocketIOPacket.decode(#"3/sdk,7[{"ok":true}]"#))
        XCTAssertEqual(namespaced.kind, .ack)
        XCTAssertEqual(namespaced.ackId, 7)
        XCTAssertEqual(namespaced.payload, #"[{"ok":true}]"#)
    }

    func testDecodesConnectAckAndErrors() throws {
        let connected = try XCTUnwrap(SocketIOPacket.decode(#"0/sdk,{"sid":"x"}"#))
        XCTAssertEqual(connected.kind, .connect)
        XCTAssertEqual(connected.namespace, "/sdk")

        let failure = try XCTUnwrap(SocketIOPacket.decode(#"4/sdk,{"message":"SDK_SESSION_EXPIRED"}"#))
        XCTAssertEqual(failure.kind, .connectError)
        XCTAssertEqual(failure.errorMessage, "SDK_SESSION_EXPIRED")

        let bare = try XCTUnwrap(SocketIOPacket.decode("1/sdk"))
        XCTAssertEqual(bare.kind, .disconnect)
        XCTAssertEqual(bare.namespace, "/sdk")
        XCTAssertNil(bare.payload)
    }

    func testSkipsBinaryAttachmentPrefix() throws {
        let packet = try XCTUnwrap(SocketIOPacket.decode(#"51-/sdk,["upload",{"_placeholder":true,"num":0}]"#))
        XCTAssertEqual(packet.kind, .binaryEvent)
        XCTAssertEqual(packet.namespace, "/sdk")
        XCTAssertEqual(packet.eventName, nil)
    }

    func testEventRoundTrip() throws {
        let packet = try SocketIOPacket.event(namespace: "/sdk", name: "typing", data: EmptyBody())
        XCTAssertEqual(packet.engineEncoded, #"42/sdk,["typing",{}]"#)
        let decoded = try XCTUnwrap(SocketIOPacket.decode(packet.encoded))
        XCTAssertEqual(decoded, packet)
        XCTAssertEqual(try decoded.eventData(EmptyBody.self), EmptyBody())
    }

    func testDecodesChatMessageEvent() throws {
        let text = #"2/sdk,["message",{"conversationId":"c1","message":{"id":"m1","conversationId":"c1","sender":"team","kind":"text","body":"Merhaba","payload":null,"createdAt":"2026-11-25T04:43:27.025Z","readAt":null,"senderName":"Demo","attachments":[]}}]"#
        let event = ChatRealtimeEvent.decode(try XCTUnwrap(SocketIOPacket.decode(text)))
        guard case .message(let conversationId, let message)? = event else {
            return XCTFail("Expected message event")
        }
        XCTAssertEqual(conversationId, "c1")
        XCTAssertEqual(message.sender, .team)
        XCTAssertEqual(message.body, "Merhaba")
        XCTAssertEqual(message.senderName, "Demo")
    }

    func testDecodesConversationAndReadEvents() throws {
        let conversation = try XCTUnwrap(SocketIOPacket.decode(#"2/sdk,["conversation",{"id":"c1","status":"closed","unread":2}]"#))
        XCTAssertEqual(ChatRealtimeEvent.decode(conversation), .conversation(id: "c1", status: "closed", unread: 2))
        let read = try XCTUnwrap(SocketIOPacket.decode(#"2/sdk,["read",{"conversationId":"c1","readAt":"2026-01-01T00:00:00.000Z"}]"#))
        XCTAssertEqual(ChatRealtimeEvent.decode(read), .read(conversationId: "c1", readAt: "2026-01-01T00:00:00.000Z"))
        let unknown = try XCTUnwrap(SocketIOPacket.decode(#"2/sdk,["other",{}]"#))
        XCTAssertNil(ChatRealtimeEvent.decode(unknown))
    }

    func testEngineURL() {
        XCTAssertEqual(
            SocketIOClient.engineURL(for: URL(string: "https://api.example.com")!).absoluteString,
            "wss://api.example.com/socket.io/?EIO=4&transport=websocket"
        )
        XCTAssertEqual(
            SocketIOClient.engineURL(for: URL(string: "http://localhost:17430/")!).absoluteString,
            "ws://localhost:17430/socket.io/?EIO=4&transport=websocket"
        )
    }

    func testBackoffGrowsAndCaps() {
        let backoff = ReconnectBackoff(base: 1, maximum: 30, jitter: 0)
        XCTAssertEqual(backoff.delay(forAttempt: 0), 0)
        XCTAssertEqual(backoff.delay(forAttempt: 1), 1)
        XCTAssertEqual(backoff.delay(forAttempt: 3), 4)
        XCTAssertEqual(backoff.delay(forAttempt: 10), 30)
        let jittered = ReconnectBackoff(base: 2, maximum: 30, jitter: 0.5)
        XCTAssertEqual(jittered.delay(forAttempt: 1, random: 0), 1)
        XCTAssertEqual(jittered.delay(forAttempt: 1, random: 1), 3)
    }
}
