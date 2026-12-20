import Foundation

package protocol SessionTokenProviding: Sendable {
    func token() async throws -> String
    func invalidate(token: String) async
}

extension SessionManager: SessionTokenProviding {}

package protocol ChatRealtime: Sendable {
    func start() async
    func stop() async
    func sendTyping() async
    @discardableResult
    func observe(_ handler: @escaping @Sendable (ChatRealtimeEvent) -> Void) -> UUID
    func removeObserver(_ id: UUID)
}

package final class ChatRealtimeService: ChatRealtime {
    package static let namespace = "/sdk"
    package static let typingInterval: TimeInterval = 2.5

    private struct State {
        var observers: [UUID: @Sendable (ChatRealtimeEvent) -> Void] = [:]
        var lastToken: String?
        var lastTypingSent: Date?
    }

    private let state = Locked(State())
    private let now: @Sendable () -> Date
    private let client: SocketIOClient

    package init(
        origin: URL,
        key: String,
        sessions: SessionTokenProviding,
        transport: WebSocketTransport,
        backoff: ReconnectBackoff = ReconnectBackoff(),
        sleep: SocketIOClient.Sleeper? = nil,
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.now = now
        let state = self.state
        let authorize: SocketIOClient.Authorizer = { lastError in
            try await Self.authorize(key: key, sessions: sessions, state: state, lastError: lastError)
        }
        let onEvent: SocketIOClient.EventHandler = { event in
            Self.dispatch(event, state: state)
        }
        if let sleep {
            client = SocketIOClient(origin: origin, namespace: Self.namespace, transport: transport, backoff: backoff, authorize: authorize, onEvent: onEvent, sleep: sleep)
        } else {
            client = SocketIOClient(origin: origin, namespace: Self.namespace, transport: transport, backoff: backoff, authorize: authorize, onEvent: onEvent)
        }
    }

    package func start() async {
        await client.start()
    }

    package func stop() async {
        await client.stop()
    }

    package var isConnected: Bool {
        get async { await client.isConnected }
    }

    package func sendTyping() async {
        let current = now()
        let shouldSend = state.withLock { state -> Bool in
            if let last = state.lastTypingSent, current.timeIntervalSince(last) < Self.typingInterval {
                return false
            }
            state.lastTypingSent = current
            return true
        }
        guard shouldSend else { return }
        try? await client.emit("typing", EmptyBody())
    }

    @discardableResult
    package func observe(_ handler: @escaping @Sendable (ChatRealtimeEvent) -> Void) -> UUID {
        let id = UUID()
        state.withLock { $0.observers[id] = handler }
        return id
    }

    package func removeObserver(_ id: UUID) {
        _ = state.withLock { $0.observers.removeValue(forKey: id) }
    }

    private static func authorize(
        key: String,
        sessions: SessionTokenProviding,
        state: Locked<State>,
        lastError: String?
    ) async throws -> SocketIOAuthorization {
        if lastError == "INVALID_KEY" {
            return .stop
        }
        if lastError == "SDK_SESSION_EXPIRED", let stale = state.value.lastToken {
            await sessions.invalidate(token: stale)
        }
        let token = try await sessions.token()
        state.withLock { $0.lastToken = token }
        return .credentials([
            "key": .string(key),
            "token": .string(token),
            "features": .array(SDKFeatures.supported.map(FeedDeskValue.string))
        ])
    }

    private static func dispatch(_ event: SocketIOClientEvent, state: Locked<State>) {
        let mapped: ChatRealtimeEvent?
        switch event {
        case .connected: mapped = .connected
        case .disconnected: mapped = .disconnected
        case .connectError: mapped = nil
        case .event(let packet): mapped = ChatRealtimeEvent.decode(packet)
        }
        guard let mapped else { return }
        let observers = Array(state.value.observers.values)
        observers.forEach { $0(mapped) }
    }
}
