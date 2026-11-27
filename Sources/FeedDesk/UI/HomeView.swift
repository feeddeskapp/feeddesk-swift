#if canImport(UIKit)
import FeedDeskCore
import SwiftUI

struct HomeView: View {
    let onSelect: (FeedbackType) -> Void
    var onShowMine: (() -> Void)?

    @Environment(\.feedDeskLocalizer) private var t

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(t("home.title"))
                        .font(.title2.weight(.bold))
                        .accessibilityAddTraits(.isHeader)
                    Text(t("home.subtitle"))
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
                .padding(.bottom, 4)

                ForEach(FeedbackType.allCases) { type in
                    FeedbackTypeCard(type: type) { onSelect(type) }
                }

                if let onShowMine {
                    Button(action: onShowMine) {
                        HStack(spacing: 12) {
                            Image(systemName: "tray.full")
                                .foregroundColor(.secondary)
                                .accessibilityHidden(true)
                            Text(t("myFeedback.title"))
                                .font(.body.weight(.semibold))
                                .foregroundColor(.primary)
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.forward")
                                .font(.footnote.weight(.semibold))
                                .foregroundColor(.secondary)
                                .accessibilityHidden(true)
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color(.secondarySystemGroupedBackground)))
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
                    .font(.title3.weight(.semibold))
                    .foregroundColor(appearance.accent)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(appearance.accent.opacity(0.14)))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(t(type.titleKey))
                        .font(.headline)
                        .foregroundColor(.primary)
                    Text(t("type.\(type.rawValue).description"))
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.forward")
                    .font(.footnote.weight(.semibold))
                    .foregroundColor(.secondary)
                    .accessibilityHidden(true)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color(.secondarySystemGroupedBackground)))
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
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
