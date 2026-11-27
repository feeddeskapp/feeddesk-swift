import Foundation

package protocol ChatServicing: Sendable {
    func status() async throws -> ChatStatus
    func conversations() async throws -> [ConversationSummary]
    func messages(conversationId: String, before: String?, limit: Int) async throws -> MessagePage
    func start(message: String, attachmentIds: [String], context: FeedbackContext?) async throws -> StartConversationResponse
    func send(conversationId: String, body: String?, attachmentIds: [String]) async throws -> ChatMessage
    func markRead(conversationId: String) async throws
    func upload(_ upload: AttachmentUpload) async throws -> AttachmentResponse
}

package struct ChatService: ChatServicing {
    private let client: AuthorizedRequesting

    package init(client: AuthorizedRequesting) {
        self.client = client
    }

    package func status() async throws -> ChatStatus {
        try await client.get("chat/status")
    }

    package func conversations() async throws -> [ConversationSummary] {
        let list: ConversationList = try await client.get("conversations")
        return list.items
    }

    package func messages(conversationId: String, before: String?, limit: Int) async throws -> MessagePage {
        try await client.get("conversations/\(conversationId)/messages", query: [
            URLQueryItem(name: "before", value: before),
            URLQueryItem(name: "limit", value: String(limit))
        ])
    }

    package func start(message: String, attachmentIds: [String], context: FeedbackContext?) async throws -> StartConversationResponse {
        try await client.send(.post, "conversations", body: StartConversationRequest(
            message: message,
            subject: nil,
            attachmentIds: attachmentIds.isEmpty ? nil : attachmentIds,
            context: context
        ))
    }

    package func send(conversationId: String, body: String?, attachmentIds: [String]) async throws -> ChatMessage {
        try await client.send(.post, "conversations/\(conversationId)/messages", body: SendMessageRequest(
            body: body?.isEmpty == true ? nil : body,
            attachmentIds: attachmentIds.isEmpty ? nil : attachmentIds
        ))
    }

    package func markRead(conversationId: String) async throws {
        let _: OKResponse = try await client.send(.post, "conversations/\(conversationId)/read", body: EmptyBody())
    }

    package func upload(_ upload: AttachmentUpload) async throws -> AttachmentResponse {
        try await client.upload(upload)
    }
}
