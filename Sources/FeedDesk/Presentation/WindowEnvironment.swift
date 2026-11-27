#if canImport(UIKit)
import FeedDeskCore
import UIKit

@MainActor
enum WindowEnvironment {
    static func keyWindow() -> UIWindow? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let ordered = scenes.filter { $0.activationState == .foregroundActive } + scenes.filter { $0.activationState != .foregroundActive }
        let windows = ordered.flatMap(\.windows)
        return windows.first(where: \.isKeyWindow) ?? windows.first
    }

    static func topViewController(in window: UIWindow) -> UIViewController? {
        var top = window.rootViewController
        while let presented = top?.presentedViewController, !presented.isBeingDismissed {
            top = presented
        }
        return top
    }

    static func screenshot(of window: UIWindow) -> UIImage? {
        let bounds = window.bounds
        guard bounds.width > 0, bounds.height > 0 else { return nil }
        let format = UIGraphicsImageRendererFormat(for: window.traitCollection)
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(bounds: bounds, format: format)
        return renderer.image { _ in
            window.drawHierarchy(in: bounds, afterScreenUpdates: false)
        }
    }

    static func deviceSnapshot(window: UIWindow?) -> DeviceSnapshot {
        var snapshot = DeviceSnapshot.current()
        snapshot.deviceModel = UIDevice.current.model
        snapshot.osVersion = UIDevice.current.systemVersion
        if let bounds = window?.bounds ?? window?.screen.bounds {
            snapshot.viewport = Viewport(width: Int(bounds.width.rounded()), height: Int(bounds.height.rounded()))
        }
        return snapshot
    }
}
#endif
