import Foundation

package struct PIIMasker: Sendable {
    package static let redacted = "[redacted]"
    private static let patterns = MaskingPatterns()

    package init() {}

    package func mask(_ text: String) -> String {
        guard !text.isEmpty else { return text }
        var result = maskCards(text)
        result = Self.patterns.email.stringByReplacingMatches(
            in: result,
            range: NSRange(location: 0, length: (result as NSString).length),
            withTemplate: Self.redacted
        )
        result = maskPhones(result)
        result = Self.patterns.password.stringByReplacingMatches(
            in: result,
            range: NSRange(location: 0, length: (result as NSString).length),
            withTemplate: "$1\(Self.redacted)"
        )
        return result
    }

    package func maskCardsOnly(_ text: String) -> String {
        maskCards(text)
    }

    package func mask(_ value: FeedDeskValue) -> FeedDeskValue {
        switch value {
        case .string(let text):
            return .string(mask(text))
        case .array(let items):
            return .array(items.map { mask($0) })
        case .object(let object):
            return .object(mask(object))
        case .int, .double, .bool, .null:
            return value
        }
    }

    package func mask(_ object: [String: FeedDeskValue]) -> [String: FeedDeskValue] {
        var result: [String: FeedDeskValue] = [:]
        for (key, value) in object {
            result[key] = Self.isSensitiveKey(key) ? .string(Self.redacted) : mask(value)
        }
        return result
    }

    package static func isSensitiveKey(_ key: String) -> Bool {
        let lowered = key.lowercased()
        return lowered.contains("password") || lowered.contains("passwd") || lowered == "pwd"
    }

    package func maskQuery(in urlString: String) -> String {
        guard var components = URLComponents(string: urlString), components.scheme != nil else {
            return urlString
        }
        components.user = nil
        components.password = nil
        components.fragment = nil
        let items = components.queryItems ?? []
        components.query = nil
        var result = components.string ?? urlString
        if !items.isEmpty {
            let query = items
                .map { $0.value == nil ? $0.name : "\($0.name)=\(Self.redacted)" }
                .joined(separator: "&")
            result += "?" + query
        }
        return result
    }

    private func maskCards(_ text: String) -> String {
        replace(Self.patterns.card, in: text) { _ in true }
    }

    private func maskPhones(_ text: String) -> String {
        replace(Self.patterns.phone, in: text) { candidate in
            let digits = candidate.filter(\.isNumber).count
            guard (9...15).contains(digits) else { return false }
            let range = NSRange(location: 0, length: (candidate as NSString).length)
            return Self.patterns.datePrefix.firstMatch(in: candidate, range: range) == nil
        }
    }

    private func replace(
        _ expression: NSRegularExpression,
        in text: String,
        where accept: (String) -> Bool
    ) -> String {
        let source = text as NSString
        let matches = expression.matches(in: text, range: NSRange(location: 0, length: source.length))
        guard !matches.isEmpty else { return text }
        var result = ""
        var cursor = 0
        for match in matches {
            let candidate = source.substring(with: match.range)
            guard accept(candidate) else { continue }
            result += source.substring(with: NSRange(location: cursor, length: match.range.location - cursor))
            result += Self.redacted
            cursor = match.range.location + match.range.length
        }
        result += source.substring(from: cursor)
        return result
    }
}

private final class MaskingPatterns: @unchecked Sendable {
    let card = MaskingPatterns.make(#"(?<!\d)(?:\d[ -]?){12,18}\d(?!\d)"#)
    let email = MaskingPatterns.make(#"[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}"#, options: .caseInsensitive)
    let phone = MaskingPatterns.make(#"(?<![\w+])(?:\+|\()?\d[\d ()-]{6,}\d(?!\w)"#)
    let datePrefix = MaskingPatterns.make(#"^\(?\d{4}-\d{2}-\d{2}"#)
    let password = MaskingPatterns.make(
        #"((?:"|')?(?:password|passwd|pwd)(?:"|')?\s*[:=]\s*(?:"|')?)[^"'\s&,;}]+"#,
        options: .caseInsensitive
    )

    private static func make(_ pattern: String, options: NSRegularExpression.Options = []) -> NSRegularExpression {
        do {
            return try NSRegularExpression(pattern: pattern, options: options)
        } catch {
            preconditionFailure("Invalid masking pattern: \(pattern)")
        }
    }
}
