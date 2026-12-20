import Foundation

package enum ChatTypingSource: String, Sendable, Equatable {
    case team
    case ai
}

package enum ChatRealtimeEvent: Sendable, Equatable {
    case connected
    case disconnected
    case ready(endUserId: String, teamOnline: Bool?)
    case message(conversationId: String, message: ChatMessage)
    case conversation(id: String, status: String?, unread: Int?)
    case typing(conversationId: String, name: String?, from: ChatTypingSource?)
    case read(conversationId: String, readAt: String)

    package static func decode(_ packet: SocketIOPacket) -> ChatRealtimeEvent? {
        guard let name = packet.eventName else { return nil }
        switch name {
        case "ready":
            return (try? packet.eventData(ReadyPayload.self)).map { .ready(endUserId: $0.endUserId, teamOnline: $0.teamOnline) }
        case "message":
            return (try? packet.eventData(MessagePayload.self)).map {
                .message(conversationId: $0.conversationId, message: $0.message)
            }
        case "conversation":
            return (try? packet.eventData(ConversationPayload.self)).map {
                .conversation(id: $0.id, status: $0.status, unread: $0.unread)
            }
        case "typing":
            return (try? packet.eventData(TypingPayload.self)).map {
                .typing(conversationId: $0.conversationId, name: $0.name, from: $0.from.flatMap(ChatTypingSource.init(rawValue:)))
            }
        case "read":
            return (try? packet.eventData(ReadPayload.self)).map {
                .read(conversationId: $0.conversationId, readAt: $0.readAt)
            }
        default:
            return nil
        }
    }

    private struct ReadyPayload: Decodable { let endUserId: String; let teamOnline: Bool? }
    private struct MessagePayload: Decodable { let conversationId: String; let message: ChatMessage }
    private struct ConversationPayload: Decodable { let id: String; let status: String?; let unread: Int? }
    private struct TypingPayload: Decodable { let conversationId: String; let name: String?; let from: String? }
    private struct ReadPayload: Decodable { let conversationId: String; let readAt: String }
}
