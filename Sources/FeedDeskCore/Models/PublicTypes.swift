public enum FeedbackType: String, Codable, Sendable, CaseIterable, Identifiable {
    case bug
    case feature
    case general

    public var id: String { rawValue }
}

public enum FeedDeskLogLevel: String, Codable, Sendable, CaseIterable {
    case log
    case info
    case warn
    case error
    case debug
}

public enum FeedDeskTheme: String, Codable, Sendable, CaseIterable {
    case light
    case dark
    case auto
}

public enum FeedDeskTab: String, Codable, Sendable, CaseIterable, Identifiable {
    case feedback
    case board
    case roadmap
    case changelog
    case chat

    public var id: String { rawValue }
}

public enum FeedDeskPurchaseStore: String, Codable, Sendable, CaseIterable {
    case appStore = "app_store"
    case playStore = "play_store"
    case adapty
}
