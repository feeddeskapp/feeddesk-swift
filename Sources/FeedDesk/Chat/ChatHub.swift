#if canImport(UIKit)
import FeedDeskCore
import SwiftUI

@MainActor
protocol ChatThreadReceiving: AnyObject {
    var conversationId: String? { get }
    func receive(_ message: ChatMessage)
    func applyRead(upTo readAt: String)
    func applyStatus(_ status: String)
    func resync()
}

@MainActor
final class ChatHub: ObservableObject {
    static let typingDuration: UInt64 = 4_000_000_000

    @Published private(set) var conversations: [ConversationSummary] = []
    @Published private(set) var status: ChatStatus?
    @Published private(set) var typing: [String: String] = [:]
    @Published private(set) var isConnected = false
    @Published private(set) var hasLoadedConversations = false

    var onTeamMessage: ((String) -> Void)?

    private let engine: FeedDeskEngine
    private var typingTasks: [String: Task<Void, Never>] = [:]
    private weak var activeThread: ChatThreadReceiving?
    private var wantsRealtime = false
    private var isInForeground = true

    init(engine: FeedDeskEngine) {
        self.engine = engine
        let (stream, continuation) = AsyncStream<ChatRealtimeEvent>.makeStream()
        engine.realtime.observe { event in
            continuation.yield(event)
        }
        Task { [weak self] in
            for await event in stream {
                self?.handle(event)
            }
        }
    }

    var unreadTotal: Int {
        conversations.reduce(0) { $0 + max(0, $1.unread) }
    }

    func conversation(id: String) -> ConversationSummary? {
        conversations.first(where: { $0.id == id })
    }

    func refresh() async {
        let chat = engine.chat
        async let statusResult = try? chat.status()
        async let listResult = try? chat.conversations()
        if let value = await statusResult {
            status = value
        }
        if let list = await listResult {
            conversations = Self.sorted(list)
            hasLoadedConversations = true
            if !list.isEmpty {
                requestRealtime()
            }
        }
    }

    func clear() {
        conversations = []
        typing = [:]
        hasLoadedConversations = false
    }

    func refreshStatus() async {
        if let value = try? await engine.chat.status() {
            status = value
        }
    }

    func requestRealtime() {
        wantsRealtime = true
        guard isInForeground else { return }
        let realtime = engine.realtime
        Task { await realtime.start() }
    }

    func reconnect() {
        guard wantsRealtime, isInForeground else { return }
        let realtime = engine.realtime
        Task {
            await realtime.stop()
            await realtime.start()
        }
    }

    func applicationDidEnterBackground() {
        isInForeground = false
        let realtime = engine.realtime
        Task { await realtime.stop() }
    }

    func applicationWillEnterForeground() {
        isInForeground = true
        if wantsRealtime {
            requestRealtime()
        }
    }

    func activate(_ thread: ChatThreadReceiving) {
        activeThread = thread
        requestRealtime()
    }

    func deactivate(_ thread: ChatThreadReceiving) {
        if activeThread === thread {
            activeThread = nil
        }
    }

    func sendTyping(conversationId: String) {
        let realtime = engine.realtime
        Task { await realtime.sendTyping(conversationId: conversationId) }
    }

    func markRead(conversationId: String) {
        updateConversation(id: conversationId) { $0.unread = 0 }
        let chat = engine.chat
        Task { try? await chat.markRead(conversationId: conversationId) }
    }

    func didStart(conversation: ConversationReference, message: ChatMessage) {
        let summary = ConversationSummary(
            id: conversation.id,
            status: conversation.status ?? "open",
            subject: conversation.subject,
            lastMessageAt: message.createdAt,
            lastMessagePreview: message.body,
            unread: 0,
            createdAt: message.createdAt
        )
        conversations.removeAll { $0.id == summary.id }
        conversations.insert(summary, at: 0)
        requestRealtime()
    }

    func didSend(_ message: ChatMessage) {
        updateConversation(id: message.conversationId) { summary in
            summary.lastMessageAt = message.createdAt
            summary.lastMessagePreview = message.body ?? summary.lastMessagePreview
            summary.status = "open"
        }
    }

    private func handle(_ event: ChatRealtimeEvent) {
        switch event {
        case .connected:
            isConnected = true
            activeThread?.resync()
            Task { await refresh() }
        case .disconnected:
            isConnected = false
        case .ready(_, let teamOnline):
            if let teamOnline {
                status = ChatStatus(enabled: status?.enabled ?? true, online: teamOnline)
            }
        case .message(let conversationId, let message):
            receive(message, in: conversationId)
        case .conversation(let id, let status, let unread):
            guard conversation(id: id) != nil else {
                Task { await refresh() }
                return
            }
            let isActive = activeThread?.conversationId == id
            updateConversation(id: id) { summary in
                if let status { summary.status = status }
                if let unread { summary.unread = isActive ? 0 : unread }
            }
            if let status, isActive {
                activeThread?.applyStatus(status)
            }
        case .typing(let conversationId, let name):
            showTyping(conversationId: conversationId, name: name ?? "")
        case .read(let conversationId, let readAt):
            if activeThread?.conversationId == conversationId {
                activeThread?.applyRead(upTo: readAt)
            }
        }
    }

    private func receive(_ message: ChatMessage, in conversationId: String) {
        let isActive = activeThread?.conversationId == conversationId
        if isActive {
            activeThread?.receive(message)
        }
        if message.sender != .endUser {
            clearTyping(conversationId: conversationId)
        }
        guard conversation(id: conversationId) != nil else {
            Task { await refresh() }
            if message.sender == .team, !isActive { onTeamMessage?(conversationId) }
            return
        }
        updateConversation(id: conversationId) { summary in
            summary.lastMessageAt = message.createdAt
            summary.lastMessagePreview = message.body ?? summary.lastMessagePreview
            if message.sender == .team, !isActive {
                summary.unread += 1
            }
        }
        if message.sender == .team, !isActive {
            onTeamMessage?(conversationId)
        }
    }

    private func showTyping(conversationId: String, name: String) {
        typing[conversationId] = name
        typingTasks[conversationId]?.cancel()
        typingTasks[conversationId] = Task { [weak self] in
            try? await Task.sleep(nanoseconds: Self.typingDuration)
            guard !Task.isCancelled else { return }
            self?.clearTyping(conversationId: conversationId)
        }
    }

    private func clearTyping(conversationId: String) {
        typingTasks[conversationId]?.cancel()
        typingTasks[conversationId] = nil
        typing[conversationId] = nil
    }

    private func updateConversation(id: String, _ change: (inout ConversationSummary) -> Void) {
        guard let index = conversations.firstIndex(where: { $0.id == id }) else { return }
        change(&conversations[index])
        conversations = Self.sorted(conversations)
    }

    private static func sorted(_ list: [ConversationSummary]) -> [ConversationSummary] {
        list.sorted { ($0.lastMessageAt ?? $0.createdAt ?? "") > ($1.lastMessageAt ?? $1.createdAt ?? "") }
    }
}
#endif
