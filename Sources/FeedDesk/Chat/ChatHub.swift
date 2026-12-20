#if canImport(UIKit)
import FeedDeskCore
import SwiftUI

@MainActor
protocol ChatThreadReceiving: AnyObject {
    func receive(_ message: ChatMessage)
    func applyRead(upTo readAt: String)
    func resync()
}

struct ChatTypingIndicator: Equatable {
    let name: String
    let isAI: Bool
}

@MainActor
final class ChatHub: ObservableObject {
    static let typingDuration: UInt64 = 4_000_000_000

    @Published private(set) var unread = 0
    @Published private(set) var status: ChatStatus?
    @Published private(set) var typing: ChatTypingIndicator?
    @Published private(set) var isConnected = false

    var onTeamMessage: (() -> Void)?

    private let engine: FeedDeskEngine
    private var typingTask: Task<Void, Never>?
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

    var isThreadActive: Bool { activeThread != nil }

    func refresh() async {
        let chat = engine.chat
        async let statusResult = try? chat.status()
        async let pageResult = try? chat.messages(before: nil, limit: 1)
        if let value = await statusResult {
            status = value
        }
        if let page = await pageResult {
            apply(unread: page.unread)
            if !page.items.isEmpty {
                requestRealtime()
            }
        }
    }

    func clear() {
        unread = 0
        clearTyping()
    }

    func apply(unread value: Int) {
        unread = isThreadActive ? 0 : max(0, value)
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

    func sendTyping() {
        let realtime = engine.realtime
        Task { await realtime.sendTyping() }
    }

    func markRead() {
        unread = 0
        let chat = engine.chat
        Task { try? await chat.markRead() }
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
                status = ChatStatus(enabled: status?.enabled ?? true, online: teamOnline, ai: status?.ai)
            }
        case .message(_, let message):
            receive(message)
        case .conversation(_, _, let unread):
            if unread != nil, !isThreadActive {
                Task { await refresh() }
            }
        case .typing(_, let name, let from):
            showTyping(name: name, isAI: from == .ai)
        case .read(_, let readAt):
            activeThread?.applyRead(upTo: readAt)
        }
    }

    private func receive(_ message: ChatMessage) {
        activeThread?.receive(message)
        if message.sender != .endUser {
            clearTyping()
        }
        guard message.isIncoming, !isThreadActive else { return }
        unread += 1
        onTeamMessage?()
    }

    private func showTyping(name: String?, isAI: Bool) {
        let resolved = name ?? (isAI ? status?.ai?.personaName : nil) ?? ""
        typing = ChatTypingIndicator(name: resolved, isAI: isAI)
        typingTask?.cancel()
        typingTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: Self.typingDuration)
            guard !Task.isCancelled else { return }
            self?.clearTyping()
        }
    }

    private func clearTyping() {
        typingTask?.cancel()
        typingTask = nil
        typing = nil
    }
}
#endif
