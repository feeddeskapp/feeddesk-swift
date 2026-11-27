#if canImport(UIKit)
import ObjectiveC
import UIKit

extension Notification.Name {
    static let feedDeskDeviceDidShake = Notification.Name("com.feeddesk.sdk.deviceDidShake")
}

@MainActor
enum ShakeDetector {
    private static var installed = false

    static func install() {
        guard !installed else { return }
        installed = true
        let windowClass: AnyClass = UIWindow.self
        let originalSelector = #selector(UIResponder.motionEnded(_:with:))
        let swizzledSelector = #selector(UIWindow.feedDesk_motionEnded(_:with:))
        guard
            let originalMethod = class_getInstanceMethod(windowClass, originalSelector),
            let swizzledMethod = class_getInstanceMethod(windowClass, swizzledSelector)
        else { return }
        let added = class_addMethod(
            windowClass,
            originalSelector,
            method_getImplementation(swizzledMethod),
            method_getTypeEncoding(swizzledMethod)
        )
        if added {
            class_replaceMethod(
                windowClass,
                swizzledSelector,
                method_getImplementation(originalMethod),
                method_getTypeEncoding(originalMethod)
            )
        } else {
            method_exchangeImplementations(originalMethod, swizzledMethod)
        }
    }
}

extension UIWindow {
    @objc dynamic func feedDesk_motionEnded(_ motion: UIEvent.EventSubtype, with event: UIEvent?) {
        if motion == .motionShake {
            NotificationCenter.default.post(name: .feedDeskDeviceDidShake, object: self)
        }
        feedDesk_motionEnded(motion, with: event)
    }
}
#endif
