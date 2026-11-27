import FeedDesk
import SwiftUI
import UIKit
import UserNotifications

final class ExampleAppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        FeedDesk.setPushToken(deviceToken)
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        FeedDesk.log("Push registration failed: \(error.localizedDescription)", level: .warn)
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let userInfo = response.notification.request.content.userInfo
        Task { @MainActor in
            FeedDesk.handleNotification(userInfo: userInfo)
            completionHandler()
        }
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound])
    }
}

@main
struct ExampleApp: App {
    @UIApplicationDelegateAdaptor(ExampleAppDelegate.self) private var appDelegate

    init() {
        FeedDesk.configure(
            key: ExampleConfiguration.key,
            apiURL: ExampleConfiguration.apiURL,
            options: FeedDeskOptions(onOfferTapped: { offeringId in
                FeedDesk.log("Offer tapped: \(offeringId). Present your paywall here or add FeedDeskRevenueCat.", level: .info)
            })
        )
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .feedDesk()
        }
    }
}
