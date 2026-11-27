package struct FeedbackRequest: Codable, Sendable, Equatable {
    package var type: FeedbackType
    package var message: String
    package var title: String?
    package var rating: Int?
    package var email: String?
    package var attachmentIds: [String]
    package var context: FeedbackContext
    package var logs: FeedbackLogs
}

package struct Viewport: Codable, Sendable, Equatable {
    package var width: Int
    package var height: Int

    package init(width: Int, height: Int) {
        self.width = width
        self.height = height
    }
}

package struct SDKInfo: Codable, Sendable, Equatable {
    package var name: String
    package var version: String

    package init(name: String, version: String) {
        self.name = name
        self.version = version
    }
}

package struct FeedbackContext: Codable, Sendable, Equatable {
    package var device: String?
    package var deviceModel: String?
    package var os: String
    package var osVersion: String
    package var appVersion: String?
    package var buildNumber: String?
    package var screen: String?
    package var locale: String
    package var timezone: String
    package var viewport: Viewport?
    package var sdk: SDKInfo
    package var custom: [String: FeedDeskValue]?
}

package enum BreadcrumbType: String, Codable, Sendable {
    case navigation
    case event
    case log
    case custom
}

package struct ConsoleEntry: Codable, Sendable, Equatable {
    package var level: FeedDeskLogLevel
    package var message: String
    package var timestamp: String
}

package struct NetworkEntry: Codable, Sendable, Equatable {
    package var method: String
    package var url: String
    package var status: Int?
    package var durationMs: Int
    package var timestamp: String
    package var error: String?
}

package struct Breadcrumb: Codable, Sendable, Equatable {
    package var type: BreadcrumbType
    package var message: String
    package var timestamp: String
    package var data: [String: FeedDeskValue]?
}

package struct FeedbackLogs: Codable, Sendable, Equatable {
    package var console: [ConsoleEntry]
    package var network: [NetworkEntry]
    package var breadcrumbs: [Breadcrumb]

    package init(console: [ConsoleEntry] = [], network: [NetworkEntry] = [], breadcrumbs: [Breadcrumb] = []) {
        self.console = console
        self.network = network
        self.breadcrumbs = breadcrumbs
    }
}
