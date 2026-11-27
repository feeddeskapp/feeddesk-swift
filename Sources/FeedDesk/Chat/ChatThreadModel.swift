#if canImport(UIKit)
import FeedDeskCore
import SwiftUI
import UIKit

struct ComposerAttachment: Identifiable, Equatable {
    let id = UUID()
    let preview: UIImage?
    let upload: AttachmentUpload
}

@MainActor
final class ChatThreadModel: ObservableObject, ChatThreadReceiving {
    static let pageSize = 30
    static let maxAttachments = 5
    static let maxFileBytes = 10 * 1024 * 1024

    @Published private(set) var conversationId: String?
    @Published private(set) var timeline = ChatTimeline()
    @Published private(set) var status: String?
    @Published private(set) var attachments: [ComposerAttachment] = []
    @Published private(set) var isLoadingInitial = false
    @Published private(set) var isLoadingOlder = false
    @Published private(set) var loadFailed = false
    @Published private(set) var attachmentFailed = false
    @Published private(set) var isStarting = false
    @Published var draft = "" {
        didSet {
            guard draft != oldValue, !draft.isEmpty, let conversationId else { return }
            hub.sendTyping(conversationId: conversationId)
        }
    }

    let screenshot: UIImage?
    private let hub: ChatHub
    private let service: ChatServicing
    private let contextProvider: () -> FeedbackContext
    private let onRead: (String) -> Void
    private var hasLoaded = false
    private var pendingUploads: [String: (body: String, uploads: [AttachmentUpload])] = [:]

    init(
        conversationId: String?,
        hub: ChatHub,
        service: ChatServicing,
        screenshot: UIImage?,
        contextProvider: @escaping () -> FeedbackContext,
        onRead: @escaping (String) -> Void
    ) {
        self.conversationId = conversationId
        self.hub = hub
        self.service = service
        self.screenshot = screenshot
        self.contextProvider = contextProvider
        self.onRead = onRead
        self.status = conversationId.flatMap { hub.conversation(id: $0)?.status }
    }

    var isClosed: Bool { status == "closed" }

    var typingName: String? {
        conversationId.flatMap { hub.typing[$0] }
    }

    var canSend: Bool {
        let hasText = !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        if conversationId == nil {
            return hasText && !isStarting
        }
        return hasText || !attachments.isEmpty
    }

    var canAddAttachment: Bool {
        attachments.count < Self.maxAttachments
    }

    func appear() {
        hub.activate(self)
        if let conversationId {
            onRead(conversationId)
        }
        guard !hasLoaded else {
            markReadIfNeeded()
            return
        }
        hasLoaded = true
        Task { await loadInitial() }
    }

    func disappear() {
        hub.deactivate(self)
    }

    func loadInitial() async {
        guard let conversationId else { return }
        isLoadingInitial = timeline.messages.isEmpty
        loadFailed = false
        do {
            let page = try await service.messages(conversationId: conversationId, before: nil, limit: Self.pageSize)
            timeline.replace(with: page)
            markReadIfNeeded()
        } catch {
            loadFailed = timeline.messages.isEmpty
        }
        isLoadingInitial = false
    }

    func loadOlder() {
        guard let conversationId, timeline.hasMoreBefore, !isLoadingOlder, let before = timeline.nextBefore else { return }
        isLoadingOlder = true
        Task {
            if let page = try? await service.messages(conversationId: conversationId, before: before, limit: Self.pageSize) {
                timeline.prepend(page)
            }
            isLoadingOlder = false
        }
    }

    func resync() {
        guard let conversationId, hasLoaded else { return }
        Task {
            if let page = try? await service.messages(conversationId: conversationId, before: nil, limit: Self.pageSize) {
                timeline.merge(page.items)
                markReadIfNeeded()
            }
        }
    }

    func receive(_ message: ChatMessage) {
        timeline.insert(message)
        switch message.systemEvent?.event {
        case "closed": status = "closed"
        case "reopened": status = "open"
        default: break
        }
        if message.sender == .team {
            markReadIfNeeded()
        }
    }

    func applyRead(upTo readAt: String) {
        timeline.markRead(upTo: readAt)
    }

    func applyStatus(_ status: String) {
        self.status = status
    }

    func addScreenshot() {
        guard let screenshot, canAddAttachment else { return }
        add(image: screenshot, kind: "screenshot", fileName: "screenshot.jpg")
    }

    func addImages(_ images: [UIImage]) {
        for image in images where canAddAttachment {
            add(image: image, kind: "image", fileName: "image.jpg")
        }
    }

    func addDocument(at url: URL) {
        guard canAddAttachment else { return }
        let scoped = url.startAccessingSecurityScopedResource()
        defer {
            if scoped { url.stopAccessingSecurityScopedResource() }
        }
        guard let data = try? Data(contentsOf: url), !data.isEmpty, data.count <= Self.maxFileBytes else {
            attachmentFailed = true
            return
        }
        attachmentFailed = false
        let upload = AttachmentUpload(data: data, mimeType: "application/pdf", fileName: url.lastPathComponent, kind: "file")
        attachments.append(ComposerAttachment(preview: nil, upload: upload))
    }

    func removeAttachment(_ attachment: ComposerAttachment) {
        attachments.removeAll { $0.id == attachment.id }
    }

    func send() {
        guard canSend else { return }
        let body = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        let uploads = attachments.map(\.upload)
        draft = ""
        attachments = []
        attachmentFailed = false
        let pending = PendingChatMessage(body: body, imageCount: uploads.count)
        timeline.addPending(pending)
        pendingUploads[pending.id] = (body, uploads)
        deliver(pendingId: pending.id)
    }

    func retry(_ pending: PendingChatMessage) {
        guard pendingUploads[pending.id] != nil else {
            timeline.removePending(id: pending.id)
            return
        }
        timeline.removePending(id: pending.id)
        var refreshed = pending
        refreshed.failed = false
        timeline.addPending(refreshed)
        deliver(pendingId: pending.id)
    }

    func discard(_ pending: PendingChatMessage) {
        pendingUploads[pending.id] = nil
        timeline.removePending(id: pending.id)
    }

    private func deliver(pendingId: String) {
        guard let payload = pendingUploads[pendingId] else { return }
        let service = self.service
        let context = conversationId == nil ? contextProvider() : nil
        let existingId = conversationId
        if existingId == nil {
            isStarting = true
        }
        Task {
            defer { isStarting = false }
            do {
                var attachmentIds: [String] = []
                for upload in payload.uploads {
                    do {
                        attachmentIds.append(try await service.upload(upload).id)
                    } catch {
                        attachmentFailed = true
                        throw error
                    }
                }
                let message: ChatMessage
                if let existingId {
                    message = try await service.send(conversationId: existingId, body: payload.body, attachmentIds: attachmentIds)
                    hub.didSend(message)
                } else {
                    let response = try await service.start(message: payload.body, attachmentIds: attachmentIds, context: context)
                    message = response.message
                    conversationId = response.conversation.id
                    status = response.conversation.status ?? "open"
                    hasLoaded = true
                    hub.didStart(conversation: response.conversation, message: message)
                    hub.activate(self)
                }
                if status == "closed" {
                    status = "open"
                }
                pendingUploads[pendingId] = nil
                timeline.confirmPending(id: pendingId, with: message)
            } catch {
                timeline.failPending(id: pendingId)
            }
        }
    }

    private func markReadIfNeeded() {
        guard let conversationId else { return }
        let hasUnreadTeamMessage = timeline.messages.contains { $0.sender == .team && $0.readAt == nil }
        let summaryUnread = hub.conversation(id: conversationId)?.unread ?? 0
        guard hasUnreadTeamMessage || summaryUnread > 0 else { return }
        hub.markRead(conversationId: conversationId)
        onRead(conversationId)
    }

    private func add(image: UIImage, kind: String, fileName: String) {
        guard let data = ImageCompressor.jpegData(from: image) else {
            attachmentFailed = true
            return
        }
        let upload = AttachmentUpload(data: data, mimeType: "image/jpeg", fileName: fileName, kind: kind)
        attachments.append(ComposerAttachment(preview: image, upload: upload))
    }
}

enum ImageCompressor {
    static let maxDimension: CGFloat = 2048

    static func jpegData(from image: UIImage, quality: CGFloat = 0.8) -> Data? {
        let size = image.size
        let longest = max(size.width, size.height)
        guard longest > maxDimension else {
            return image.jpegData(compressionQuality: quality)
        }
        let scale = maxDimension / longest
        let target = CGSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded())
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        let resized = UIGraphicsImageRenderer(size: target, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
        return resized.jpegData(compressionQuality: quality)
    }
}
#endif
