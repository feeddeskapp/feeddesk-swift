import Foundation

package enum Timestamp {
    private static let fractional = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
    private static let plain = Date.ISO8601FormatStyle()

    package static func string(from date: Date = Date()) -> String {
        fractional.format(date)
    }

    package static func date(from string: String) -> Date? {
        if let date = try? fractional.parse(string) {
            return date
        }
        return try? plain.parse(string)
    }
}
