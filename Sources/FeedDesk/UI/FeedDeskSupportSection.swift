#if canImport(UIKit)
import FeedDeskCore
import SwiftUI

public struct FeedDeskSupportSection: View {
    @ObservedObject private var presenter: FeedDeskPresenter
    @ObservedObject private var unread: FeedDeskUnreadCounter
    private let tabs: [FeedDeskTab]?
    private let title: String?
    private let showsTitle: Bool
    private let showsDescriptions: Bool

    @MainActor
    public init(
        tabs: [FeedDeskTab]? = nil,
        title: String? = nil,
        showsTitle: Bool = true,
        showsDescriptions: Bool = true
    ) {
        self.tabs = tabs
        self.title = title
        self.showsTitle = showsTitle
        self.showsDescriptions = showsDescriptions
        presenter = FeedDeskPresenter.shared
        unread = FeedDeskUnreadCounter.shared
    }

    public var body: some View {
        let t = presenter.localizer
        let rows = FeedDeskSupportRows.tabs(requested: tabs, config: presenter.remoteConfig)
        if !rows.isEmpty {
            Group {
                if showsTitle {
                    Section {
                        content(rows, t)
                    } header: {
                        Text(title ?? t("support.title"))
                    }
                } else {
                    Section {
                        content(rows, t)
                    }
                }
            }
            .environment(\.layoutDirection, t.layoutDirection)
            .onAppear(perform: presenter.bindEngine)
        }
    }

    private func content(_ rows: [FeedDeskTab], _ t: Localizer) -> some View {
        ForEach(rows) { tab in
            FeedDeskSupportRow(
                tab: tab,
                title: t(tab.titleKey),
                description: showsDescriptions ? t(tab.supportDescriptionKey) : nil,
                badge: tab == .chat ? unread.unreadChatCount : 0,
                badgeLabel: { t("a11y.unread", ["count": String($0)]) },
                appearance: presenter.appearance
            )
        }
    }
}

private struct FeedDeskSupportRow: View {
    let tab: FeedDeskTab
    let title: String
    let description: String?
    let badge: Int
    let badgeLabel: (Int) -> String
    let appearance: FeedDeskAppearance

    var body: some View {
        Button {
            FeedDesk.show(tab: tab, exclusive: true)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: tab.symbolName)
                    .font(appearance.font(.body).weight(.semibold))
                    .foregroundColor(appearance.primary)
                    .frame(minWidth: 28)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(appearance.font(.body))
                        .foregroundColor(.primary)
                    if let description {
                        Text(description)
                            .font(appearance.font(.footnote))
                            .foregroundColor(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 8)
                if badge > 0 {
                    Text("\(badge)")
                        .font(appearance.font(.caption).weight(.bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(appearance.accent))
                        .accessibilityHidden(true)
                }
                Image(systemName: "chevron.forward")
                    .font(appearance.font(.footnote).weight(.semibold))
                    .foregroundColor(Color(.tertiaryLabel))
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(badge > 0 ? badgeLabel(badge) : "")
        .accessibilityHint(description ?? "")
        .accessibilityAddTraits(.isButton)
    }
}

extension FeedDeskTab {
    var supportDescriptionKey: String { "support.\(rawValue).description" }
}
#endif
