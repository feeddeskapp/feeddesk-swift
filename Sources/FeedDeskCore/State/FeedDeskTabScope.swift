import Foundation

package struct FeedDeskTabScope: Equatable, Sendable {
    package let requested: [FeedDeskTab]?

    package static let unrestricted = FeedDeskTabScope(requested: nil)

    package init(requested: [FeedDeskTab]?) {
        guard let requested else {
            self.requested = nil
            return
        }
        var seen = Set<FeedDeskTab>()
        self.requested = requested.filter { seen.insert($0).inserted }
    }

    package var isRestricted: Bool { requested != nil }

    package func resolve(visible: [FeedDeskTab]) -> FeedDeskTabResolution {
        let available = visible.isEmpty ? [FeedDeskTab.feedback] : visible
        guard let requested else {
            return FeedDeskTabResolution(tabs: available, isRestricted: false, fellBack: false)
        }
        let tabs = requested.filter(available.contains)
        if tabs.isEmpty {
            return FeedDeskTabResolution(tabs: available, isRestricted: false, fellBack: true)
        }
        return FeedDeskTabResolution(tabs: tabs, isRestricted: true, fellBack: false)
    }
}

package struct FeedDeskTabResolution: Equatable, Sendable {
    package let tabs: [FeedDeskTab]
    package let isRestricted: Bool
    package let fellBack: Bool

    package var showsTabBar: Bool { tabs.count > 1 }
    package var showsTitle: Bool { tabs.count > 1 || isRestricted }

    package func selected(_ tab: FeedDeskTab) -> FeedDeskTab {
        tabs.contains(tab) ? tab : (tabs.first ?? .feedback)
    }
}

package struct FeedDeskWindowTabState: Equatable, Sendable {
    package private(set) var isOpen = false
    package private(set) var scope = FeedDeskTabScope.unrestricted

    package init() {}

    package mutating func show(_ scope: FeedDeskTabScope) {
        isOpen = true
        self.scope = scope
    }

    package mutating func close() {
        isOpen = false
        scope = .unrestricted
    }
}

package enum FeedDeskSupportRows {
    package static func tabs(requested: [FeedDeskTab]?, config: RemoteConfig?) -> [FeedDeskTab] {
        guard let config else { return [.feedback] }
        let visible = config.visibleTabs.isEmpty ? [FeedDeskTab.feedback] : config.visibleTabs
        guard let requested else { return visible }
        return FeedDeskTabScope(requested: requested).requested?.filter(visible.contains) ?? visible
    }
}
