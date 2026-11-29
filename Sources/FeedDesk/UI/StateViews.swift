#if canImport(UIKit)
import FeedDeskCore
import SwiftUI

struct LoadingStateView: View {
    var body: some View {
        ProgressView()
            .frame(maxWidth: .infinity, minHeight: 160)
    }
}

struct MessageStateView: View {
    let symbol: String
    let title: String?
    let message: String
    var actionTitle: String?
    var action: (() -> Void)?

    @Environment(\.feedDeskAppearance) private var appearance

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: symbol)
                .font(appearance.font(.largeTitle))
                .foregroundColor(appearance.mutedText)
                .accessibilityHidden(true)
            if let title {
                Text(title)
                    .font(appearance.font(.headline))
                    .foregroundColor(appearance.text)
                    .multilineTextAlignment(.center)
            }
            Text(message)
                .font(appearance.font(.subheadline))
                .foregroundColor(appearance.mutedText)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .font(appearance.font(.body).weight(.semibold))
                    .foregroundColor(appearance.primary)
                    .frame(minHeight: 44)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

struct ErrorStateView: View {
    let error: FeedDeskError?
    let retry: () -> Void

    @Environment(\.feedDeskLocalizer) private var t

    var body: some View {
        MessageStateView(
            symbol: error == .offline ? "wifi.slash" : "exclamationmark.triangle",
            title: nil,
            message: t(error == .offline ? "error.offline" : "error.generic"),
            actionTitle: t("action.retry"),
            action: retry
        )
    }
}

struct StatusChip: View {
    let text: String
    let color: Color

    @Environment(\.feedDeskAppearance) private var appearance

    var body: some View {
        Text(text)
            .font(appearance.font(.caption).weight(.semibold))
            .foregroundColor(color)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(color.opacity(0.14)))
    }
}

enum FeedDeskFormatting {
    static func relative(_ iso: String?, locale: Locale) -> String? {
        guard let iso, let date = Timestamp.date(from: iso) else { return nil }
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = locale
        formatter.unitsStyle = .short
        return formatter.localizedString(for: date, relativeTo: Date())
    }

    static func day(_ iso: String?, locale: Locale) -> String? {
        guard let iso, let date = Timestamp.date(from: iso) else { return nil }
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        return formatter.string(from: date)
    }

    static func time(_ iso: String?, locale: Locale) -> String? {
        guard let iso, let date = Timestamp.date(from: iso) else { return nil }
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.dateStyle = Calendar.current.isDateInToday(date) ? .none : .short
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }

    static func statusColor(_ status: String) -> Color {
        switch status {
        case "planned": return .blue
        case "in_progress", "in_review": return .orange
        case "released", "closed": return .green
        default: return .gray
        }
    }

    static func statusKey(_ status: String) -> String {
        switch status {
        case "in_progress", "released": return "roadmap.\(status)"
        default: return "status.\(status)"
        }
    }
}
#endif
