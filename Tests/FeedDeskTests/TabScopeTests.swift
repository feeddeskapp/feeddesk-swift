import XCTest
@testable import FeedDeskCore

final class TabScopeTests: XCTestCase {
    private let allVisible: [FeedDeskTab] = [.feedback, .board, .roadmap, .changelog, .chat]

    func testUnrestrictedShowsAllVisibleTabs() {
        let resolution = FeedDeskTabScope.unrestricted.resolve(visible: [.feedback, .chat])
        XCTAssertEqual(resolution.tabs, [.feedback, .chat])
        XCTAssertFalse(resolution.isRestricted)
        XCTAssertTrue(resolution.showsTabBar)
        XCTAssertTrue(resolution.showsTitle)
    }

    func testUnrestrictedSingleTabKeepsEmptyTitle() {
        let resolution = FeedDeskTabScope.unrestricted.resolve(visible: [.feedback])
        XCTAssertFalse(resolution.showsTabBar)
        XCTAssertFalse(resolution.showsTitle)
    }

    func testIntersectionKeepsRequestedOrderAndDropsDuplicates() {
        let scope = FeedDeskTabScope(requested: [.chat, .roadmap, .chat, .feedback])
        XCTAssertEqual(scope.requested, [.chat, .roadmap, .feedback])
        let resolution = scope.resolve(visible: [.feedback, .board, .chat])
        XCTAssertEqual(resolution.tabs, [.chat, .feedback])
        XCTAssertTrue(resolution.isRestricted)
        XCTAssertFalse(resolution.fellBack)
        XCTAssertEqual(resolution.selected(.board), .chat)
    }

    func testEmptyIntersectionFallsBackToVisibleTabs() {
        let resolution = FeedDeskTabScope(requested: [.roadmap]).resolve(visible: [.feedback, .chat])
        XCTAssertEqual(resolution.tabs, [.feedback, .chat])
        XCTAssertTrue(resolution.fellBack)
        XCTAssertFalse(resolution.isRestricted)
        XCTAssertEqual(resolution.selected(.roadmap), .feedback)
    }

    func testSingleRestrictedTabHidesTabBarAndShowsTitle() {
        let resolution = FeedDeskTabScope(requested: [.roadmap]).resolve(visible: allVisible)
        XCTAssertEqual(resolution.tabs, [.roadmap])
        XCTAssertFalse(resolution.showsTabBar)
        XCTAssertTrue(resolution.showsTitle)
        XCTAssertEqual(resolution.selected(.feedback), .roadmap)
    }

    func testEmptyVisibleListFallsBackToFeedback() {
        XCTAssertEqual(FeedDeskTabScope.unrestricted.resolve(visible: []).tabs, [.feedback])
        XCTAssertEqual(FeedDeskTabScope(requested: [.feedback]).resolve(visible: []).tabs, [.feedback])
    }

    func testNewShowWhileOpenReplacesRestriction() {
        var state = FeedDeskWindowTabState()
        state.show(FeedDeskTabScope(requested: [.roadmap]))
        XCTAssertTrue(state.isOpen)
        XCTAssertEqual(state.scope.resolve(visible: allVisible).tabs, [.roadmap])

        state.show(FeedDeskTabScope(requested: [.chat, .feedback]))
        XCTAssertEqual(state.scope.resolve(visible: allVisible).tabs, [.chat, .feedback])
    }

    func testUnrestrictedPresentWhileOpenClearsRestriction() {
        var state = FeedDeskWindowTabState()
        state.show(FeedDeskTabScope(requested: [.roadmap]))
        state.show(.unrestricted)
        XCTAssertFalse(state.scope.isRestricted)
        XCTAssertEqual(state.scope.resolve(visible: allVisible).tabs, allVisible)
    }

    func testCloseResetsRestriction() {
        var state = FeedDeskWindowTabState()
        state.show(FeedDeskTabScope(requested: [.board]))
        state.close()
        XCTAssertFalse(state.isOpen)
        XCTAssertEqual(state.scope, .unrestricted)
    }

    func testSupportRowsWithoutConfigShowOnlyFeedback() {
        XCTAssertEqual(FeedDeskSupportRows.tabs(requested: nil, config: nil), [.feedback])
        XCTAssertEqual(FeedDeskSupportRows.tabs(requested: [.chat], config: nil), [.feedback])
    }

    func testSupportRowsFollowVisibleTabs() {
        let config = RemoteConfig(features: .init(feedback: true, chat: true, board: true, changelog: false, roadmap: false))
        XCTAssertEqual(FeedDeskSupportRows.tabs(requested: nil, config: config), [.feedback, .board, .chat])
    }

    func testSupportRowsKeepRequestedOrder() {
        let config = RemoteConfig(features: .init(feedback: true, chat: true, board: true, changelog: true, roadmap: true))
        XCTAssertEqual(FeedDeskSupportRows.tabs(requested: [.chat, .feedback, .chat], config: config), [.chat, .feedback])
    }

    func testSupportRowsEmptyWhenRequestedTabsAreDisabled() {
        let config = RemoteConfig(features: .init(feedback: true, chat: false))
        XCTAssertEqual(FeedDeskSupportRows.tabs(requested: [.chat], config: config), [])
    }

    func testSupportRowsFallBackToFeedbackWhenNothingVisible() {
        let config = RemoteConfig(features: .init(feedback: false, chat: false, board: false, changelog: false, roadmap: false))
        XCTAssertEqual(FeedDeskSupportRows.tabs(requested: nil, config: config), [.feedback])
    }
}
