import Foundation

package protocol RetentionServicing: Sendable {
    func pendingSurvey() async throws -> RetentionSurvey?
    func openSurvey(id: String) async throws -> RetentionSurvey
    func answerSurvey(id: String, reason: String, text: String?) async throws -> SurveyAnswerResponse
    func sendOfferEvent(impressionId: String, type: OfferEventType) async throws
}

package struct RetentionService: RetentionServicing {
    private let client: AuthorizedRequesting

    package init(client: AuthorizedRequesting) {
        self.client = client
    }

    package func pendingSurvey() async throws -> RetentionSurvey? {
        let response: PendingSurveyResponse = try await client.get("surveys/pending")
        return response.survey
    }

    package func openSurvey(id: String) async throws -> RetentionSurvey {
        try await client.send(.post, "surveys/\(id)/open", body: EmptyBody())
    }

    package func answerSurvey(id: String, reason: String, text: String?) async throws -> SurveyAnswerResponse {
        let trimmed = text?.trimmingCharacters(in: .whitespacesAndNewlines)
        return try await client.send(.post, "surveys/\(id)/answer", body: SurveyAnswerRequest(
            reason: reason,
            text: trimmed?.isEmpty == false ? trimmed : nil
        ))
    }

    package func sendOfferEvent(impressionId: String, type: OfferEventType) async throws {
        let _: OKResponse = try await client.send(.post, "offers/\(impressionId)/event", body: OfferEventRequest(type: type))
    }
}

package final class OfferTracker: Sendable {
    private static let dismissedKey = "dismissedOffers"

    private let service: RetentionServicing
    private let store: IdentityStore
    private let sent = Locked<Set<String>>([])

    package init(service: RetentionServicing, store: IdentityStore) {
        self.service = service
        self.store = store
    }

    package func isDismissed(_ offer: FeedDeskOffer) -> Bool {
        dismissedIds.contains(offer.impressionId)
    }

    @discardableResult
    package func record(_ type: OfferEventType, for offer: FeedDeskOffer) async -> Bool {
        let key = "\(offer.impressionId):\(type.rawValue)"
        let isRepeatable = type == .tapped
        let shouldSend = sent.withLock { sent -> Bool in
            if !isRepeatable, sent.contains(key) { return false }
            sent.insert(key)
            return true
        }
        guard shouldSend else { return false }
        if type == .dismissed {
            var ids = dismissedIds
            ids.insert(offer.impressionId)
            store.setCachedValue(Array(ids).sorted(), forKey: Self.dismissedKey)
        }
        do {
            try await service.sendOfferEvent(impressionId: offer.impressionId, type: type)
            return true
        } catch {
            if !isRepeatable {
                _ = sent.withLock { $0.remove(key) }
            }
            return false
        }
    }

    private var dismissedIds: Set<String> {
        Set(store.cachedValue([String].self, forKey: Self.dismissedKey) ?? [])
    }
}

package enum SurveyStep: Sendable, Equatable {
    case offer(FeedDeskOffer)
    case bugReport
    case featureRequest
    case thanks

    package init(response: SurveyAnswerResponse) {
        switch response.next {
        case .offer:
            self = response.offer.map(SurveyStep.offer) ?? .thanks
        case .bugReport:
            self = .bugReport
        case .featureRequest:
            self = .featureRequest
        case .thanks:
            self = .thanks
        }
    }
}
