import Foundation

package final class ContextRecorder: Sendable {
    package static let capacity = 50
    package static let maxMessageLength = 2000

    private struct State {
        var console = RingBuffer<ConsoleEntry>(capacity: ContextRecorder.capacity)
        var network = RingBuffer<NetworkEntry>(capacity: ContextRecorder.capacity)
        var breadcrumbs = RingBuffer<Breadcrumb>(capacity: ContextRecorder.capacity)
        var screen: String?
        var previousCrash: ConsoleEntry?
    }

    private let state = Locked(State())
    private let masker = PIIMasker()

    package init() {}

    package var currentScreen: String? {
        state.value.screen
    }

    package var previousCrash: ConsoleEntry? {
        state.value.previousCrash
    }

    package func setPreviousCrash(_ entry: ConsoleEntry?) {
        state.withLock { $0.previousCrash = entry }
    }

    package func log(_ message: String, level: FeedDeskLogLevel, at date: Date = Date()) {
        let entry = ConsoleEntry(
            level: level,
            message: String(message.prefix(Self.maxMessageLength)),
            timestamp: Timestamp.string(from: date)
        )
        state.withLock { $0.console.append(entry) }
    }

    package func track(_ event: String, data: [String: FeedDeskValue], at date: Date = Date()) {
        breadcrumb(.event, event, data: data, at: date)
    }

    package func breadcrumb(_ type: BreadcrumbType, _ message: String, data: [String: FeedDeskValue]? = nil, at date: Date = Date()) {
        let entry = Breadcrumb(
            type: type,
            message: String(message.prefix(Self.maxMessageLength)),
            timestamp: Timestamp.string(from: date),
            data: data?.isEmpty == true ? nil : data
        )
        state.withLock { $0.breadcrumbs.append(entry) }
    }

    package func setScreen(_ name: String, at date: Date = Date()) {
        let entry = Breadcrumb(type: .navigation, message: name, timestamp: Timestamp.string(from: date), data: nil)
        state.withLock { state in
            guard state.screen != name else { return }
            state.screen = name
            state.breadcrumbs.append(entry)
        }
    }

    package func recordNetwork(method: String, url: URL?, status: Int?, duration: TimeInterval, error: String?, at date: Date = Date()) {
        let entry = NetworkEntry(
            method: method.uppercased(),
            url: url.map { masker.maskQuery(in: $0.absoluteString) } ?? "",
            status: status,
            durationMs: max(0, Int((duration * 1000).rounded())),
            timestamp: Timestamp.string(from: date),
            error: error
        )
        state.withLock { $0.network.append(entry) }
    }

    package func snapshot() -> FeedbackLogs {
        state.withLock { state in
            let crash = state.previousCrash.map { [$0] } ?? []
            return FeedbackLogs(
                console: crash + state.console.elements.suffix(Self.capacity - crash.count),
                network: state.network.elements,
                breadcrumbs: state.breadcrumbs.elements
            )
        }
    }

    package func clear() {
        state.withLock { state in
            state.console.removeAll()
            state.network.removeAll()
            state.breadcrumbs.removeAll()
            state.previousCrash = nil
        }
    }
}
