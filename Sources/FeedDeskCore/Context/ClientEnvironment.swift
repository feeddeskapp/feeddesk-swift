import Foundation

package struct ClientEnvironment: Sendable, Equatable {
    package var locale: String
    package var language: String
    package var timezone: String
    package var country: String?
    package var platform: String
    package var appVersion: String?
    package var buildNumber: String?
    package var sdk: SDKInfo

    package init(locale: String, language: String? = nil, timezone: String, country: String? = nil, platform: String, appVersion: String?, buildNumber: String?, sdk: SDKInfo) {
        self.locale = locale
        self.language = language ?? locale
        self.timezone = timezone
        self.country = country
        self.platform = platform
        self.appVersion = appVersion
        self.buildNumber = buildNumber
        self.sdk = sdk
    }

    package static func current(sdk: SDKInfo, language: String?, effectiveLanguage: String? = nil) -> ClientEnvironment {
        let info = Bundle.main.infoDictionary
        let locale = language ?? Locale.preferredLanguages.first ?? Locale.current.identifier
        return ClientEnvironment(
            locale: LocaleResolver.normalize(locale),
            language: effectiveLanguage,
            timezone: TimeZone.current.identifier,
            country: deviceCountry(),
            platform: "ios",
            appVersion: info?["CFBundleShortVersionString"] as? String,
            buildNumber: info?["CFBundleVersion"] as? String,
            sdk: sdk
        )
    }

    package static func deviceCountry(_ locale: Locale = .current) -> String? {
        let code: String?
        if #available(iOS 16, macOS 13, *) {
            code = locale.region?.identifier
        } else {
            code = locale.regionCode
        }
        guard let upper = code?.uppercased(), upper.count == 2, upper.allSatisfy({ $0.isASCII && $0.isLetter }) else { return nil }
        return upper
    }
}
