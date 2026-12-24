import Foundation

package protocol ChatServicing: Sendable {
    func status() async throws -> ChatStatus
    func messages(before: String?, limit: Int) async throws -> MessagePage
    func send(body: String?, attachmentIds: [String], context: FeedbackContext?, logs: FeedbackLogs?) async throws -> ChatMessage
    func markRead() async throws
    func handoff() async throws -> ChatHandoffResponse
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

    package func messages(before: String?, limit: Int) async throws -> MessagePage {
        try await client.get("chat/messages", query: [
            URLQueryItem(name: "before", value: before),
            URLQueryItem(name: "limit", value: String(limit))
        ])
    }

    package func send(body: String?, attachmentIds: [String], context: FeedbackContext?, logs: FeedbackLogs?) async throws -> ChatMessage {
        try await client.send(.post, "chat/messages", body: SendMessageRequest(
            body: body?.isEmpty == true ? nil : body,
            attachmentIds: attachmentIds.isEmpty ? nil : attachmentIds,
            context: context,
            logs: logs
        ))
    }

    package func markRead() async throws {
        let _: OKResponse = try await client.send(.post, "chat/read", body: EmptyBody())
    }

    package func handoff() async throws -> ChatHandoffResponse {
        try await client.send(.post, "chat/handoff", body: EmptyBody())
    }

    package func upload(_ upload: AttachmentUpload) async throws -> AttachmentResponse {
        try await client.upload(upload)
    }
}
