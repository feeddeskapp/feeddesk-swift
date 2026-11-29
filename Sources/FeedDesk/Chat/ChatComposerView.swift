#if canImport(UIKit)
import FeedDeskCore
import PhotosUI
import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct ChatComposerView: View {
    @ObservedObject var model: ChatThreadModel

    @State private var showsAttachmentOptions = false
    @State private var showsPhotoPicker = false
    @State private var showsFileImporter = false
    @FocusState private var isFocused: Bool
    @Environment(\.feedDeskLocalizer) private var t
    @Environment(\.feedDeskAppearance) private var appearance

    var body: some View {
        VStack(spacing: 8) {
            if !model.attachments.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(model.attachments) { attachment in
                            AttachmentPreview(attachment: attachment) { model.removeAttachment(attachment) }
                        }
                    }
                    .padding(.horizontal, 12)
                }
            }
            if model.attachmentFailed {
                Text(t("chat.attachmentFailed"))
                    .font(appearance.font(.footnote))
                    .foregroundColor(.red)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 12)
            }
            HStack(alignment: .bottom, spacing: 8) {
                attachButton
                ComposerTextField(placeholder: t("chat.placeholder"), text: $model.draft)
                    .feedDeskTextColor()
                    .focused($isFocused)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(RoundedRectangle(cornerRadius: appearance.radius(18), style: .continuous).fill(appearance.surface))
                    .overlay(RoundedRectangle(cornerRadius: appearance.radius(18), style: .continuous).stroke(appearance.border, lineWidth: 0.5))
                Button(action: model.send) {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.system(size: 32))
                        .foregroundColor(model.canSend ? appearance.primary : appearance.mutedText(or: Color(.tertiaryLabel)))
                }
                .disabled(!model.canSend)
                .accessibilityLabel(t("action.send"))
                .frame(minWidth: 44, minHeight: 44)
            }
            .padding(.horizontal, 10)
        }
        .padding(.vertical, 8)
        .background(appearance.background(or: .systemBackground).ignoresSafeArea(edges: .bottom))
        .fileImporter(isPresented: $showsFileImporter, allowedContentTypes: [.pdf], allowsMultipleSelection: false) { result in
            if case .success(let urls) = result, let url = urls.first {
                model.addDocument(at: url)
            }
        }
        .photoPicker(isPresented: $showsPhotoPicker, limit: photoLimit, onPick: model.addImages)
    }

    private var photoLimit: Int {
        max(1, ChatThreadModel.maxAttachments - model.attachments.count)
    }

    private var attachButton: some View {
        iconButton(symbol: "paperclip", label: t("chat.attach")) { showsAttachmentOptions = true }
            .disabled(!model.canAddAttachment)
            .confirmationDialog(t("chat.attach"), isPresented: $showsAttachmentOptions, titleVisibility: .hidden) {
                if model.screenshot != nil {
                    Button(t("screenshot.add"), action: model.addScreenshot)
                }
                Button(t("chat.attachPhoto")) { showsPhotoPicker = true }
                Button(t("chat.attachPdf")) { showsFileImporter = true }
                Button(t("action.cancel"), role: .cancel) {}
            }
    }

    private func iconButton(symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(appearance.font(.title3))
                .foregroundColor(appearance.primary)
                .frame(minWidth: 36, minHeight: 44)
        }
        .accessibilityLabel(label)
    }
}

private struct ComposerTextField: View {
    let placeholder: String
    @Binding var text: String

    var body: some View {
        if #available(iOS 16.0, *) {
            TextField(placeholder, text: $text, axis: .vertical)
                .lineLimit(1...5)
                .accessibilityLabel(placeholder)
        } else {
            TextField(placeholder, text: $text)
                .accessibilityLabel(placeholder)
        }
    }
}

private struct AttachmentPreview: View {
    let attachment: ComposerAttachment
    let remove: () -> Void

    @Environment(\.feedDeskLocalizer) private var t
    @Environment(\.feedDeskAppearance) private var appearance

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Group {
                if let preview = attachment.preview {
                    Image(uiImage: preview)
                        .resizable()
                        .scaledToFill()
                } else {
                    VStack(spacing: 4) {
                        Image(systemName: "doc.richtext")
                            .font(appearance.font(.title2))
                        Text(attachment.upload.fileName)
                            .font(appearance.font(.caption2))
                            .lineLimit(1)
                    }
                    .padding(4)
                    .foregroundColor(appearance.mutedText)
                    .background(appearance.subtleFill)
                }
            }
            .frame(width: 64, height: 64)
            .clipShape(RoundedRectangle(cornerRadius: appearance.radius(10), style: .continuous))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(attachment.upload.fileName)
            Button(action: remove) {
                Image(systemName: "xmark.circle.fill")
                    .font(appearance.font(.body))
                    .foregroundColor(.white)
                    .background(Circle().fill(Color.black.opacity(0.6)))
            }
            .offset(x: 6, y: -6)
            .accessibilityLabel(t("screenshot.remove"))
        }
        .padding(.top, 6)
    }
}

private extension View {
    @ViewBuilder
    func photoPicker(isPresented: Binding<Bool>, limit: Int, onPick: @escaping ([UIImage]) -> Void) -> some View {
        if #available(iOS 16.0, *) {
            modifier(ModernPhotoPicker(isPresented: isPresented, limit: limit, onPick: onPick))
        } else {
            sheet(isPresented: isPresented) {
                LegacyPhotoPicker(limit: limit, onPick: onPick)
            }
        }
    }
}

@available(iOS 16.0, *)
private struct ModernPhotoPicker: ViewModifier {
    @Binding var isPresented: Bool
    let limit: Int
    let onPick: ([UIImage]) -> Void

    @State private var selection: [PhotosPickerItem] = []

    func body(content: Content) -> some View {
        content
            .photosPicker(isPresented: $isPresented, selection: $selection, maxSelectionCount: limit, matching: .images)
            .onChange(of: selection) { items in
                guard !items.isEmpty else { return }
                selection = []
                Task {
                    var images: [UIImage] = []
                    for item in items {
                        if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) {
                            images.append(image)
                        }
                    }
                    onPick(images)
                }
            }
    }
}

private struct LegacyPhotoPicker: UIViewControllerRepresentable {
    let limit: Int
    let onPick: ([UIImage]) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onPick: onPick)
    }

    func makeUIViewController(context: Context) -> PHPickerViewController {
        var configuration = PHPickerConfiguration()
        configuration.filter = .images
        configuration.selectionLimit = limit
        let controller = PHPickerViewController(configuration: configuration)
        controller.delegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ controller: PHPickerViewController, context: Context) {}

    final class Coordinator: NSObject, PHPickerViewControllerDelegate {
        let onPick: ([UIImage]) -> Void

        init(onPick: @escaping ([UIImage]) -> Void) {
            self.onPick = onPick
        }

        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            picker.dismiss(animated: true)
            let providers = results.map(\.itemProvider).filter { $0.canLoadObject(ofClass: UIImage.self) }
            guard !providers.isEmpty else { return }
            let onPick = self.onPick
            let collector = ImageCollector(expected: providers.count) { images in
                DispatchQueue.main.async { onPick(images) }
            }
            for provider in providers {
                provider.loadObject(ofClass: UIImage.self) { object, _ in
                    collector.add(object as? UIImage)
                }
            }
        }
    }
}

private final class ImageCollector: @unchecked Sendable {
    private let lock = NSLock()
    private var images: [UIImage] = []
    private var remaining: Int
    private let completion: ([UIImage]) -> Void

    init(expected: Int, completion: @escaping ([UIImage]) -> Void) {
        remaining = expected
        self.completion = completion
    }

    func add(_ image: UIImage?) {
        lock.lock()
        if let image { images.append(image) }
        remaining -= 1
        let done = remaining == 0
        let result = images
        lock.unlock()
        if done { completion(result) }
    }
}
#endif
