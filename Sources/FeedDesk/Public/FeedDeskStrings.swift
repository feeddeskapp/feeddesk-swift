import FeedDeskCore
import Foundation

package enum FeedDeskStrings {
    package static let source: StringTableSource = BundleStringTableSource(bundle: .module, subdirectory: "i18n")
    private static let resolver = Locked<LocaleResolver?>(nil)

    package static func localizer(for language: String?) -> Localizer {
        Localizer(requested: requestedLanguage(language), source: source)
    }

    package static func effectiveLanguage(for language: String?) -> String {
        let resolver = self.resolver.withLock { cached -> LocaleResolver in
            if let cached { return cached }
            let created = LocaleResolver(available: source.availableCodes())
            cached = created
            return created
        }
        return resolver.resolve(requestedLanguage(language))
    }

    private static func requestedLanguage(_ language: String?) -> String {
        language ?? Locale.preferredLanguages.first ?? LocaleResolver.primaryFallback
    }
}
