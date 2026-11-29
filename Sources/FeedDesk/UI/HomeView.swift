#if canImport(UIKit)
import FeedDeskCore
import SwiftUI

struct HomeView: View {
    let onSelect: (FeedbackType) -> Void
    var onShowMine: (() -> Void)?

    @Environment(\.feedDeskLocalizer) private var t
    @Environment(\.feedDeskAppearance) private var appearance

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(t("home.title"))
                        .font(appearance.font(.title2).weight(.bold))
                        .foregroundColor(appearance.text)
                        .accessibilityAddTraits(.isHeader)
                    Text(t("home.subtitle"))
                        .font(appearance.font(.subheadline))
                        .foregroundColor(appearance.mutedText)
                }
                .padding(.bottom, 4)

                ForEach(FeedbackType.allCases) { type in
                    FeedbackTypeCard(type: type) { onSelect(type) }
                }

                if let onShowMine {
                    Button(action: onShowMine) {
                        HStack(spacing: 12) {
                            Image(systemName: "tray.full")
                                .foregroundColor(appearance.mutedText)
                                .accessibilityHidden(true)
                            Text(t("myFeedback.title"))
                                .font(appearance.font(.body).weight(.semibold))
                                .foregroundColor(appearance.text)
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.forward")
                                .font(appearance.font(.footnote).weight(.semibold))
                                .foregroundColor(appearance.mutedText)
                                .accessibilityHidden(true)
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(RoundedRectangle(cornerRadius: appearance.radius(16), style: .continuous).fill(appearance.surface))
                    }
                    .buttonStyle(.plain)
                }

                FooterView()
                    .padding(.top, 8)
            }
            .padding(20)
        }
    }
}

private struct FeedbackTypeCard: View {
    let type: FeedbackType
    let action: () -> Void

    @Environment(\.feedDeskLocalizer) private var t
    @Environment(\.feedDeskAppearance) private var appearance

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: type.symbolName)
                    .font(appearance.font(.title3).weight(.semibold))
                    .foregroundColor(appearance.accent)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(appearance.accent.opacity(0.14)))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(t(type.titleKey))
                        .font(appearance.font(.headline))
                        .foregroundColor(appearance.text)
                    Text(t("type.\(type.rawValue).description"))
                        .font(appearance.font(.subheadline))
                        .foregroundColor(appearance.mutedText)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.forward")
                    .font(appearance.font(.footnote).weight(.semibold))
                    .foregroundColor(appearance.mutedText)
                    .accessibilityHidden(true)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: appearance.radius(16), style: .continuous).fill(appearance.surface))
            .contentShape(RoundedRectangle(cornerRadius: appearance.radius(16), style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

extension FeedbackType {
    var titleKey: String { "type.\(rawValue).title" }

    var symbolName: String {
        switch self {
        case .bug: return "ladybug"
        case .feature: return "lightbulb"
        case .general: return "text.bubble"
        }
    }

    var messagePlaceholderKey: String { "form.message.placeholder.\(rawValue)" }
}
#endif
