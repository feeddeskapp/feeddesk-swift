import Foundation

package struct Localizer: Sendable {
    package let languageCode: String
    private let tables: [[String: String]]

    package init(requested: String, source: StringTableSource) {
        let codes = LocaleResolver(available: source.availableCodes()).candidates(for: requested)
        languageCode = codes.first ?? LocaleResolver.sourceLanguage
        tables = codes.compactMap { source.table(for: $0) }
    }

    package static let empty = Localizer(requested: LocaleResolver.sourceLanguage, source: InMemoryStringTableSource([:]))

    package var isRightToLeft: Bool {
        FeedDeskLanguages.isRightToLeft(languageCode)
    }

    package func callAsFunction(_ key: String, _ arguments: [String: String] = [:]) -> String {
        var text = tables.lazy.compactMap { $0[key] }.first ?? key
        for (name, value) in arguments {
            text = text.replacingOccurrences(of: "{\(name)}", with: value)
        }
        return text
    }
}
