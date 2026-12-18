import Foundation

package protocol RetentionServicing: Sendable {
    func pendingSurvey() async throws -> RetentionSurvey?
    func openSurvey(id: String) async throws -> RetentionSurvey
    func answerSurvey(id: String, reason: String, text: String?) async throws -> SurveyAnswerResponse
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
}

package enum SurveyStep: Sendable, Equatable {
    case bugReport
    case featureRequest
    case thanks

    package init(response: SurveyAnswerResponse) {
        switch response.next {
        case .bugReport:
            self = .bugReport
        case .featureRequest:
            self = .featureRequest
        case .thanks:
            self = .thanks
        }
    }
}
