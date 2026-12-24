import Foundation

package struct FatalNote: Codable, Sendable, Equatable {
    package var message: String
    package var location: String
    package var callStack: [String]
    package var date: Date

    package init(message: String, location: String, callStack: [String] = [], date: Date = Date()) {
        self.message = String(message.prefix(1000))
        self.location = location
        self.callStack = callStack.prefix(ErrorDescription.maxFrames).map(ErrorDescription.compact)
        self.date = date
    }

    package var reason: String {
        "\(message)\nat \(location)"
    }

    package var entry: ConsoleEntry {
        let text = ([CrashReport.prefix, reason] + callStack).joined(separator: "\n")
        return ConsoleEntry(
            level: .error,
            message: String(text.prefix(ContextRecorder.maxMessageLength)),
            timestamp: Timestamp.string(from: date)
        )
    }

    package func explains(_ report: CrashReport) -> Bool {
        let isTrap = report.signal.map { $0 == SIGTRAP || $0 == SIGILL } ?? true
        return isTrap && report.date >= date.addingTimeInterval(-24 * 60 * 60)
    }
}
