#if canImport(UIKit)
import FeedDeskCore
import SwiftUI

struct InboxBannerHost: View {
    @ObservedObject var inbox: InboxCenter
    @ObservedObject var presenter: FeedDeskPresenter

    var body: some View {
        Group {
            if let item = inbox.banner, !presenter.isSheetVisible, !presenter.isSurveyVisible {
                InboxBannerView(
                    item: item,
                    open: { FeedDeskPresenter.shared.open(item) },
                    dismiss: { inbox.markSeen(ids: [item.id]) }
                )
                .padding(.horizontal, 12)
                .padding(.top, 8)
                .transition(.move(edge: .top).combined(with: .opacity))
                .id(item.id)
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: inbox.banner?.id)
        .feedDeskEnvironment(localizer: presenter.localizer, appearance: presenter.appearance)
    }
}

struct InboxBannerView: View {
    let item: InboxItem
    let open: () -> Void
    let dismiss: () -> Void

    @Environment(\.feedDeskLocalizer) private var t
    @Environment(\.feedDeskAppearance) private var appearance

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .font(appearance.font(.title3))
                .foregroundColor(appearance.primary)
                .frame(width: 36, height: 36)
                .background(Circle().fill(appearance.primary.opacity(0.12)))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(item.title)
                    .font(appearance.font(.subheadline).weight(.semibold))
                    .foregroundColor(appearance.text)
                    .fixedSize(horizontal: false, vertical: true)
                if let body = item.body, !body.isEmpty {
                    Text(body)
                        .font(appearance.font(.footnote))
                        .foregroundColor(appearance.mutedText)
                        .lineLimit(2)
                }
                HStack(spacing: 16) {
                    Button(t("inbox.open"), action: open)
                        .font(appearance.font(.footnote).weight(.bold))
                        .foregroundColor(appearance.primary)
                    Button(t("inbox.dismiss"), action: dismiss)
                        .font(appearance.font(.footnote))
                        .foregroundColor(appearance.mutedText)
                }
                .padding(.top, 2)
            }
            Spacer(minLength: 0)
            Button(action: dismiss) {
                Image(systemName: "xmark")
                    .font(appearance.font(.footnote).weight(.semibold))
                    .foregroundColor(appearance.mutedText)
                    .frame(width: 32, height: 32)
            }
            .accessibilityLabel(t("inbox.dismiss"))
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: appearance.radius(18), style: .continuous)
                .fill(appearance.surface)
                .shadow(color: .black.opacity(0.18), radius: 14, x: 0, y: 6)
        )
        .accessibilityElement(children: .contain)
    }

    private var symbol: String {
        switch item.kind {
        case "roadmap_released": return "checkmark.seal"
        case "chat_reply": return "bubble.left.fill"
        case "feedback_reply": return "text.bubble"
        case "changelog": return "sparkles"
        case "survey": return "checklist"
        case "offer": return "gift"
        default: return "bell"
        }
    }
}
#endif
