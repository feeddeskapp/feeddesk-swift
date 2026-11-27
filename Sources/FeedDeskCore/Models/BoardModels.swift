import Foundation

package enum BoardSort: String, Sendable, CaseIterable, Identifiable {
    case votes
    case newest

    package var id: String { rawValue }
}

package struct RoadmapReference: Codable, Sendable, Equatable, Hashable {
    package var id: String
    package var title: String?
    package var status: String?
}

package struct BoardItem: Codable, Sendable, Equatable, Identifiable {
    package var id: String
    package var number: Int?
    package var title: String
    package var description: String?
    package var status: String
    package var voteCount: Int
    package var createdAt: String?
    package var commentCount: Int
    package var voted: Bool
    package var mine: Bool
    package var roadmapItem: RoadmapReference?

    package init(
        id: String,
        number: Int? = nil,
        title: String,
        description: String? = nil,
        status: String = "new",
        voteCount: Int = 0,
        createdAt: String? = nil,
        commentCount: Int = 0,
        voted: Bool = false,
        mine: Bool = false,
        roadmapItem: RoadmapReference? = nil
    ) {
        self.id = id
        self.number = number
        self.title = title
        self.description = description
        self.status = status
        self.voteCount = voteCount
        self.createdAt = createdAt
        self.commentCount = commentCount
        self.voted = voted
        self.mine = mine
        self.roadmapItem = roadmapItem
    }

    private enum CodingKeys: String, CodingKey {
        case id, number, title, description, message, status, voteCount, createdAt, commentCount, voted, mine, roadmapItem
    }

    package init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        number = try container.decodeIfPresent(Int.self, forKey: .number)
        title = try container.decodeIfPresent(String.self, forKey: .title) ?? ""
        description = try container.decodeIfPresent(String.self, forKey: .description)
            ?? container.decodeIfPresent(String.self, forKey: .message)
        status = try container.decodeIfPresent(String.self, forKey: .status) ?? "new"
        voteCount = try container.decodeIfPresent(Int.self, forKey: .voteCount) ?? 0
        createdAt = try container.decodeIfPresent(String.self, forKey: .createdAt)
        commentCount = try container.decodeIfPresent(Int.self, forKey: .commentCount) ?? 0
        voted = try container.decodeIfPresent(Bool.self, forKey: .voted) ?? false
        mine = try container.decodeIfPresent(Bool.self, forKey: .mine) ?? false
        roadmapItem = try? container.decodeIfPresent(RoadmapReference.self, forKey: .roadmapItem)
    }

    package func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encodeIfPresent(number, forKey: .number)
        try container.encode(title, forKey: .title)
        try container.encodeIfPresent(description, forKey: .description)
        try container.encode(status, forKey: .status)
        try container.encode(voteCount, forKey: .voteCount)
        try container.encodeIfPresent(createdAt, forKey: .createdAt)
        try container.encode(commentCount, forKey: .commentCount)
        try container.encode(voted, forKey: .voted)
        try container.encode(mine, forKey: .mine)
        try container.encodeIfPresent(roadmapItem, forKey: .roadmapItem)
    }

    package var canUnvote: Bool { !mine }
}

package struct BoardComment: Codable, Sendable, Equatable, Identifiable {
    package var id: String
    package var body: String
    package var createdAt: String?
    package var fromTeam: Bool
    package var authorName: String?

    private enum CodingKeys: String, CodingKey {
        case id, body, createdAt, fromTeam, authorName
    }

    package init(id: String, body: String, createdAt: String? = nil, fromTeam: Bool = false, authorName: String? = nil) {
        self.id = id
        self.body = body
        self.createdAt = createdAt
        self.fromTeam = fromTeam
        self.authorName = authorName
    }

    package init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        body = try container.decodeIfPresent(String.self, forKey: .body) ?? ""
        createdAt = try container.decodeIfPresent(String.self, forKey: .createdAt)
        fromTeam = try container.decodeIfPresent(Bool.self, forKey: .fromTeam) ?? false
        authorName = try container.decodeIfPresent(String.self, forKey: .authorName)
    }
}

package struct BoardDetail: Decodable, Sendable, Equatable {
    package var item: BoardItem
    package var comments: [BoardComment]

    private enum CodingKeys: String, CodingKey {
        case comments
    }

    package init(item: BoardItem, comments: [BoardComment]) {
        self.item = item
        self.comments = comments
    }

    package init(from decoder: Decoder) throws {
        item = try BoardItem(from: decoder)
        let container = try decoder.container(keyedBy: CodingKeys.self)
        comments = try container.decodeIfPresent([BoardComment].self, forKey: .comments) ?? []
    }

    package var teamReplies: [BoardComment] {
        comments.filter(\.fromTeam)
    }
}

package struct BoardPage: Decodable, Sendable, Equatable {
    package var items: [BoardItem]
    package var nextCursor: String?
    package var total: Int?

    package init(items: [BoardItem], nextCursor: String? = nil, total: Int? = nil) {
        self.items = items
        self.nextCursor = nextCursor
        self.total = total
    }
}

package struct VoteResult: Codable, Sendable, Equatable {
    package var id: String
    package var voteCount: Int
    package var voted: Bool

    package init(id: String, voteCount: Int, voted: Bool) {
        self.id = id
        self.voteCount = voteCount
        self.voted = voted
    }
}

package struct RoadmapEntry: Codable, Sendable, Equatable, Identifiable {
    package var id: String
    package var title: String
    package var description: String?
    package var status: String
    package var releasedAt: String?
    package var voteCount: Int?
    package var feedbackCount: Int?
}

package struct RoadmapColumn: Codable, Sendable, Equatable, Identifiable {
    package var status: String
    package var items: [RoadmapEntry]

    package var id: String { status }
}

package struct RoadmapBoard: Codable, Sendable, Equatable {
    package static let statuses = ["planned", "in_progress", "released"]

    package var columns: [RoadmapColumn]

    package var orderedColumns: [RoadmapColumn] {
        Self.statuses.map { status in
            columns.first(where: { $0.status == status }) ?? RoadmapColumn(status: status, items: [])
        }
    }

    package var isEmpty: Bool {
        columns.allSatisfy(\.items.isEmpty)
    }
}

package struct ChangelogEntry: Codable, Sendable, Equatable, Identifiable {
    package var id: String
    package var title: String
    package var body: String
    package var version: String?
    package var publishedAt: String?
    package var roadmapItems: [RoadmapReference]?
}

package struct ChangelogPage: Codable, Sendable, Equatable {
    package var items: [ChangelogEntry]
}
