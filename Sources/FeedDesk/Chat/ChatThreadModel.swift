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

    @Published private(set) var timeline = ChatTimeline()
    @Published private(set) var attachments: [ComposerAttachment] = []
    @Published private(set) var isLoadingInitial = false
    @Published private(set) var isLoadingOlder = false
    @Published private(set) var loadFailed = false
    @Published private(set) var attachmentFailed = false
    @Published private(set) var isHandingOff = false
    @Published private(set) var handoffFailed = false
    @Published private(set) var handedOffConversationId: String?
    @Published var draft = "" {
        didSet {
            guard draft != oldValue, !draft.isEmpty else { return }
            hub.sendTyping()
        }
    }

    private let hub: ChatHub
    private let service: ChatServicing
    private let captureScreenshot: () -> UIImage?
    private let sendMessage: (String, [String]) async throws -> ChatMessage
    private let onRead: () -> Void
    private var hasLoaded = false
    private var pendingUploads: [String: (body: String, uploads: [AttachmentUpload])] = [:]

    init(
        hub: ChatHub,
        service: ChatServicing,
        captureScreenshot: @escaping () -> UIImage?,
        sendMessage: @escaping (String, [String]) async throws -> ChatMessage,
        onRead: @escaping () -> Void
    ) {
        self.hub = hub
        self.service = service
        self.captureScreenshot = captureScreenshot
        self.sendMessage = sendMessage
        self.onRead = onRead
    }

    var canSend: Bool {
        !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !attachments.isEmpty
    }

    var canAddAttachment: Bool {
        attachments.count < Self.maxAttachments
    }

    func canTalkToHuman(aiEnabled: Bool) -> Bool {
        guard aiEnabled, timeline.currentConversationNeedsHandoff else { return false }
        return handedOffConversationId != timeline.currentConversationId
    }

    func talkToHuman() {
        guard !isHandingOff else { return }
        let conversationId = timeline.currentConversationId
        isHandingOff = true
        handoffFailed = false
        let service = self.service
        Task {
            do {
                _ = try await service.handoff()
                handedOffConversationId = conversationId
            } catch {
                handoffFailed = true
            }
            isHandingOff = false
        }
    }

    func appear() {
        hub.activate(self)
        onRead()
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
        isLoadingInitial = timeline.messages.isEmpty
        loadFailed = false
        do {
            let page = try await service.messages(before: nil, limit: Self.pageSize)
            timeline.replace(with: page)
            markReadIfNeeded(serverUnread: page.unread)
        } catch {
            loadFailed = timeline.messages.isEmpty
        }
        isLoadingInitial = false
    }

    func loadOlder() {
        guard timeline.hasMoreBefore, !isLoadingOlder, let before = timeline.nextBefore else { return }
        isLoadingOlder = true
        Task {
            if let page = try? await service.messages(before: before, limit: Self.pageSize) {
                timeline.prepend(page)
            }
            isLoadingOlder = false
        }
    }

    func resync() {
        guard hasLoaded else { return }
        Task {
            if let page = try? await service.messages(before: nil, limit: Self.pageSize) {
                timeline.merge(page.items)
                markReadIfNeeded(serverUnread: page.unread)
            }
        }
    }

    func receive(_ message: ChatMessage) {
        timeline.insert(message)
        if message.isIncoming {
            markReadIfNeeded()
        }
    }

    func applyRead(upTo readAt: String) {
        timeline.markRead(upTo: readAt)
    }

    func addScreenshot() {
        guard canAddAttachment else { return }
        guard let screenshot = captureScreenshot() else {
            attachmentFailed = true
            return
        }
        attachmentFailed = false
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
        Task {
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
                let message = try await sendMessage(payload.body, attachmentIds)
                pendingUploads[pendingId] = nil
                timeline.confirmPending(id: pendingId, with: message)
                hub.requestRealtime()
            } catch {
                timeline.failPending(id: pendingId)
            }
        }
    }

    private func markReadIfNeeded(serverUnread: Int = 0) {
        let hasUnreadTeamMessage = timeline.messages.contains { $0.isIncoming && $0.readAt == nil }
        guard hasUnreadTeamMessage || serverUnread > 0 || hub.unread > 0 else { return }
        hub.markRead()
        onRead()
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
