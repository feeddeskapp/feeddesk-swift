#if canImport(UIKit)
import FeedDeskCore
import SwiftUI

struct SurveyView: View {
    @ObservedObject var model: SurveyModel
    @ObservedObject var offers: OfferCoordinator
    let onClose: () -> Void
    let onReportBug: () -> Void
    let onOpenChat: () -> Void

    @Environment(\.feedDeskLocalizer) private var t
    @Environment(\.feedDeskAppearance) private var appearance

    var body: some View {
        NavigationView {
            ScrollView {
                content
                    .padding(20)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(appearance.background.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(t("action.close"), action: onClose)
                }
            }
        }
        .navigationViewStyle(.stack)
        .tint(appearance.primary)
        .task { await model.open() }
    }

    @ViewBuilder
    private var content: some View {
        switch model.phase {
        case .loading:
            LoadingStateView()
                .accessibilityLabel(t("common.loading"))
        case .failed(let error):
            ErrorStateView(error: error, retry: model.retryOpen)
        case .choosing, .submitting:
            reasonsForm
        case .step(.offer(let offer)):
            VStack(alignment: .leading, spacing: 16) {
                OfferCardView(
                    offer: offer,
                    coordinator: offers,
                    onDismiss: model.finish,
                    onPurchased: onClose
                )
            }
        case .step(.bugReport):
            VStack(alignment: .leading, spacing: 16) {
                header(title: t("survey.technical.title"), subtitle: nil)
                PrimaryButton(title: t("survey.technical.report"), isLoading: false, action: onReportBug)
                Button(action: onOpenChat) {
                    Label(t("survey.technical.chat"), systemImage: "bubble.left.and.bubble.right")
                        .font(appearance.font(.headline))
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .background(RoundedRectangle(cornerRadius: appearance.radius(14), style: .continuous).stroke(appearance.primary, lineWidth: 1.5))
                }
                .foregroundColor(appearance.primary)
            }
        case .step(.featureRequest):
            featureForm
        case .step(.thanks):
            StatusView(
                symbol: "checkmark.circle.fill",
                tint: .green,
                title: t("survey.thanks.title"),
                message: t("survey.thanks.message"),
                primary: StatusView.Action(title: t("action.close"), perform: onClose),
                secondary: nil
            )
        }
    }

    private func header(title: String, subtitle: String?) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(appearance.font(.title2).weight(.bold))
                .feedDeskTextColor()
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            if let subtitle {
                Text(subtitle)
                    .font(appearance.font(.subheadline))
                    .foregroundColor(appearance.mutedText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var reasonsForm: some View {
        VStack(alignment: .leading, spacing: 16) {
            header(title: t("survey.title"), subtitle: t("survey.subtitle"))
            VStack(spacing: 10) {
                ForEach(model.reasons, id: \.self) { reason in
                    ReasonRow(title: t("survey.reason.\(reason)"), isSelected: model.selectedReason == reason) {
                        model.selectedReason = reason
                    }
                }
            }
            if model.selectedReason != nil {
                ZStack(alignment: .topLeading) {
                    TextEditor(text: $model.text)
                        .frame(minHeight: 96)
                        .accessibilityLabel(t("survey.other.placeholder"))
                    if model.text.isEmpty {
                        Text(t("survey.other.placeholder"))
                            .foregroundColor(appearance.mutedText(or: Color(.placeholderText)))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 8)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }
                .modifier(FieldBackground())
            }
            if model.answerFailed {
                Text(t("error.generic"))
                    .font(appearance.font(.footnote))
                    .foregroundColor(.red)
            }
            PrimaryButton(title: model.phase == .submitting ? t("action.sending") : t("action.send"), isLoading: model.phase == .submitting) {
                Task { await model.submit() }
            }
            .disabled(model.selectedReason == nil)
            .opacity(model.selectedReason == nil ? 0.5 : 1)
        }
    }

    private var featureForm: some View {
        VStack(alignment: .leading, spacing: 16) {
            header(title: t("survey.missing.title"), subtitle: nil)
            ZStack(alignment: .topLeading) {
                TextEditor(text: $model.featureText)
                    .frame(minHeight: 140)
                    .accessibilityLabel(t("survey.missing.title"))
                if model.featureText.isEmpty {
                    Text(t("survey.missing.placeholder"))
                        .foregroundColor(appearance.mutedText(or: Color(.placeholderText)))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 8)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .modifier(FieldBackground())
            if model.featureFailed {
                Text(t("error.generic"))
                    .font(appearance.font(.footnote))
                    .foregroundColor(.red)
            }
            PrimaryButton(title: model.isSendingFeature ? t("action.sending") : t("action.send"), isLoading: model.isSendingFeature) {
                Task { await model.sendFeature() }
            }
            Button(t("action.close"), action: model.finish)
                .font(appearance.font(.subheadline).weight(.semibold))
                .foregroundColor(appearance.mutedText)
                .frame(maxWidth: .infinity, minHeight: 44)
        }
    }
}

private struct ReasonRow: View {
    let title: String
    let isSelected: Bool
    let action: () -> Void

    @Environment(\.feedDeskAppearance) private var appearance

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: isSelected ? "largecircle.fill.circle" : "circle")
                    .font(appearance.font(.title3))
                    .foregroundColor(isSelected ? appearance.primary : appearance.mutedText)
                    .accessibilityHidden(true)
                Text(title)
                    .font(appearance.font(.body))
                    .foregroundColor(appearance.text)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: appearance.radius(14), style: .continuous).fill(appearance.surface))
            .overlay(
                RoundedRectangle(cornerRadius: appearance.radius(14), style: .continuous)
                    .stroke(isSelected ? appearance.primary : Color.clear, lineWidth: 1.5)
            )
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? [.isSelected, .isButton] : .isButton)
    }
}
#endif
