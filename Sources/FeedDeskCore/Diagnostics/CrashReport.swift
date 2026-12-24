import Foundation

package struct CrashReport: Sendable, Equatable {
    package static let prefix = "[Previous session crash]"

    package var date: Date
    package var signal: Int?
    package var exceptionType: Int?
    package var exceptionCode: Int?
    package var reason: String?
    package var terminationReason: String?
    package var appVersion: String?
    package var buildNumber: String?
    package var osVersion: String?
    package var callStack: CrashCallStack?

    package init(
        date: Date,
        signal: Int? = nil,
        exceptionType: Int? = nil,
        exceptionCode: Int? = nil,
        reason: String? = nil,
        terminationReason: String? = nil,
        appVersion: String? = nil,
        buildNumber: String? = nil,
        osVersion: String? = nil,
        callStack: CrashCallStack? = nil
    ) {
        self.date = date
        self.signal = signal
        self.exceptionType = exceptionType
        self.exceptionCode = exceptionCode
        self.reason = reason
        self.terminationReason = terminationReason
        self.appVersion = appVersion
        self.buildNumber = buildNumber
        self.osVersion = osVersion
        self.callStack = callStack
    }

    package func entry(appBinary: String?) -> ConsoleEntry {
        ConsoleEntry(
            level: .error,
            message: String(text(appBinary: appBinary).prefix(ContextRecorder.maxMessageLength)),
            timestamp: Timestamp.string(from: date)
        )
    }

    private func text(appBinary: String?) -> String {
        var lines = [Self.prefix]
        let cause = [
            exceptionType.map { Self.exceptionNames[$0] ?? "exception \($0)" },
            signal.map { Self.signalNames[$0] ?? "signal \($0)" },
            exceptionCode.map { "code \($0)" }
        ].compactMap { $0 }
        if !cause.isEmpty { lines.append(cause.joined(separator: " ")) }
        if let reason, !reason.isEmpty { lines.append(String(reason.prefix(400))) }
        if let terminationReason, !terminationReason.isEmpty { lines.append(String(terminationReason.prefix(200))) }
        let version = [
            appVersion.map { "app \($0)" },
            buildNumber.map { "build \($0)" },
            osVersion
        ].compactMap { $0 }
        if !version.isEmpty { lines.append(version.joined(separator: ", ")) }
        guard let frames = callStack?.frames else { return lines.joined(separator: "\n") }
        if let appBinary, let uuid = frames.first(where: { $0.binary == appBinary })?.binaryUUID {
            lines.append("\(appBinary) uuid \(Self.maskSafe(uuid))")
        }
        for (index, frame) in frames.enumerated() {
            lines.append("\(index) \(frame.binary) 0x\(String(frame.address, radix: 16)) 0x\(String(frame.loadAddress, radix: 16))")
        }
        return lines.joined(separator: "\n")
    }

    private static func maskSafe(_ uuid: String) -> String {
        let hex = Array(uuid.replacingOccurrences(of: "-", with: "").uppercased())
        return stride(from: 0, to: hex.count, by: 8)
            .map { String(hex[$0..<min($0 + 8, hex.count)]) }
            .joined(separator: ":")
    }

    private static let exceptionNames = [
        1: "EXC_BAD_ACCESS", 2: "EXC_BAD_INSTRUCTION", 3: "EXC_ARITHMETIC", 5: "EXC_SOFTWARE",
        6: "EXC_BREAKPOINT", 10: "EXC_CRASH", 11: "EXC_RESOURCE", 12: "EXC_GUARD"
    ]

    private static let signalNames = [
        4: "SIGILL", 5: "SIGTRAP", 6: "SIGABRT", 8: "SIGFPE", 9: "SIGKILL", 10: "SIGBUS", 11: "SIGSEGV", 13: "SIGPIPE", 15: "SIGTERM"
    ]
}
