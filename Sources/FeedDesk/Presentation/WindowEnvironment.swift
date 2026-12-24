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

    static func screenshot(behindSheetOf presenter: UIViewController) -> UIImage? {
        guard let window = presenter.view.window else { return nil }
        let bounds = window.bounds
        guard bounds.width > 0, bounds.height > 0 else { return nil }
        let views = visibleViews(endingAt: presenter, filling: bounds.size)
        let tintModes = views.map(\.tintAdjustmentMode)
        views.forEach { $0.tintAdjustmentMode = .normal }
        defer { zip(views, tintModes).forEach { $0.tintAdjustmentMode = $1 } }
        let format = UIGraphicsImageRendererFormat(for: window.traitCollection)
        format.opaque = true
        return UIGraphicsImageRenderer(bounds: bounds, format: format).image { _ in
            for view in views {
                let fills = view.bounds.size == bounds.size
                view.drawHierarchy(in: fills ? bounds : view.convert(view.bounds, to: window), afterScreenUpdates: true)
            }
        }
    }

    private static func visibleViews(endingAt presenter: UIViewController, filling size: CGSize) -> [UIView] {
        var views: [UIView] = []
        var current: UIViewController? = presenter
        while let controller = current {
            if controller.view.window != nil {
                views.insert(controller.view, at: 0)
            }
            if controller.view.bounds.size == size { break }
            current = controller.presentingViewController
        }
        return views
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
