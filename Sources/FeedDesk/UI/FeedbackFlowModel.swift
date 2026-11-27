#if canImport(UIKit)
import FeedDeskCore
import SwiftUI
import UIKit

@MainActor
final class FeedbackFlowModel: ObservableObject {
    enum Failure: Equatable {
        case offline
        case unavailable
        case generic
    }

    enum Step: Equatable {
        case home
        case form(FeedbackType)
        case success
        case failure(Failure)
    }

    @Published var step: Step
    @Published var title = ""
    @Published var message = "" {
        didSet {
            if showsMessageError, !message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                showsMessageError = false
            }
        }
    }
    @Published var email = ""
    @Published var rating = 0
    @Published var attachScreenshot = false
    @Published private(set) var screenshot: UIImage?
    @Published private(set) var annotations: [AnnotationShape] = []
    @Published var isAnnotating = false
    @Published private(set) var isSending = false
    @Published private(set) var showsMessageError = false

    let originalScreenshot: UIImage?
    let asksForEmail: Bool
    private(set) var pixelatedScreenshot: UIImage?
    private var currentType: FeedbackType
    private let engine: FeedDeskEngine
    private let device: DeviceSnapshot
    private let screen: String?

    init(
        engine: FeedDeskEngine,
        initialType: FeedbackType?,
        screenshot: UIImage?,
        device: DeviceSnapshot,
        screen: String?,
        asksForEmail: Bool
    ) {
        self.engine = engine
        self.originalScreenshot = screenshot
        self.screenshot = screenshot
        self.device = device
        self.screen = screen
        self.asksForEmail = asksForEmail
        self.currentType = initialType ?? .bug
        self.step = initialType.map(Step.form) ?? .home
        self.attachScreenshot = initialType == .bug && screenshot != nil
    }

    var canGoBack: Bool {
        if case .form = step { return true }
        return false
    }

    func choose(_ type: FeedbackType) {
        currentType = type
        attachScreenshot = type == .bug && screenshot != nil
        showsMessageError = false
        step = .form(type)
    }

    func backToHome() {
        step = .home
    }

    func retry() {
        step = .form(currentType)
    }

    func removeScreenshot() {
        attachScreenshot = false
    }

    func addScreenshot() {
        attachScreenshot = screenshot != nil
    }

    func beginAnnotating() {
        guard let originalScreenshot else { return }
        if pixelatedScreenshot == nil {
            pixelatedScreenshot = AnnotationRenderer.pixelated(originalScreenshot)
        }
        isAnnotating = true
    }

    func applyAnnotations(_ shapes: [AnnotationShape]) {
        guard let originalScreenshot else { return }
        annotations = shapes
        screenshot = shapes.isEmpty
            ? originalScreenshot
            : AnnotationRenderer.render(originalScreenshot, pixelated: pixelatedScreenshot, shapes: shapes)
        attachScreenshot = true
        isAnnotating = false
    }

    func send() {
        guard !isSending else { return }
        let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            showsMessageError = true
            return
        }
        showsMessageError = false
        isSending = true
        let draft = makeDraft(message: trimmed)
        let engine = self.engine
        Task {
            do {
                try await engine.submit(draft)
                step = .success
            } catch let error as FeedDeskError {
                step = .failure(Self.failure(for: error))
            } catch {
                step = .failure(.generic)
            }
            isSending = false
        }
    }

    private func makeDraft(message: String) -> FeedbackDraft {
        let upload = attachScreenshot
            ? screenshot?.jpegData(compressionQuality: 0.8).map {
                AttachmentUpload(data: $0, mimeType: "image/jpeg", fileName: "screenshot.jpg", kind: "screenshot")
            }
            : nil
        return FeedbackDraft(
            type: currentType,
            message: message,
            title: currentType == .general ? nil : title,
            rating: currentType == .general && rating > 0 ? rating : nil,
            email: asksForEmail ? email : nil,
            screenshot: upload,
            device: device,
            screen: screen
        )
    }

    private static func failure(for error: FeedDeskError) -> Failure {
        switch error {
        case .offline: return .offline
        case .planLimitReached: return .unavailable
        default: return .generic
        }
    }
}
#endif
