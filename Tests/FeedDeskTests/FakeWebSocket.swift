import Foundation
@testable import FeedDeskCore

final class FakeChannel: WebSocketChannel, @unchecked Sendable {
    private struct State {
        var inbox: [String] = []
        var waiters: [CheckedContinuation<String, Error>] = []
        var sent: [String] = []
        var closed = false
    }

    private let state = Locked(State())

    var sent: [String] { state.value.sent }
    var isClosed: Bool { state.value.closed }

    func send(_ text: String) async throws {
        let closed = state.withLock { state -> Bool in
            if !state.closed { state.sent.append(text) }
            return state.closed
        }
        if closed { throw URLError(.networkConnectionLost) }
    }

    func receive() async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            let action = state.withLock { state -> (String?, Bool) in
                if state.closed { return (nil, true) }
                if !state.inbox.isEmpty { return (state.inbox.removeFirst(), false) }
                state.waiters.append(continuation)
                return (nil, false)
            }
            if action.1 {
                continuation.resume(throwing: URLError(.networkConnectionLost))
            } else if let text = action.0 {
                continuation.resume(returning: text)
            }
        }
    }

    func serverSend(_ text: String) {
        let waiter = state.withLock { state -> CheckedContinuation<String, Error>? in
            guard !state.closed else { return nil }
            if state.waiters.isEmpty {
                state.inbox.append(text)
                return nil
            }
            return state.waiters.removeFirst()
        }
        waiter?.resume(returning: text)
    }

    func close() {
        let waiters = state.withLock { state -> [CheckedContinuation<String, Error>] in
            state.closed = true
            defer { state.waiters = [] }
            return state.waiters
        }
        waiters.forEach { $0.resume(throwing: URLError(.networkConnectionLost)) }
    }
}

final class FakeTransport: WebSocketTransport, @unchecked Sendable {
    private let state = Locked<[(URL, FakeChannel)]>([])

    var channels: [FakeChannel] { state.value.map(\.1) }
    var urls: [URL] { state.value.map(\.0) }

    func open(url: URL, headers: [String: String]) -> any WebSocketChannel {
        let channel = FakeChannel()
        state.withLock { $0.append((url, channel)) }
        return channel
    }
}

actor FakeSessions: SessionTokenProviding {
    private var counter = 1
    private(set) var invalidated: [String] = []

    func token() async throws -> String {
        "tok-\(counter)"
    }

    func invalidate(token: String) async {
        invalidated.append(token)
        counter += 1
    }
}

func waitUntil(timeout: TimeInterval = 2, _ condition: @escaping () async -> Bool) async -> Bool {
    let deadline = Date().addingTimeInterval(timeout)
    while Date() < deadline {
        if await condition() { return true }
        try? await Task.sleep(nanoseconds: 10_000_000)
    }
    return await condition()
}
