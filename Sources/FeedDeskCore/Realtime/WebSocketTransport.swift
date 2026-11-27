import Foundation

package protocol WebSocketChannel: Sendable {
    func send(_ text: String) async throws
    func receive() async throws -> String
    func close()
}

package protocol WebSocketTransport: Sendable {
    func open(url: URL, headers: [String: String]) -> any WebSocketChannel
}

package struct URLSessionWebSocketTransport: WebSocketTransport {
    private let session: URLSession

    package init(session: URLSession = URLSession(configuration: .default)) {
        self.session = session
    }

    package func open(url: URL, headers: [String: String]) -> any WebSocketChannel {
        var request = URLRequest(url: url)
        request.timeoutInterval = 20
        for (name, value) in headers {
            request.setValue(value, forHTTPHeaderField: name)
        }
        let task = session.webSocketTask(with: request)
        task.maximumMessageSize = 4 * 1024 * 1024
        task.resume()
        return URLSessionWebSocketChannel(task: task)
    }
}

private final class URLSessionWebSocketChannel: WebSocketChannel, @unchecked Sendable {
    private let task: URLSessionWebSocketTask

    init(task: URLSessionWebSocketTask) {
        self.task = task
    }

    func send(_ text: String) async throws {
        try await task.send(.string(text))
    }

    func receive() async throws -> String {
        switch try await task.receive() {
        case .string(let text):
            return text
        case .data(let data):
            return String(decoding: data, as: UTF8.self)
        @unknown default:
            return ""
        }
    }

    func close() {
        task.cancel(with: .normalClosure, reason: nil)
    }
}

package struct ReconnectBackoff: Sendable, Equatable {
    package var base: TimeInterval
    package var maximum: TimeInterval
    package var jitter: Double

    package init(base: TimeInterval = 1, maximum: TimeInterval = 30, jitter: Double = 0.25) {
        self.base = base
        self.maximum = maximum
        self.jitter = jitter
    }

    package func delay(forAttempt attempt: Int, random: Double = Double.random(in: 0...1)) -> TimeInterval {
        guard attempt > 0 else { return 0 }
        let exponent = min(attempt - 1, 16)
        let raw = min(maximum, base * pow(2, Double(exponent)))
        let spread = raw * jitter
        return max(0, min(maximum, raw - spread + 2 * spread * random))
    }
}
