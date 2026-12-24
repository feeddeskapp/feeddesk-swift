import Foundation

package enum ChatSender: String, Codable, Sendable, Equatable {
    case endUser = "end_user"
    case team
    case ai
    case system

    package init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = ChatSender(rawValue: raw) ?? .system
    }
}

package struct ChatStatus: Codable, Sendable, Equatable {
    package var enabled: Bool
    package var online: Bool
    package var ai: ChatAIStatus?

    package init(enabled: Bool, online: Bool, ai: ChatAIStatus? = nil) {
        self.enabled = enabled
        self.online = online
        self.ai = ai
    }

    package var isAIEnabled: Bool { ai?.enabled ?? false }
}

package struct ChatAIStatus: Codable, Sendable, Equatable {
    package var enabled: Bool
    package var personaName: String?

    package init(enabled: Bool, personaName: String? = nil) {
        self.enabled = enabled
        self.personaName = personaName
    }

    private enum CodingKeys: String, CodingKey {
        case enabled, personaName
    }

    package init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        enabled = try container.decodeIfPresent(Bool.self, forKey: .enabled) ?? false
        personaName = try container.decodeIfPresent(String.self, forKey: .personaName)
    }
}

package struct ChatHandoffResponse: Codable, Sendable, Equatable {
    package var ok: Bool
    package var handedOff: Bool

    package init(ok: Bool, handedOff: Bool) {
        self.ok = ok
        self.handedOff = handedOff
    }

    private enum CodingKeys: String, CodingKey {
        case ok, handedOff
    }

    package init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        ok = try container.decodeIfPresent(Bool.self, forKey: .ok) ?? false
        handedOff = try container.decodeIfPresent(Bool.self, forKey: .handedOff) ?? false
    }
}

package struct ChatAttachment: Codable, Sendable, Equatable, Identifiable {
    package var id: String
    package var kind: String?
    package var mimeType: String?
    package var size: Int?
    package var fileName: String?
    package var width: Int?
    package var height: Int?
    package var url: String?

    package init(id: String, kind: String? = nil, mimeType: String? = nil, url: String? = nil, width: Int? = nil, height: Int? = nil) {
        self.id = id
        self.kind = kind
        self.mimeType = mimeType
        self.url = url
        self.width = width
        self.height = height
    }

    package var isImage: Bool {
        mimeType?.hasPrefix("image/") ?? (kind == "image" || kind == "screenshot")
    }
}

package struct ChatMessage: Codable, Sendable, Equatable, Identifiable {
    package var id: String
    package var conversationId: String
    package var sender: ChatSender
    package var kind: String
    package var body: String?
    package var payload: FeedDeskValue?
    package var createdAt: String
    package var readAt: String?
    package var senderName: String?
    package var attachments: [ChatAttachment]

    package init(
        id: String,
        conversationId: String,
        sender: ChatSender,
        kind: String = "text",
        body: String?,
        payload: FeedDeskValue? = nil,
        createdAt: String,
        readAt: String? = nil,
        senderName: String? = nil,
        attachments: [ChatAttachment] = []
    ) {
        self.id = id
        self.conversationId = conversationId
        self.sender = sender
        self.kind = kind
        self.body = body
        self.payload = payload
        self.createdAt = createdAt
        self.readAt = readAt
        self.senderName = senderName
        self.attachments = attachments
    }

    private enum CodingKeys: String, CodingKey {
        case id, conversationId, sender, kind, body, payload, createdAt, readAt, senderName, attachments
    }

    package init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        conversationId = try container.decodeIfPresent(String.self, forKey: .conversationId) ?? ""
        sender = try container.decodeIfPresent(ChatSender.self, forKey: .sender) ?? .system
        kind = try container.decodeIfPresent(String.self, forKey: .kind) ?? "text"
        body = try container.decodeIfPresent(String.self, forKey: .body)
        payload = try container.decodeIfPresent(FeedDeskValue.self, forKey: .payload)
        createdAt = try container.decodeIfPresent(String.self, forKey: .createdAt) ?? Timestamp.string()
        readAt = try container.decodeIfPresent(String.self, forKey: .readAt)
        senderName = try container.decodeIfPresent(String.self, forKey: .senderName)
        attachments = try container.decodeIfPresent([ChatAttachment].self, forKey: .attachments) ?? []
    }

    package var createdDate: Date { Timestamp.date(from: createdAt) ?? .distantPast }

    package var isSystem: Bool { sender == .system || kind == "system" }

    package var isIncoming: Bool { !isSystem && (sender == .team || sender == .ai) }

    package var isAI: Bool { !isSystem && sender == .ai }

    package var aiPersona: String? {
        guard case .object(let object)? = payload, case .string(let persona)? = object["persona"] else { return nil }
        let trimmed = persona.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    package var isAIHandoff: Bool { systemEvent?.event == "ai_handoff" }

    package var systemEvent: SystemEvent? {
        guard isSystem, case .object(let object)? = payload, case .string(let event)? = object["event"] else { return nil }
        var type: String?
        if case .string(let value)? = object["type"] { type = value }
        return SystemEvent(event: event, type: type)
    }

    package struct SystemEvent: Equatable, Sendable {
        package var event: String
        package var type: String?
    }

    package var actions: [ChatAction] {
        guard isIncoming, kind == "text", case .object(let object)? = payload, case .array(let items)? = object["actions"] else { return [] }
        var seen = Set<ChatAction>()
        return items.compactMap { item -> ChatAction? in
            guard case .object(let action) = item,
                  case .string("open")? = action["type"],
                  case .string(let target)? = action["target"],
                  let parsed = ChatAction(target: target),
                  seen.insert(parsed).inserted
            else { return nil }
            return parsed
        }
    }
}

package enum ChatAction: Hashable, Sendable, Identifiable {
    case tab(FeedDeskTab)
    case feedbackForm(FeedbackType)

    package init?(target: String) {
        switch target {
        case "feedback": self = .tab(.feedback)
        case "board": self = .tab(.board)
        case "roadmap": self = .tab(.roadmap)
        case "changelog": self = .tab(.changelog)
        case "bug": self = .feedbackForm(.bug)
        case "feature": self = .feedbackForm(.feature)
        default: return nil
        }
    }

    package var id: String {
        switch self {
        case .tab(let tab): return tab.rawValue
        case .feedbackForm(let type): return type.rawValue
        }
    }

    package var tab: FeedDeskTab {
        switch self {
        case .tab(let tab): return tab
        case .feedbackForm: return .feedback
        }
    }

    package var feedbackType: FeedbackType? {
        if case .feedbackForm(let type) = self { return type }
        return nil
    }

    package func isAvailable(in visibleTabs: [FeedDeskTab]) -> Bool {
        visibleTabs.contains(tab)
    }
}

package struct MessagePage: Codable, Sendable, Equatable {
    package var items: [ChatMessage]
    package var hasMore: Bool
    package var nextBefore: String?
    package var unread: Int

    package init(items: [ChatMessage], hasMore: Bool, nextBefore: String?, unread: Int = 0) {
        self.items = items
        self.hasMore = hasMore
        self.nextBefore = nextBefore
        self.unread = unread
    }

    private enum CodingKeys: String, CodingKey {
        case items, hasMore, nextBefore, unread
    }

    package init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        items = try container.decodeIfPresent([ChatMessage].self, forKey: .items) ?? []
        hasMore = try container.decodeIfPresent(Bool.self, forKey: .hasMore) ?? false
        nextBefore = try container.decodeIfPresent(String.self, forKey: .nextBefore)
        unread = try container.decodeIfPresent(Int.self, forKey: .unread) ?? 0
    }
}

package struct SendMessageRequest: Codable, Sendable, Equatable {
    package var body: String?
    package var attachmentIds: [String]?
    package var context: FeedbackContext?
    package var logs: FeedbackLogs?
}
