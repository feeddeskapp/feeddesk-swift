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

    enum Attachment {
        case screenshot(UIImage)
        case photo(UIImage)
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
    @Published private(set) var attachment: Attachment?
    @Published private(set) var attachmentError: String?
    @Published private(set) var annotations: [AnnotationShape] = []
    @Published var isAnnotating = false
    @Published private(set) var isSending = false
    @Published private(set) var showsMessageError = false

    private(set) var originalScreenshot: UIImage?
    let asksForEmail: Bool
    private(set) var pixelatedScreenshot: UIImage?
    private var currentType: FeedbackType
    private let engine: FeedDeskEngine
    private let captureScreenshot: () -> UIImage?
    private let device: DeviceSnapshot
    private let screen: String?

    init(
        engine: FeedDeskEngine,
        initialType: FeedbackType?,
        captureScreenshot: @escaping () -> UIImage?,
        device: DeviceSnapshot,
        screen: String?,
        asksForEmail: Bool
    ) {
        self.engine = engine
        self.captureScreenshot = captureScreenshot
        self.device = device
        self.screen = screen
        self.asksForEmail = asksForEmail
        self.currentType = initialType ?? .bug
        self.step = initialType.map(Step.form) ?? .home
    }

    var canGoBack: Bool {
        if case .form = step { return true }
        return false
    }

    func choose(_ type: FeedbackType) {
        currentType = type
        showsMessageError = false
        step = .form(type)
    }

    func backToHome() {
        step = .home
    }

    func retry() {
        step = .form(currentType)
    }

    func removeAttachment() {
        attachment = nil
        originalScreenshot = nil
        pixelatedScreenshot = nil
        annotations = []
    }

    func addScreenshot() {
        removeAttachment()
        guard let image = captureScreenshot() else {
            attachmentError = "screenshot.failed"
            return
        }
        attachmentError = nil
        originalScreenshot = image
        attachment = .screenshot(image)
    }

    func addPhotos(_ images: [UIImage]) {
        guard let image = images.first else {
            attachmentError = "chat.attachmentFailed"
            return
        }
        removeAttachment()
        attachmentError = nil
        attachment = .photo(image)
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
        attachment = .screenshot(
            shapes.isEmpty
                ? originalScreenshot
                : AnnotationRenderer.render(originalScreenshot, pixelated: pixelatedScreenshot, shapes: shapes)
        )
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
        FeedbackDraft(
            type: currentType,
            message: message,
            title: currentType == .general ? nil : title,
            rating: currentType == .general && rating > 0 ? rating : nil,
            email: asksForEmail ? email : nil,
            attachment: makeUpload(),
            device: device,
            screen: screen
        )
    }

    private func makeUpload() -> AttachmentUpload? {
        switch attachment {
        case .screenshot(let image):
            return image.jpegData(compressionQuality: 0.8).map {
                AttachmentUpload(data: $0, mimeType: "image/jpeg", fileName: "screenshot.jpg", kind: "screenshot")
            }
        case .photo(let image):
            return ImageCompressor.jpegData(from: image).map {
                AttachmentUpload(data: $0, mimeType: "image/jpeg", fileName: "image.jpg", kind: "image")
            }
        case nil:
            return nil
        }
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
