import Foundation

package struct PendingChatMessage: Sendable, Equatable, Identifiable {
    package let id: String
    package var body: String
    package var imageCount: Int
    package var createdAt: Date
    package var failed: Bool

    package init(id: String = UUID().uuidString, body: String, imageCount: Int = 0, createdAt: Date = Date(), failed: Bool = false) {
        self.id = id
        self.body = body
        self.imageCount = imageCount
        self.createdAt = createdAt
        self.failed = failed
    }
}

package struct ChatTimeline: Sendable, Equatable {
    package private(set) var messages: [ChatMessage] = []
    package private(set) var pending: [PendingChatMessage] = []
    package private(set) var hasMoreBefore = false
    package private(set) var nextBefore: String?

    package init() {}

    package mutating func replace(with page: MessagePage) {
        messages = []
        merge(page.items)
        hasMoreBefore = page.hasMore
        nextBefore = page.nextBefore ?? (page.hasMore ? page.items.first?.id : nil)
    }

    package mutating func prepend(_ page: MessagePage) {
        merge(page.items)
        hasMoreBefore = page.hasMore
        nextBefore = page.nextBefore ?? (page.hasMore ? page.items.first?.id : nil)
    }

    @discardableResult
    package mutating func insert(_ message: ChatMessage) -> Bool {
        let isNew = !messages.contains(where: { $0.id == message.id })
        if isNew, message.sender == .endUser {
            resolvePending(matching: message)
        }
        merge([message])
        return isNew
    }

    package mutating func merge(_ incoming: [ChatMessage]) {
        guard !incoming.isEmpty else { return }
        var byId = Dictionary(messages.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for message in incoming {
            if var existing = byId[message.id] {
                existing.readAt = message.readAt ?? existing.readAt
                existing.body = message.body ?? existing.body
                existing.attachments = message.attachments.isEmpty ? existing.attachments : message.attachments
                existing.senderName = message.senderName ?? existing.senderName
                byId[message.id] = existing
            } else {
                byId[message.id] = message
            }
        }
        messages = byId.values.sorted { lhs, rhs in
            let left = lhs.createdDate
            let right = rhs.createdDate
            return left == right ? lhs.id < rhs.id : left < right
        }
    }

    package mutating func addPending(_ message: PendingChatMessage) {
        pending.append(message)
    }

    package mutating func confirmPending(id: String, with message: ChatMessage) {
        pending.removeAll { $0.id == id }
        merge([message])
    }

    package mutating func failPending(id: String) {
        guard let index = pending.firstIndex(where: { $0.id == id }) else { return }
        pending[index].failed = true
    }

    package mutating func removePending(id: String) {
        pending.removeAll { $0.id == id }
    }

    package mutating func markRead(upTo readAt: String) {
        guard let limit = Timestamp.date(from: readAt) else { return }
        for index in messages.indices where messages[index].sender == .endUser && messages[index].readAt == nil {
            if messages[index].createdDate <= limit {
                messages[index].readAt = readAt
            }
        }
    }

    package var lastReadOwnMessageId: String? {
        messages.last(where: { $0.sender == .endUser && $0.readAt != nil }).map(\.id)
    }

    package var conversationStartIds: Set<String> {
        var ids = Set<String>()
        for (previous, current) in zip(messages, messages.dropFirst())
        where !previous.conversationId.isEmpty && !current.conversationId.isEmpty && current.conversationId != previous.conversationId {
            ids.insert(current.id)
        }
        return ids
    }

    package var currentConversationNeedsHandoff: Bool {
        guard let conversationId = currentConversationId else { return false }
        let current = messages.filter { $0.conversationId == conversationId }
        return current.contains(where: \.isAI) && !current.contains(where: \.isAIHandoff)
    }

    package var currentConversationId: String? {
        messages.last(where: { !$0.conversationId.isEmpty })?.conversationId
    }

    package var lastMessageId: String? {
        messages.last?.id
    }

    package var isEmpty: Bool {
        messages.isEmpty && pending.isEmpty
    }

    private mutating func resolvePending(matching message: ChatMessage) {
        let body = (message.body ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard let index = pending.firstIndex(where: {
            !$0.failed && $0.body.trimmingCharacters(in: .whitespacesAndNewlines) == body && $0.imageCount == message.attachments.count
        }) else { return }
        pending.remove(at: index)
    }
}
