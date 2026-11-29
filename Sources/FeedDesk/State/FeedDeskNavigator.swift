#if canImport(UIKit)
import FeedDeskCore
import SwiftUI

@MainActor
final class FeedDeskNavigator: ObservableObject {
    @Published var selectedTab: FeedDeskTab
    @Published var boardItemRequest: String?
    @Published var feedbackItemRequest: String?
    @Published var showsMyFeedback = false

    init(selectedTab: FeedDeskTab) {
        self.selectedTab = selectedTab
    }

    func route(to destination: FeedDeskDestination, availableTabs: [FeedDeskTab]) {
        switch destination {
        case .home:
            selectedTab = availableTabs.first ?? .feedback
        case .tab(let tab):
            selectedTab = availableTabs.contains(tab) ? tab : (availableTabs.first ?? .feedback)
        case .boardItem(let id):
            selectedTab = .board
            boardItemRequest = id
        case .feedbackItem(let id):
            selectedTab = .feedback
            feedbackItemRequest = id
        case .chat:
            selectedTab = .chat
        case .survey, .offer:
            break
        }
    }
}
#endif
