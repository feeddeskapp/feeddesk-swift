import Foundation

package struct InboxItem: Codable, Sendable, Equatable, Identifiable {
    package var id: String
    package var kind: String
    package var title: String
    package var body: String?
    package var deepLink: String?
    package var payload: FeedDeskValue?
    package var createdAt: String?

    package init(id: String, kind: String, title: String, body: String? = nil, deepLink: String? = nil, payload: FeedDeskValue? = nil, createdAt: String? = nil) {
        self.id = id
        self.kind = kind
        self.title = title
        self.body = body
        self.deepLink = deepLink
        self.payload = payload
        self.createdAt = createdAt
    }

    package var isChatReply: Bool { kind == "chat_reply" }

    package var link: FeedDeskDeepLink? {
        deepLink.flatMap(URL.init(string:)).flatMap(FeedDeskDeepLink.init(url:))
    }

    package var offer: FeedDeskOffer? {
        FeedDeskOffer(payload: payload)
    }
}

package struct InboxPage: Codable, Sendable, Equatable {
    package var items: [InboxItem]
}

package struct InboxSeenRequest: Codable, Sendable, Equatable {
    package var ids: [String]
}

package struct PushTokenRequest: Codable, Sendable, Equatable {
    package var token: String
    package var platform: String
    package var provider: String?
    package var sandbox: Bool?
    package var locale: String?
    package var timezone: String?
}

package struct PushTokenRemoval: Codable, Sendable, Equatable {
    package var token: String
}

package struct PreferencesRequest: Codable, Sendable, Equatable {
    package var marketingOptIn: Bool
}

package struct PreferencesResponse: Codable, Sendable, Equatable {
    package var marketingOptIn: Bool
    package var marketingOptInAt: String?
}
