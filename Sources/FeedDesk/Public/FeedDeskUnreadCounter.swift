#if canImport(UIKit)
import Combine
import FeedDeskCore
import SwiftUI

@MainActor
public final class FeedDeskUnreadCounter: ObservableObject {
    public static let shared = FeedDeskUnreadCounter()

    @Published public private(set) var unreadCount = 0
    @Published public private(set) var unreadChatCount = 0

    private let sources = CurrentValueSubject<(chat: AnyPublisher<Int, Never>, inbox: AnyPublisher<Int, Never>), Never>(
        (Just(0).eraseToAnyPublisher(), Just(0).eraseToAnyPublisher())
    )

    private init() {
        let chat = sources.map(\.chat).switchToLatest().removeDuplicates()
        let inbox = sources.map(\.inbox).switchToLatest().removeDuplicates()
        chat.receive(on: DispatchQueue.main).assign(to: &$unreadChatCount)
        chat.combineLatest(inbox).map { $0 + $1 }.receive(on: DispatchQueue.main).assign(to: &$unreadCount)
    }

    public var publisher: AnyPublisher<Int, Never> {
        $unreadCount.removeDuplicates().eraseToAnyPublisher()
    }

    func bind(chat: ChatHub, inbox: InboxCenter) {
        sources.send((
            chat.$conversations.map { $0.reduce(0) { $0 + max(0, $1.unread) } }.eraseToAnyPublisher(),
            inbox.$items.map { $0.filter { !$0.isChatReply }.count }.eraseToAnyPublisher()
        ))
    }
}
#endif
