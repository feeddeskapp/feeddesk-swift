import XCTest
@testable import FeedDeskCore

final class BoardVoteStateTests: XCTestCase {
    private let other = BoardItem(id: "a", title: "Karanlık mod", voteCount: 3)
    private let mine = BoardItem(id: "b", title: "CSV", voteCount: 1, voted: true, mine: true)
    private let votedByMe = BoardItem(id: "c", title: "Widget", voteCount: 5, voted: true)

    func testOptimisticVoteThenConfirm() throws {
        var state = BoardListState(items: [other])
        let pending = try XCTUnwrap(state.beginToggle(id: "a"))
        XCTAssertEqual(pending.intent, .vote)
        XCTAssertEqual(state.item(id: "a")?.voted, true)
        XCTAssertEqual(state.item(id: "a")?.voteCount, 4)
        XCTAssertNil(state.beginToggle(id: "a"))

        state.confirm(pending, result: VoteResult(id: "a", voteCount: 7, voted: true))
        XCTAssertEqual(state.item(id: "a")?.voteCount, 7)
        XCTAssertTrue(state.pendingVotes.isEmpty)
    }

    func testOptimisticUnvoteRollsBackOnFailure() throws {
        var state = BoardListState(items: [votedByMe])
        let pending = try XCTUnwrap(state.beginToggle(id: "c"))
        XCTAssertEqual(pending.intent, .unvote)
        XCTAssertEqual(state.item(id: "c")?.voteCount, 4)
        XCTAssertEqual(state.item(id: "c")?.voted, false)

        state.rollback(pending)
        XCTAssertEqual(state.item(id: "c"), votedByMe)
    }

    func testAuthorCannotUnvote() {
        var state = BoardListState(items: [mine])
        XCTAssertNil(BoardListState.intent(for: mine))
        XCTAssertNil(state.beginToggle(id: "b"))
        XCTAssertEqual(state.item(id: "b"), mine)
        XCTAssertFalse(mine.canUnvote)
    }

    func testUnvoteNeverGoesNegative() {
        let zero = BoardItem(id: "z", title: "z", voteCount: 0, voted: true)
        XCTAssertEqual(BoardListState.applying(.unvote, to: zero).voteCount, 0)
    }

    func testPaginationDeduplicatesAndTracksCursor() {
        var state = BoardListState()
        state.replace(with: BoardPage(items: [other, mine], nextCursor: "c2"))
        XCTAssertTrue(state.hasMore)
        state.append(BoardPage(items: [mine, votedByMe], nextCursor: nil))
        XCTAssertEqual(state.items.map(\.id), ["a", "b", "c"])
        XCTAssertFalse(state.hasMore)
    }

    func testDecodesListAndDetailShapes() throws {
        let list = try JSONDecoder().decode(BoardPage.self, from: Data(#"""
        {"items":[{"id":"x","number":4,"title":"Koyu tema","status":"new","voteCount":1,"createdAt":"2026-11-25T04:42:26.965Z","roadmapItem":null,"description":"d","commentCount":0,"voted":true,"mine":true}],"nextCursor":null,"total":1}
        """#.utf8))
        XCTAssertEqual(list.items.first?.mine, true)
        XCTAssertEqual(list.items.first?.description, "d")

        let detail = try JSONDecoder().decode(BoardDetail.self, from: Data(#"""
        {"id":"x","title":"Koyu tema","message":"Uygulamaya koyu tema","status":"planned","voteCount":2,"comments":[{"id":"k","body":"Planladık","createdAt":"2026-11-25T04:42:26.965Z","fromTeam":true,"authorName":"Demo"},{"id":"u","body":"+1","fromTeam":false}],"voted":false,"mine":false}
        """#.utf8))
        XCTAssertEqual(detail.item.description, "Uygulamaya koyu tema")
        XCTAssertEqual(detail.teamReplies.map(\.id), ["k"])
    }

    func testVisibleTabsFollowFeatures() {
        let all = RemoteConfig(features: .init(feedback: true, chat: true, board: true, changelog: true))
        XCTAssertEqual(all.visibleTabs, [.feedback, .board, .roadmap, .changelog, .chat])
        let feedbackOnly = RemoteConfig(features: .init(feedback: true, chat: false, board: false, changelog: false))
        XCTAssertEqual(feedbackOnly.visibleTabs, [.feedback])
        let chatOnly = RemoteConfig(features: .init(feedback: false, chat: true, board: nil, changelog: nil))
        XCTAssertEqual(chatOnly.visibleTabs, [.chat])
    }

    func testRoadmapAndRetentionFlags() {
        let config = RemoteConfig(features: .init(feedback: true, chat: false, board: true, changelog: false, roadmap: false, retention: true))
        XCTAssertEqual(config.visibleTabs, [.feedback, .board])
        XCTAssertTrue(config.retentionEnabled)
        let legacy = RemoteConfig(features: .init(feedback: true, board: true))
        XCTAssertTrue(legacy.roadmapEnabled)
        XCTAssertFalse(legacy.retentionEnabled)
    }
}
