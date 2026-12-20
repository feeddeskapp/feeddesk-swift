import Foundation

package enum SocketIOClientEvent: Sendable, Equatable {
    case connected
    case disconnected
    case connectError(String)
    case event(SocketIOPacket)
}

package enum SocketIOAuthorization: Sendable, Equatable {
    case credentials([String: FeedDeskValue])
    case stop
}

package actor SocketIOClient {
    package typealias Authorizer = @Sendable (_ lastError: String?) async throws -> SocketIOAuthorization
    package typealias EventHandler = @Sendable (SocketIOClientEvent) async -> Void
    package typealias Sleeper = @Sendable (TimeInterval) async throws -> Void

    private let engineURL: URL
    private let namespace: String
    private let transport: WebSocketTransport
    private let backoff: ReconnectBackoff
    private let authorize: Authorizer
    private let onEvent: EventHandler
    private let sleep: Sleeper

    private var runTask: Task<Void, Never>?
    private var watchdog: Task<Void, Never>?
    private var channel: (any WebSocketChannel)?
    private var lastActivity = Date()
    private var lastError: String?
    private var attempt = 0
    private var generation = 0
    package private(set) var isConnected = false

    package init(
        origin: URL,
        namespace: String,
        transport: WebSocketTransport,
        backoff: ReconnectBackoff = ReconnectBackoff(),
        authorize: @escaping Authorizer,
        onEvent: @escaping EventHandler,
        sleep: @escaping Sleeper = { seconds in try await Task.sleep(nanoseconds: UInt64(max(0, seconds) * 1_000_000_000)) }
    ) {
        self.engineURL = Self.engineURL(for: origin)
        self.namespace = namespace
        self.transport = transport
        self.backoff = backoff
        self.authorize = authorize
        self.onEvent = onEvent
        self.sleep = sleep
    }

    package static func engineURL(for origin: URL) -> URL {
        var components = URLComponents(url: origin, resolvingAgainstBaseURL: false) ?? URLComponents()
        switch components.scheme?.lowercased() {
        case "https", "wss": components.scheme = "wss"
        default: components.scheme = "ws"
        }
        let base = components.path.hasSuffix("/") ? String(components.path.dropLast()) : components.path
        components.path = base + "/socket.io/"
        components.queryItems = [URLQueryItem(name: "EIO", value: "4"), URLQueryItem(name: "transport", value: "websocket")]
        return components.url ?? origin
    }

    package var isRunning: Bool { runTask != nil }

    package func start() {
        guard runTask == nil else { return }
        attempt = 0
        generation += 1
        let current = generation
        runTask = Task { [weak self] in
            await self?.runLoop(generation: current)
        }
    }

    package func stop() {
        generation += 1
        runTask?.cancel()
        runTask = nil
        watchdog?.cancel()
        watchdog = nil
        channel?.close()
        channel = nil
        let wasConnected = isConnected
        isConnected = false
        if wasConnected {
            let onEvent = self.onEvent
            Task { await onEvent(.disconnected) }
        }
    }

    package func emit<Value: Encodable>(_ name: String, _ data: Value) async throws {
        guard isConnected, let channel else { return }
        let packet = try SocketIOPacket.event(namespace: namespace, name: name, data: data)
        try await channel.send(packet.engineEncoded)
    }

    private func runLoop(generation current: Int) async {
        while !Task.isCancelled, generation == current {
            do {
                switch try await authorize(lastError) {
                case .stop:
                    finish(generation: current)
                    return
                case .credentials(let credentials):
                    guard generation == current else { return }
                    try await runSession(credentials: credentials, generation: current)
                }
            } catch {
                if Task.isCancelled { break }
            }
            guard generation == current else { return }
            await markDisconnected()
            if Task.isCancelled { break }
            attempt += 1
            do {
                try await sleep(backoff.delay(forAttempt: attempt))
            } catch {
                break
            }
        }
    }

    private func finish(generation current: Int) {
        guard generation == current else { return }
        runTask = nil
        channel?.close()
        channel = nil
    }

    private func markDisconnected() async {
        watchdog?.cancel()
        watchdog = nil
        channel?.close()
        channel = nil
        if isConnected {
            isConnected = false
            await onEvent(.disconnected)
        }
    }

    private func runSession(credentials: [String: FeedDeskValue], generation current: Int) async throws {
        let channel = transport.open(url: engineURL, headers: [:])
        self.channel = channel
        touch()
        startWatchdog(timeout: 25)

        while !Task.isCancelled, generation == current {
            let text = try await channel.receive()
            touch()
            guard let packet = EngineIOPacket.decode(text) else { continue }
            switch packet {
            case .open(let handshake):
                startWatchdog(timeout: TimeInterval(handshake.pingInterval + handshake.pingTimeout) / 1000)
                try await channel.send(SocketIOPacket.connect(namespace: namespace, auth: credentials).engineEncoded)
            case .ping(let payload):
                try await channel.send(EngineIOPacket.pong(payload).encoded)
            case .close:
                return
            case .message(let content):
                guard let socketPacket = SocketIOPacket.decode(content), socketPacket.namespace == namespace else { continue }
                if try await handle(socketPacket) == false {
                    return
                }
            case .pong, .upgrade, .noop:
                continue
            }
        }
    }

    private func handle(_ packet: SocketIOPacket) async throws -> Bool {
        switch packet.kind {
        case .connect:
            isConnected = true
            attempt = 0
            lastError = nil
            await onEvent(.connected)
        case .connectError:
            let message = packet.errorMessage ?? "CONNECT_ERROR"
            lastError = message
            await onEvent(.connectError(message))
            return false
        case .disconnect:
            return false
        case .event:
            await onEvent(.event(packet))
        case .ack, .binaryEvent, .binaryAck:
            break
        }
        return true
    }

    private func touch() {
        lastActivity = Date()
    }

    private func startWatchdog(timeout: TimeInterval) {
        watchdog?.cancel()
        let limit = max(1, timeout)
        watchdog = Task { [weak self] in
            while !Task.isCancelled {
                do {
                    try await Task.sleep(nanoseconds: UInt64(min(limit, 5) * 1_000_000_000))
                } catch {
                    return
                }
                guard let self else { return }
                if await self.isStale(limit: limit) {
                    await self.dropChannel()
                    return
                }
            }
        }
    }

    private func isStale(limit: TimeInterval) -> Bool {
        Date().timeIntervalSince(lastActivity) > limit
    }

    private func dropChannel() {
        channel?.close()
    }
}
