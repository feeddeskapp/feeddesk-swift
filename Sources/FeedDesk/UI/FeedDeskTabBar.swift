#if canImport(UIKit)
import FeedDeskCore
import SwiftUI

struct FeedDeskTabBar: View {
    let tabs: [FeedDeskTab]
    @Binding var selection: FeedDeskTab
    let badge: (FeedDeskTab) -> Int

    @Environment(\.feedDeskLocalizer) private var t
    @Environment(\.feedDeskAppearance) private var appearance

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(tabs) { tab in
                        tabButton(tab)
                            .id(tab)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
            }
            .onChange(of: selection) { tab in
                withAnimation { proxy.scrollTo(tab, anchor: .center) }
            }
        }
        .background(appearance.background)
    }

    private func tabButton(_ tab: FeedDeskTab) -> some View {
        let isSelected = tab == selection
        let count = badge(tab)
        return Button {
            selection = tab
        } label: {
            HStack(spacing: 6) {
                Image(systemName: tab.symbolName)
                    .accessibilityHidden(true)
                Text(t(tab.titleKey))
                    .lineLimit(1)
                if count > 0 {
                    Text("\(count)")
                        .font(appearance.font(.caption2).weight(.bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(appearance.accent))
                }
            }
            .font(appearance.font(.subheadline).weight(.semibold))
            .foregroundColor(isSelected ? appearance.onPrimary : appearance.text)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .frame(minHeight: 36)
            .background(Capsule().fill(isSelected ? appearance.primary : appearance.surface))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(t(tab.titleKey))
        .accessibilityValue(count > 0 ? t("a11y.unread", ["count": String(count)]) : "")
        .accessibilityAddTraits(isSelected ? [.isSelected, .isButton] : .isButton)
    }
}

extension FeedDeskTab {
    var titleKey: String { "tab.\(rawValue)" }

    var symbolName: String {
        switch self {
        case .feedback: return "text.bubble"
        case .board: return "lightbulb"
        case .roadmap: return "map"
        case .changelog: return "sparkles"
        case .chat: return "bubble.left.and.bubble.right"
        }
    }
}
#endif
