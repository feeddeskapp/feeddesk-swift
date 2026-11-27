import Foundation

package enum VoteIntent: Sendable, Equatable {
    case vote
    case unvote
}

package struct PendingVote: Sendable, Equatable {
    package let id: String
    package let intent: VoteIntent
    package let previous: BoardItem
}

package struct BoardListState: Sendable, Equatable {
    package private(set) var items: [BoardItem] = []
    package private(set) var nextCursor: String?
    package private(set) var pendingVotes: Set<String> = []

    package init(items: [BoardItem] = [], nextCursor: String? = nil) {
        self.items = items
        self.nextCursor = nextCursor
    }

    package var hasMore: Bool { nextCursor != nil }

    package mutating func replace(with page: BoardPage) {
        items = []
        pendingVotes = []
        append(page)
    }

    package mutating func append(_ page: BoardPage) {
        var seen = Set(items.map(\.id))
        for item in page.items where seen.insert(item.id).inserted {
            items.append(item)
        }
        nextCursor = page.nextCursor
    }

    package mutating func upsert(_ item: BoardItem) {
        if let index = items.firstIndex(where: { $0.id == item.id }) {
            items[index] = item
        } else {
            items.insert(item, at: 0)
        }
    }

    package func item(id: String) -> BoardItem? {
        items.first(where: { $0.id == id })
    }

    package static func intent(for item: BoardItem) -> VoteIntent? {
        if item.voted {
            return item.canUnvote ? .unvote : nil
        }
        return .vote
    }

    package static func applying(_ intent: VoteIntent, to item: BoardItem) -> BoardItem {
        var updated = item
        switch intent {
        case .vote:
            updated.voted = true
            updated.voteCount += 1
        case .unvote:
            updated.voted = false
            updated.voteCount = max(0, updated.voteCount - 1)
        }
        return updated
    }

    package mutating func beginToggle(id: String) -> PendingVote? {
        guard
            !pendingVotes.contains(id),
            let index = items.firstIndex(where: { $0.id == id }),
            let intent = Self.intent(for: items[index])
        else { return nil }
        let previous = items[index]
        items[index] = Self.applying(intent, to: previous)
        pendingVotes.insert(id)
        return PendingVote(id: id, intent: intent, previous: previous)
    }

    package mutating func confirm(_ pending: PendingVote, result: VoteResult) {
        pendingVotes.remove(pending.id)
        guard let index = items.firstIndex(where: { $0.id == pending.id }) else { return }
        items[index].voted = result.voted
        items[index].voteCount = result.voteCount
    }

    package mutating func rollback(_ pending: PendingVote) {
        pendingVotes.remove(pending.id)
        guard let index = items.firstIndex(where: { $0.id == pending.id }) else { return }
        items[index] = pending.previous
    }
}
