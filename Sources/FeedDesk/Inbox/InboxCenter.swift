#if canImport(UIKit)
import FeedDeskCore
import SwiftUI

@MainActor
final class InboxCenter: ObservableObject {
    static let refreshInterval: TimeInterval = 30

    @Published private(set) var items: [InboxItem] = []

    private let service: InboxServicing
    private var lastRefresh: Date?
    private var seen: Set<String> = []

    init(service: InboxServicing) {
        self.service = service
    }

    var banner: InboxItem? {
        items.first
    }

    var badgeCount: Int {
        items.filter { !$0.isChatReply }.count
    }

    func refresh(force: Bool = false) async {
        if !force, let lastRefresh, Date().timeIntervalSince(lastRefresh) < Self.refreshInterval {
            return
        }
        lastRefresh = Date()
        guard let fetched = try? await service.unseen() else { return }
        items = fetched.filter { !seen.contains($0.id) && $0.kind != "offer" }
    }

    func clear() {
        items = []
        seen = []
        lastRefresh = nil
    }

    func markSeen(ids: [String]) {
        let ids = ids.filter { !$0.isEmpty }
        guard !ids.isEmpty else { return }
        seen.formUnion(ids)
        items.removeAll { ids.contains($0.id) }
        let service = self.service
        Task { try? await service.markSeen(ids: ids) }
    }

    func item(matching link: FeedDeskDeepLink) -> InboxItem? {
        items.first { $0.link == link }
    }

    func markSeen(matching link: FeedDeskDeepLink) {
        markSeen(ids: items.filter { $0.link == link }.map(\.id))
    }

    func markChatSeen() {
        markSeen(ids: items.filter { $0.isChatReply || $0.link?.destination == .chat }.map(\.id))
    }
}
#endif
