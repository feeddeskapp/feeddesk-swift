import XCTest
@testable import FeedDeskCore

final class SocketIOClientTests: XCTestCase {
    private let handshake = #"0{"sid":"s1","upgrades":[],"pingInterval":25000,"pingTimeout":20000}"#

    private func makeService(transport: FakeTransport, sessions: FakeSessions) -> ChatRealtimeService {
        ChatRealtimeService(
            origin: URL(string: "http://localhost:17430")!,
            key: "pk_live_1",
            sessions: sessions,
            transport: transport,
            backoff: ReconnectBackoff(base: 0, maximum: 0, jitter: 0),
            sleep: { _ in }
        )
    }

    func testHandshakeConnectPingAndEvents() async throws {
        let transport = FakeTransport()
        let sessions = FakeSessions()
        let service = makeService(transport: transport, sessions: sessions)
        let events = Locked<[ChatRealtimeEvent]>([])
        service.observe { event in events.withLock { $0.append(event) } }

        await service.start()
        let opened = await waitUntil { transport.channels.count == 1 }
        XCTAssertTrue(opened)
        let channel = try XCTUnwrap(transport.channels.first)
        XCTAssertEqual(transport.urls.first?.absoluteString, "ws://localhost:17430/socket.io/?EIO=4&transport=websocket")

        channel.serverSend(handshake)
        let sentConnect = await waitUntil { channel.sent.count == 1 }
        XCTAssertTrue(sentConnect)
        let connect = try XCTUnwrap(channel.sent.first)
        XCTAssertTrue(connect.hasPrefix("40/sdk,{"))
        let auth = try JSONDecoder().decode([String: String].self, from: Data(connect.dropFirst("40/sdk,".count).utf8))
        XCTAssertEqual(auth, ["key": "pk_live_1", "token": "tok-1"])

        channel.serverSend(#"40/sdk,{"sid":"n1"}"#)
        channel.serverSend("2")
        channel.serverSend(#"42/sdk,["typing",{"conversationId":"c1","name":null}]"#)
        let gotEvents = await waitUntil { events.value.count >= 2 && channel.sent.contains("3") }
        XCTAssertTrue(gotEvents)
        XCTAssertEqual(events.value.prefix(2), [.connected, .typing(conversationId: "c1", name: nil)])
        let connected = await service.isConnected
        XCTAssertTrue(connected)

        await service.sendTyping(conversationId: "c1")
        await service.sendTyping(conversationId: "c1")
        let typingPackets = channel.sent.filter { $0.hasPrefix(#"42/sdk,["typing""#) }
        XCTAssertEqual(typingPackets, [#"42/sdk,["typing",{"conversationId":"c1"}]"#])

        await service.stop()
        XCTAssertTrue(channel.isClosed)
        let disconnected = await waitUntil { events.value.last == .disconnected }
        XCTAssertTrue(disconnected)
    }

    func testSessionExpiredReidentifiesAndReconnects() async throws {
        let transport = FakeTransport()
        let sessions = FakeSessions()
        let service = makeService(transport: transport, sessions: sessions)

        await service.start()
        _ = await waitUntil { transport.channels.count == 1 }
        let first = try XCTUnwrap(transport.channels.first)
        first.serverSend(handshake)
        _ = await waitUntil { first.sent.count == 1 }
        first.serverSend(#"44/sdk,{"message":"SDK_SESSION_EXPIRED"}"#)

        let reopened = await waitUntil { transport.channels.count == 2 }
        XCTAssertTrue(reopened)
        let invalidated = await sessions.invalidated
        XCTAssertEqual(invalidated, ["tok-1"])
        XCTAssertTrue(first.isClosed)

        let second = transport.channels[1]
        second.serverSend(handshake)
        _ = await waitUntil { second.sent.count == 1 }
        XCTAssertTrue(second.sent.first?.contains(#""token":"tok-2""#) == true)
        await service.stop()
    }

    func testInvalidKeyStopsReconnecting() async throws {
        let transport = FakeTransport()
        let service = makeService(transport: transport, sessions: FakeSessions())

        await service.start()
        _ = await waitUntil { transport.channels.count == 1 }
        let channel = try XCTUnwrap(transport.channels.first)
        channel.serverSend(handshake)
        _ = await waitUntil { channel.sent.count == 1 }
        channel.serverSend(#"44/sdk,{"message":"INVALID_KEY"}"#)

        try await Task.sleep(nanoseconds: 150_000_000)
        XCTAssertEqual(transport.channels.count, 1)
        let connected = await service.isConnected
        XCTAssertFalse(connected)
    }

    func testDroppedConnectionReconnectsWithBackoff() async throws {
        let transport = FakeTransport()
        let service = makeService(transport: transport, sessions: FakeSessions())
        let events = Locked<[ChatRealtimeEvent]>([])
        service.observe { event in events.withLock { $0.append(event) } }

        await service.start()
        _ = await waitUntil { transport.channels.count == 1 }
        let first = transport.channels[0]
        first.serverSend(handshake)
        _ = await waitUntil { first.sent.count == 1 }
        first.serverSend("40/sdk,")
        _ = await waitUntil { events.value.contains(.connected) }
        first.close()

        let reconnected = await waitUntil { transport.channels.count == 2 }
        XCTAssertTrue(reconnected)
        XCTAssertTrue(events.value.contains(.disconnected))
        await service.stop()
    }
}
