#if canImport(UIKit)
import FeedDeskCore
import SwiftUI

struct PrimaryButton: View {
    let title: String
    let isLoading: Bool
    let action: () -> Void

    @Environment(\.feedDeskAppearance) private var appearance

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                if isLoading {
                    ProgressView()
                        .progressViewStyle(.circular)
                        .tint(appearance.onPrimary)
                }
                Text(title)
                    .font(appearance.font(.headline))
            }
            .foregroundColor(appearance.onPrimary)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(RoundedRectangle(cornerRadius: appearance.radius(14), style: .continuous).fill(appearance.primary))
        }
        .buttonStyle(.plain)
        .disabled(isLoading)
        .opacity(isLoading ? 0.8 : 1)
    }
}

struct FooterView: View {
    @Environment(\.feedDeskLocalizer) private var t
    @Environment(\.feedDeskAppearance) private var appearance

    var body: some View {
        VStack(spacing: 6) {
            Text(t("privacy.note"))
                .font(appearance.font(.footnote))
                .foregroundColor(appearance.mutedText)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Text(t("poweredBy"))
                .font(appearance.font(.caption2).weight(.semibold))
                .foregroundColor(appearance.mutedText.opacity(0.8))
        }
        .frame(maxWidth: .infinity)
    }
}

struct FieldLabel: View {
    let text: String

    @Environment(\.feedDeskAppearance) private var appearance

    var body: some View {
        Text(text)
            .font(appearance.font(.subheadline).weight(.semibold))
            .foregroundColor(appearance.text)
            .accessibilityHidden(true)
    }
}

struct FieldBackground: ViewModifier {
    var isInvalid = false

    @Environment(\.feedDeskAppearance) private var appearance

    func body(content: Content) -> some View {
        content
            .feedDeskTextColor()
            .modifier(FeedDeskEditorBackground())
            .padding(12)
            .background(RoundedRectangle(cornerRadius: appearance.radius(12), style: .continuous).fill(appearance.surface))
            .overlay(
                RoundedRectangle(cornerRadius: appearance.radius(12), style: .continuous)
                    .stroke(isInvalid ? Color.red : appearance.border, lineWidth: isInvalid ? 1.5 : 0.5)
            )
    }
}

struct FeedDeskTextColor: ViewModifier {
    @Environment(\.feedDeskAppearance) private var appearance

    func body(content: Content) -> some View {
        if appearance.hasTextColor {
            content.foregroundColor(appearance.text)
        } else {
            content
        }
    }
}

struct FeedDeskListBackground: ViewModifier {
    @Environment(\.feedDeskAppearance) private var appearance

    func body(content: Content) -> some View {
        if #available(iOS 16.0, *), appearance.hasBackground {
            content
                .scrollContentBackground(.hidden)
                .background(appearance.background.ignoresSafeArea())
        } else {
            content
        }
    }
}

struct FeedDeskEditorBackground: ViewModifier {
    @Environment(\.feedDeskAppearance) private var appearance

    func body(content: Content) -> some View {
        if #available(iOS 16.0, *), appearance.rowSurface != nil {
            content.scrollContentBackground(.hidden)
        } else {
            content
        }
    }
}

extension View {
    func feedDeskTextColor() -> some View {
        modifier(FeedDeskTextColor())
    }

    func feedDeskListBackground() -> some View {
        modifier(FeedDeskListBackground())
    }
}

struct FeedDeskDivider: View {
    @Environment(\.feedDeskAppearance) private var appearance
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        if appearance.hasBorder {
            Rectangle()
                .fill(appearance.border)
                .frame(height: 1 / displayScale)
        } else {
            Divider()
        }
    }
}
#endif
