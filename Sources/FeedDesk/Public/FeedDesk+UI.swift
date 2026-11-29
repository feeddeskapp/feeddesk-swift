#if canImport(UIKit)
import FeedDeskCore
import SwiftUI
import UIKit
import UserNotifications

extension FeedDesk {
    @MainActor
    public static func show(_ type: FeedbackType? = nil) {
        FeedDeskPresenter.shared.present(type)
    }

    @MainActor
    public static func show(tab: FeedDeskTab, exclusive: Bool = false) {
        FeedDeskPresenter.shared.present(destination: .tab(tab), scope: FeedDeskTabScope(requested: exclusive ? [tab] : nil))
    }

    @MainActor
    public static func show(tabs: [FeedDeskTab]) {
        let scope = FeedDeskTabScope(requested: tabs)
        FeedDeskPresenter.shared.present(destination: .tab(scope.requested?.first ?? .feedback), scope: scope)
    }

    @MainActor
    public static func openChat(conversationId: String? = nil) {
        FeedDeskPresenter.shared.present(destination: .conversation(conversationId))
    }

    @MainActor
    public static func dismiss() {
        FeedDeskPresenter.shared.dismiss()
    }

    @MainActor
    public static var shakeToOpen: Bool {
        get { FeedDeskPresenter.shared.isShakeEnabled }
        set { FeedDeskPresenter.shared.shakeOverride = newValue }
    }

    @MainActor
    public static var openOnScreenshot: Bool {
        get { FeedDeskPresenter.shared.openOnScreenshot }
        set { FeedDeskPresenter.shared.openOnScreenshot = newValue }
    }

    @MainActor
    public static var unreadCounter: FeedDeskUnreadCounter {
        FeedDeskUnreadCounter.shared
    }

    @MainActor
    public static var unreadCount: Int {
        FeedDeskUnreadCounter.shared.unreadCount
    }

    @MainActor
    @discardableResult
    public static func handleNotification(userInfo: [AnyHashable: Any]) -> Bool {
        guard let payload = FeedDeskNotificationPayload(userInfo: userInfo) else { return false }
        let inbox = FeedDeskCenter.shared.hubs()?.inbox
        if let messageId = payload.messageId {
            inbox?.markSeen(ids: [messageId])
        }
        let pending = payload.deepLink.flatMap { inbox?.item(matching: $0)?.offer }
        if let link = payload.deepLink {
            inbox?.markSeen(matching: link)
        }
        if case .offer = payload.destination {
            FeedDeskPresenter.shared.presentOffer(payload.offer ?? pending)
            return true
        }
        FeedDeskPresenter.shared.present(destination: payload.destination)
        return true
    }

    @MainActor
    @discardableResult
    public static func handleDeepLink(_ url: URL) -> Bool {
        guard let link = FeedDeskDeepLink(url: url) else { return false }
        if case .offer = link.destination {
            openOffer(link: link)
            return true
        }
        if let inbox = FeedDeskCenter.shared.hubs()?.inbox {
            inbox.markSeen(matching: link)
            Task {
                await inbox.refresh(force: true)
                inbox.markSeen(matching: link)
            }
        }
        FeedDeskPresenter.shared.present(destination: link.destination)
        return true
    }

    @MainActor
    private static func openOffer(link: FeedDeskDeepLink) {
        guard let inbox = FeedDeskCenter.shared.hubs()?.inbox else { return }
        if let offer = inbox.item(matching: link)?.offer {
            inbox.markSeen(matching: link)
            FeedDeskPresenter.shared.presentOffer(offer)
            return
        }
        Task {
            await inbox.refresh(force: true)
            let offer = inbox.item(matching: link)?.offer
            inbox.markSeen(matching: link)
            FeedDeskPresenter.shared.presentOffer(offer)
        }
    }

    @MainActor
    @discardableResult
    public static func requestPushAuthorization(options: UNAuthorizationOptions = [.alert, .badge, .sound]) async -> Bool {
        let granted = (try? await UNUserNotificationCenter.current().requestAuthorization(options: options)) ?? false
        if granted {
            UIApplication.shared.registerForRemoteNotifications()
        }
        return granted
    }
}

private struct FeedDeskRootModifier: ViewModifier {
    @ObservedObject private var presenter = FeedDeskPresenter.shared

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .top) {
                if let inbox = presenter.inbox {
                    InboxBannerHost(inbox: inbox, presenter: presenter)
                }
            }
            .onAppear {
                FeedDeskPresenter.shared.activate()
            }
            .onOpenURL { url in
                FeedDesk.handleDeepLink(url)
            }
    }
}

private struct FeedDeskScreenModifier: ViewModifier {
    let name: String

    func body(content: Content) -> some View {
        content.onAppear {
            FeedDesk.setScreen(name)
        }
    }
}

extension View {
    public func feedDesk() -> some View {
        modifier(FeedDeskRootModifier())
    }

    public func feedDeskScreen(_ name: String) -> some View {
        modifier(FeedDeskScreenModifier(name: name))
    }
}

public struct FeedDeskLauncherButton: View {
    @ObservedObject private var presenter: FeedDeskPresenter
    @ObservedObject private var unread: FeedDeskUnreadCounter
    private let type: FeedbackType?

    @MainActor
    public init(_ type: FeedbackType? = nil) {
        self.type = type
        self.presenter = FeedDeskPresenter.shared
        self.unread = FeedDeskUnreadCounter.shared
    }

    public var body: some View {
        if presenter.remoteConfig?.showLauncher ?? true {
            let label = presenter.localizer("launcher.label")
            Button {
                FeedDesk.show(type)
            } label: {
                Label(label, systemImage: "bubble.left.and.bubble.right.fill")
                    .font(presenter.appearance.font(.headline))
                    .padding(.horizontal, 18)
                    .padding(.vertical, 12)
                    .foregroundColor(presenter.appearance.onPrimary)
                    .background(Capsule().fill(presenter.appearance.primary))
                    .overlay(alignment: .topTrailing) {
                        if unread.unreadCount > 0 {
                            Text("\(unread.unreadCount)")
                                .font(presenter.appearance.font(.caption2).weight(.bold))
                                .foregroundColor(.white)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(presenter.appearance.accent))
                                .offset(x: 4, y: -6)
                        }
                    }
                    .shadow(color: .black.opacity(0.18), radius: 8, x: 0, y: 4)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(label)
            .accessibilityValue(unread.unreadCount > 0 ? presenter.localizer("a11y.unread", ["count": String(unread.unreadCount)]) : "")
            .environment(\.layoutDirection, presenter.localizer.layoutDirection)
        }
    }
}

public struct FeedDeskMarketingOptInToggle: View {
    @ObservedObject private var model: MarketingPreferenceModel
    @ObservedObject private var presenter: FeedDeskPresenter

    @MainActor
    public init() {
        model = MarketingPreferenceModel.shared
        presenter = FeedDeskPresenter.shared
    }

    public var body: some View {
        let t = presenter.localizer
        Toggle(isOn: Binding(get: { model.optIn }, set: { model.set($0) })) {
            VStack(alignment: .leading, spacing: 4) {
                Text(t("marketing.title"))
                    .font(presenter.appearance.font(.body))
                Text(t("marketing.description"))
                    .font(presenter.appearance.font(.footnote))
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .tint(presenter.appearance.primary)
        .disabled(model.isSaving)
        .accessibilityLabel(t("marketing.title"))
        .accessibilityHint(t("marketing.description"))
        .environment(\.layoutDirection, t.layoutDirection)
        .onAppear(perform: model.reload)
    }
}
#endif
