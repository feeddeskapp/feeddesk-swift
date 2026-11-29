import Foundation

public enum FeedDeskDestination: Sendable, Equatable {
    case home
    case tab(FeedDeskTab)
    case boardItem(String)
    case feedbackItem(String)
    case chat
    case survey(String?)
    case offer(String?)
}

public struct FeedDeskDeepLink: Sendable, Equatable {
    public static let scheme = "feeddesk"

    public let type: String
    public let id: String?

    public init(type: String, id: String?) {
        self.type = type.lowercased()
        self.id = id.flatMap { $0.isEmpty ? nil : $0 }
    }

    public init?(url: URL) {
        guard url.scheme?.lowercased() == Self.scheme else { return nil }
        var parts = url.pathComponents.filter { $0 != "/" && !$0.isEmpty }
        if let host = url.host, !host.isEmpty {
            parts.insert(host, at: 0)
        }
        guard let type = parts.first else { return nil }
        self.init(type: type, id: parts.dropFirst().first)
    }

    public var url: URL? {
        URL(string: id.map { "\(Self.scheme)://\(type)/\($0)" } ?? "\(Self.scheme)://\(type)")
    }

    public var destination: FeedDeskDestination {
        switch type {
        case "chat", "conversation":
            return .chat
        case "feedback":
            return id.map(FeedDeskDestination.feedbackItem) ?? .tab(.feedback)
        case "board":
            return id.map(FeedDeskDestination.boardItem) ?? .tab(.board)
        case "survey":
            return .survey(id)
        case "offer":
            return .offer(id)
        case "roadmap":
            return .tab(.roadmap)
        case "changelog":
            return .tab(.changelog)
        default:
            return .home
        }
    }
}

public struct FeedDeskNotificationPayload: Sendable, Equatable {
    public static let rootKey = "feeddesk"

    public let type: String
    public let id: String?
    public let messageId: String?
    public let deepLink: FeedDeskDeepLink?
    public let offer: FeedDeskOffer?

    public init(type: String, id: String?, messageId: String?, deepLink: FeedDeskDeepLink?, offer: FeedDeskOffer? = nil) {
        self.type = type
        self.id = id
        self.messageId = messageId
        self.deepLink = deepLink
        self.offer = offer
    }

    public init?(userInfo: [AnyHashable: Any]) {
        guard let raw = userInfo[Self.rootKey], let fields = Self.dictionary(from: raw) else { return nil }
        let link = Self.string(fields["deepLink"]).flatMap(URL.init(string:)).flatMap(FeedDeskDeepLink.init(url:))
        guard let type = Self.string(fields["type"]) ?? link?.type else { return nil }
        self.init(
            type: type.lowercased(),
            id: Self.string(fields["id"]) ?? link?.id,
            messageId: Self.string(fields["messageId"]),
            deepLink: link,
            offer: Self.offer(from: fields)
        )
    }

    public var destination: FeedDeskDestination {
        (deepLink ?? FeedDeskDeepLink(type: type, id: id)).destination
    }

    private static func dictionary(from raw: Any) -> [String: Any]? {
        if let dictionary = raw as? [String: Any] {
            return dictionary
        }
        if let dictionary = raw as? [AnyHashable: Any] {
            return Dictionary(uniqueKeysWithValues: dictionary.compactMap { key, value in
                (key as? String).map { ($0, value) }
            })
        }
        let data: Data?
        if let text = raw as? String {
            data = Data(text.utf8)
        } else {
            data = raw as? Data
        }
        guard let data, let object = try? JSONSerialization.jsonObject(with: data) else { return nil }
        return object as? [String: Any]
    }

    private static func offer(from fields: [String: Any]) -> FeedDeskOffer? {
        guard let offeringId = string(fields["offeringId"]), let impressionId = string(fields["impressionId"]) else { return nil }
        return FeedDeskOffer(
            offerId: string(fields["offerId"]) ?? "",
            offeringId: offeringId,
            title: string(fields["title"]) ?? "",
            message: string(fields["message"]) ?? "",
            impressionId: impressionId,
            purchaseMode: FeedDeskOfferPurchaseMode(serverValue: string(fields["purchaseMode"])),
            packageId: string(fields["packageId"])
        )
    }

    private static func string(_ value: Any?) -> String? {
        switch value {
        case let text as String:
            return text.isEmpty ? nil : text
        case let number as NSNumber:
            return number.stringValue
        default:
            return nil
        }
    }
}

package enum PushTokenFormatter {
    package static func hex(_ token: Data) -> String {
        token.map { String(format: "%02x", $0) }.joined()
    }
}
