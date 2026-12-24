#if canImport(UIKit)
import PhotosUI
import SwiftUI
import UIKit

extension View {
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
