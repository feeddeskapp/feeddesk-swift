#if canImport(UIKit)
import FeedDeskCore
import SwiftUI

@MainActor
final class SurveyModel: ObservableObject {
    enum Phase: Equatable {
        case loading
        case choosing
        case submitting
        case step(SurveyStep)
        case failed(FeedDeskError?)
    }

    @Published private(set) var phase: Phase
    @Published private(set) var reasons: [String]
    @Published var selectedReason: String?
    @Published var text = ""
    @Published var featureText = ""
    @Published private(set) var isSendingFeature = false
    @Published private(set) var featureFailed = false
    @Published private(set) var answerFailed = false

    let surveyId: String
    private let service: RetentionServicing
    private let submitFeature: (String) async throws -> Void
    private var didOpen = false

    init(survey: RetentionSurvey, service: RetentionServicing, submitFeature: @escaping (String) async throws -> Void) {
        surveyId = survey.id
        reasons = survey.reasons.isEmpty ? RetentionSurvey.defaultReasons : survey.reasons
        phase = .choosing
        self.service = service
        self.submitFeature = submitFeature
    }

    init(surveyId: String, service: RetentionServicing, submitFeature: @escaping (String) async throws -> Void) {
        self.surveyId = surveyId
        reasons = RetentionSurvey.defaultReasons
        phase = .loading
        self.service = service
        self.submitFeature = submitFeature
    }

    func open() async {
        guard !didOpen else { return }
        didOpen = true
        do {
            let survey = try await service.openSurvey(id: surveyId)
            if !survey.reasons.isEmpty {
                reasons = survey.reasons
            }
            if phase == .loading {
                phase = .choosing
            }
        } catch {
            if phase == .loading {
                phase = .failed(error as? FeedDeskError)
            }
            didOpen = false
        }
    }

    func retryOpen() {
        phase = .loading
        Task { await open() }
    }

    func submit() async {
        guard let reason = selectedReason, phase == .choosing else { return }
        phase = .submitting
        answerFailed = false
        do {
            let response = try await service.answerSurvey(id: surveyId, reason: reason, text: text)
            phase = .step(SurveyStep(response: response))
        } catch {
            answerFailed = true
            phase = .choosing
        }
    }

    func sendFeature() async {
        let trimmed = featureText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !isSendingFeature else { return }
        isSendingFeature = true
        featureFailed = false
        do {
            try await submitFeature(trimmed)
            phase = .step(.thanks)
        } catch {
            featureFailed = true
        }
        isSendingFeature = false
    }

    func finish() {
        phase = .step(.thanks)
    }
}
#endif
