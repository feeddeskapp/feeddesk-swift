#if canImport(UIKit)
import FeedDeskCore
import SwiftUI

struct FeedbackFormView: View {
    @ObservedObject var model: FeedbackFlowModel
    let type: FeedbackType

    private enum Field: Hashable {
        case title
        case message
        case email
    }

    @FocusState private var focusedField: Field?
    @Environment(\.feedDeskLocalizer) private var t
    @Environment(\.feedDeskAppearance) private var appearance

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text(t(type.titleKey))
                    .font(appearance.font(.title2).weight(.bold))
                    .accessibilityAddTraits(.isHeader)

                if type == .general {
                    RatingView(rating: $model.rating)
                } else {
                    titleField
                }

                messageField

                if model.asksForEmail {
                    emailField
                }

                AttachmentSection(model: model)

                PrimaryButton(
                    title: model.isSending ? t("action.sending") : t("action.send"),
                    isLoading: model.isSending
                ) {
                    focusedField = nil
                    model.send()
                }

                FooterView()
            }
            .padding(20)
        }
    }

    private var titleField: some View {
        VStack(alignment: .leading, spacing: 8) {
            FieldLabel(text: t("form.title.label"))
            TextField(t("form.title.placeholder"), text: $model.title)
                .focused($focusedField, equals: .title)
                .submitLabel(.next)
                .onSubmit { focusedField = .message }
                .modifier(FieldBackground())
                .accessibilityLabel(t("form.title.label"))
        }
    }

    private var messageField: some View {
        VStack(alignment: .leading, spacing: 8) {
            FieldLabel(text: t("form.message.label"))
            ZStack(alignment: .topLeading) {
                TextEditor(text: $model.message)
                    .focused($focusedField, equals: .message)
                    .frame(minHeight: 140)
                    .accessibilityLabel(t("form.message.label"))
                    .accessibilityHint(t(type.messagePlaceholderKey))
                if model.message.isEmpty {
                    Text(t(type.messagePlaceholderKey))
                        .foregroundColor(appearance.mutedText(or: Color(.placeholderText)))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 8)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .modifier(FieldBackground(isInvalid: model.showsMessageError))
            if model.showsMessageError {
                Text(t("form.message.required"))
                    .font(appearance.font(.footnote))
                    .foregroundColor(.red)
                    .accessibilityAddTraits(.updatesFrequently)
            }
        }
    }

    private var emailField: some View {
        VStack(alignment: .leading, spacing: 8) {
            FieldLabel(text: t("form.email.label"))
            TextField(t("form.email.placeholder"), text: $model.email)
                .focused($focusedField, equals: .email)
                .keyboardType(.emailAddress)
                .textContentType(.emailAddress)
                .textInputAutocapitalization(.never)
                .disableAutocorrection(true)
                .submitLabel(.done)
                .modifier(FieldBackground())
                .accessibilityLabel(t("form.email.label"))
        }
    }
}

private struct RatingView: View {
    @Binding var rating: Int

    @Environment(\.feedDeskLocalizer) private var t
    @Environment(\.feedDeskAppearance) private var appearance

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            FieldLabel(text: t("form.rating.label"))
            HStack(spacing: 4) {
                ForEach(1...5, id: \.self) { value in
                    Button {
                        rating = value
                    } label: {
                        Image(systemName: value <= rating ? "star.fill" : "star")
                            .font(appearance.font(.title))
                            .foregroundColor(value <= rating ? appearance.accent : appearance.mutedText(or: Color(.tertiaryLabel)))
                            .frame(minWidth: 44, minHeight: 44)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(t("form.rating.value", ["rating": "\(value)"]))
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(t("form.rating.label"))
            .accessibilityValue(rating > 0 ? t("form.rating.value", ["rating": "\(rating)"]) : "")
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: rating = min(5, rating + 1)
                case .decrement: rating = max(1, rating - 1)
                @unknown default: break
                }
            }
        }
    }
}

private struct AttachmentSection: View {
    @ObservedObject var model: FeedbackFlowModel

    @State private var showsPhotoPicker = false
    @Environment(\.feedDeskLocalizer) private var t
    @Environment(\.feedDeskAppearance) private var appearance

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            switch model.attachment {
            case .screenshot(let image):
                HStack(alignment: .top, spacing: 14) {
                    Button(action: model.beginAnnotating) { thumbnail(image) }
                        .buttonStyle(.plain)
                        .accessibilityLabel(t("annotate.title"))
                    VStack(alignment: .leading, spacing: 4) {
                        Button(action: model.beginAnnotating) {
                            Label(t("screenshot.edit"), systemImage: "pencil.tip.crop.circle")
                        }
                        .frame(minHeight: 44)
                        removeButton
                    }
                    Spacer(minLength: 0)
                }
            case .photo(let image):
                HStack(alignment: .top, spacing: 14) {
                    thumbnail(image)
                        .accessibilityLabel("image.jpg")
                    removeButton
                    Spacer(minLength: 0)
                }
            case nil:
                addButton("screenshot.add", symbol: "camera.viewfinder", action: model.addScreenshot)
                addButton("chat.attachPhoto", symbol: "photo.on.rectangle") { showsPhotoPicker = true }
            }
            if let error = model.attachmentError {
                Text(t(error))
                    .font(appearance.font(.footnote))
                    .foregroundColor(.red)
            }
        }
        .font(appearance.font(.subheadline).weight(.semibold))
        .photoPicker(isPresented: $showsPhotoPicker, limit: 1, onPick: model.addPhotos)
    }

    private var removeButton: some View {
        Button(role: .destructive, action: model.removeAttachment) {
            Label(t("screenshot.remove"), systemImage: "trash")
        }
        .frame(minHeight: 44)
    }

    private func addButton(_ key: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(t(key), systemImage: symbol)
                .frame(minHeight: 44)
        }
    }

    private func thumbnail(_ image: UIImage) -> some View {
        Image(uiImage: image)
            .resizable()
            .scaledToFit()
            .frame(maxHeight: 150)
            .clipShape(RoundedRectangle(cornerRadius: appearance.radius(10), style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: appearance.radius(10), style: .continuous)
                    .stroke(appearance.border, lineWidth: 0.5)
            )
    }
}
#endif
