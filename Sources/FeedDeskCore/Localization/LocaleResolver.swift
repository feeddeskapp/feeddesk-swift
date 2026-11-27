import Foundation

package struct LocaleResolver: Sendable {
    package static let primaryFallback = "en"
    package static let sourceLanguage = "tr"

    private let available: [String: String]

    package init(available: Set<String>) {
        var lookup: [String: String] = [:]
        for code in available {
            lookup[code.lowercased()] = code
        }
        self.available = lookup
    }

    package static func normalize(_ identifier: String) -> String {
        let withoutKeywords = identifier.split(separator: "@").first.map(String.init) ?? identifier
        return withoutKeywords.replacingOccurrences(of: "_", with: "-")
    }

    package static func contractMapping(_ identifier: String) -> String {
        let parts = normalize(identifier).split(separator: "-").map { String($0).lowercased() }
        guard let language = parts.first, !language.isEmpty else { return "" }
        let subtags = Set(parts.dropFirst())
        switch language {
        case "no", "nn", "nb":
            return "nb"
        case "iw", "he":
            return "he"
        case "zh":
            if subtags.contains("hans") { return "zh-Hans" }
            if !subtags.isDisjoint(with: ["hant", "tw", "hk", "mo"]) { return "zh-Hant" }
            return "zh-Hans"
        default:
            return language
        }
    }

    package func candidates(for identifier: String) -> [String] {
        let requested = [Self.normalize(identifier), Self.contractMapping(identifier), Self.primaryFallback, Self.sourceLanguage]
        var result: [String] = []
        for code in requested {
            guard let canonical = available[code.lowercased()], !result.contains(canonical) else { continue }
            result.append(canonical)
        }
        return result
    }

    package func resolve(_ identifier: String) -> String {
        candidates(for: identifier).first ?? Self.sourceLanguage
    }
}
