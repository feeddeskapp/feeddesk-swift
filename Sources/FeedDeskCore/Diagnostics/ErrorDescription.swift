import Foundation

package enum ErrorDescription {
    package static let maxFrames = 10

    package static func summary(of error: Error) -> String {
        let bridged = error as NSError
        return "\(String(reflecting: type(of: error))): \(String(describing: error)) (\(bridged.domain) \(bridged.code))"
    }

    package static func text(for error: Error, file: String, line: Int, function: String, callStack: [String]) -> String {
        let frames = callStack.prefix(maxFrames).map(compact)
        return ([String(summary(of: error).prefix(1000)), "at \(function) (\(file):\(line))"] + frames).joined(separator: "\n")
    }

    package static func compact(_ symbol: String) -> String {
        symbol
            .split(separator: " ", omittingEmptySubsequences: true)
            .joined(separator: " ")
            .replacingOccurrences(of: "0x0+(?=[0-9a-f])", with: "0x", options: .regularExpression)
    }
}
