public enum FeedDeskLanguages {
    public static let supported: [String] = [
        "tr", "en", "es", "pt", "fr", "id", "hi", "bn", "ur", "ar", "de", "it",
        "nl", "ca", "sv", "da", "nb", "fi", "pl", "cs", "sk", "hu", "ro", "hr",
        "el", "ru", "uk", "ms", "vi", "th", "ja", "ko", "zh-Hans", "zh-Hant", "he"
    ]

    public static let rightToLeft: Set<String> = ["ar", "ur", "he"]

    public static func isRightToLeft(_ code: String) -> Bool {
        let base = LocaleResolver.normalize(code).split(separator: "-").first.map { String($0).lowercased() } ?? ""
        return rightToLeft.contains(base) || rightToLeft.contains(LocaleResolver.contractMapping(code))
    }
}
