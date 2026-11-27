import Foundation

public struct FeedDeskOffer: Codable, Sendable, Equatable, Identifiable {
    public var offerId: String
    public var offeringId: String
    public var title: String
    public var message: String
    public var impressionId: String

    public var id: String { impressionId }

    public init(offerId: String, offeringId: String, title: String, message: String, impressionId: String) {
        self.offerId = offerId
        self.offeringId = offeringId
        self.title = title
        self.message = message
        self.impressionId = impressionId
    }

    package init?(payload: FeedDeskValue?) {
        guard case .object(let object)? = payload,
              case .string(let offeringId)? = object["offeringId"],
              case .string(let impressionId)? = object["impressionId"]
        else { return nil }
        func text(_ key: String) -> String {
            if case .string(let value)? = object[key] { return value }
            return ""
        }
        self.init(offerId: text("offerId"), offeringId: offeringId, title: text("title"), message: text("message"), impressionId: impressionId)
    }
}

public enum FeedDeskOfferOutcome: String, Sendable, Equatable {
    case purchased
    case cancelled
    case unavailable
}

package enum OfferEventType: String, Codable, Sendable {
    case shown
    case tapped
    case dismissed
    case purchased
}

package struct OfferEventRequest: Codable, Sendable, Equatable {
    package var type: OfferEventType
}

package struct RetentionSurvey: Codable, Sendable, Equatable, Identifiable {
    package static let defaultReasons = ["too_expensive", "not_using", "missing_feature", "technical_issue", "other"]

    package var id: String
    package var reasons: [String]
    package var sentAt: String?

    package init(id: String, reasons: [String] = RetentionSurvey.defaultReasons, sentAt: String? = nil) {
        self.id = id
        self.reasons = reasons
        self.sentAt = sentAt
    }
}

package struct PendingSurveyResponse: Codable, Sendable, Equatable {
    package var survey: RetentionSurvey?
}

package struct SurveyAnswerRequest: Codable, Sendable, Equatable {
    package var reason: String
    package var text: String?
}

package enum SurveyNext: String, Codable, Sendable {
    case offer
    case bugReport = "bug_report"
    case featureRequest = "feature_request"
    case thanks
}

package struct SurveyAnswerResponse: Decodable, Sendable, Equatable {
    package var next: SurveyNext
    package var offer: FeedDeskOffer?
    package var feedbackId: String?

    private enum CodingKeys: String, CodingKey {
        case next, offer, feedbackId
    }

    package init(next: SurveyNext, offer: FeedDeskOffer? = nil, feedbackId: String? = nil) {
        self.next = next
        self.offer = offer
        self.feedbackId = feedbackId
    }

    package init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let raw = try container.decodeIfPresent(String.self, forKey: .next) ?? SurveyNext.thanks.rawValue
        next = SurveyNext(rawValue: raw) ?? .thanks
        offer = try? container.decodeIfPresent(FeedDeskOffer.self, forKey: .offer)
        feedbackId = try container.decodeIfPresent(String.self, forKey: .feedbackId)
    }
}

package struct MyFeedbackItem: Codable, Sendable, Equatable, Identifiable {
    package var id: String
    package var number: Int?
    package var type: String?
    package var status: String
    package var title: String?
    package var preview: String?
    package var createdAt: String?
    package var replyCount: Int?
}

package struct MyFeedbackPage: Codable, Sendable, Equatable {
    package var items: [MyFeedbackItem]
}

package struct MyFeedbackDetail: Decodable, Sendable, Equatable {
    package var id: String
    package var number: Int?
    package var type: String?
    package var status: String
    package var title: String?
    package var message: String?
    package var createdAt: String?
    package var roadmapItem: RoadmapReference?
    package var comments: [BoardComment]

    private enum CodingKeys: String, CodingKey {
        case id, number, type, status, title, message, createdAt, roadmapItem, comments
    }

    package init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        number = try container.decodeIfPresent(Int.self, forKey: .number)
        type = try container.decodeIfPresent(String.self, forKey: .type)
        status = try container.decodeIfPresent(String.self, forKey: .status) ?? "new"
        title = try container.decodeIfPresent(String.self, forKey: .title)
        message = try container.decodeIfPresent(String.self, forKey: .message)
        createdAt = try container.decodeIfPresent(String.self, forKey: .createdAt)
        roadmapItem = try? container.decodeIfPresent(RoadmapReference.self, forKey: .roadmapItem)
        comments = try container.decodeIfPresent([BoardComment].self, forKey: .comments) ?? []
    }
}
