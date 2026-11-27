#if canImport(UIKit)
import FeedDeskCore
import SwiftUI
import UIKit

@MainActor
final class FeedDeskCenter {
    static let shared = FeedDeskCenter()

    struct Hubs {
        let engine: FeedDeskEngine
        let chat: ChatHub
        let inbox: InboxCenter
        let offers: OfferCoordinator
    }

    private var current: Hubs?
    private var observers: [NSObjectProtocol] = []
    private var didStartDeferredWork = false
    private var handledSurveys: Set<String> = []
    private var lastSurveyCheck: Date?

    private init() {}

    func hubs() -> Hubs? {
        guard let engine = FeedDesk.engine else { return nil }
        if let current, current.engine === engine {
            return current
        }
        let chat = ChatHub(engine: engine)
        let inbox = InboxCenter(service: engine.inbox)
        chat.onTeamMessage = { [weak inbox] _ in
            Task {
                try? await Task.sleep(nanoseconds: 800_000_000)
                await inbox?.refresh(force: true)
            }
        }
        let hubs = Hubs(engine: engine, chat: chat, inbox: inbox, offers: OfferCoordinator(tracker: engine.offers))
        current = hubs
        FeedDeskUnreadCounter.shared.bind(chat: chat, inbox: inbox)
        FeedDeskPresenter.shared.inbox = inbox
        installLifecycleObservers()
        return hubs
    }

    func startDeferredWork() {
        guard let hubs = hubs() else { return }
        didStartDeferredWork = true
        Task {
            await hubs.inbox.refresh(force: true)
            if hubs.engine.remoteConfig?.chatEnabled == true {
                await hubs.chat.refresh()
            }
            await checkPendingSurvey()
            _ = try? await hubs.engine.push.refreshMarketingOptIn()
            MarketingPreferenceModel.shared.reload()
        }
    }

    func markSurveyHandled(_ id: String) {
        handledSurveys.insert(id)
    }

    func checkPendingSurvey(force: Bool = false) async {
        guard let hubs = current, hubs.engine.remoteConfig?.retentionEnabled == true, FeedDesk.profile.value.userId != nil else { return }
        if !force, let lastSurveyCheck, Date().timeIntervalSince(lastSurveyCheck) < 60 { return }
        lastSurveyCheck = Date()
        guard
            let survey = try? await hubs.engine.retention.pendingSurvey(),
            !handledSurveys.contains(survey.id),
            !FeedDeskPresenter.shared.isSheetVisible
        else { return }
        handledSurveys.insert(survey.id)
        FeedDeskPresenter.shared.presentSurvey(survey)
    }

    func identityDidChange(reset: Bool) {
        guard didStartDeferredWork, let hubs = hubs() else { return }
        if reset {
            hubs.chat.clear()
            hubs.inbox.clear()
        }
        let push = hubs.engine.push
        Task {
            if !reset {
                try? await push.registerStoredToken()
            }
            await hubs.inbox.refresh(force: true)
            if hubs.engine.remoteConfig?.chatEnabled == true {
                await hubs.chat.refresh()
            }
            hubs.chat.reconnect()
            await checkPendingSurvey(force: true)
        }
    }

    private func installLifecycleObservers() {
        guard observers.isEmpty else { return }
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { _ in
            Task { @MainActor in FeedDeskCenter.shared.current?.chat.applicationDidEnterBackground() }
        })
        observers.append(center.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main) { _ in
            Task { @MainActor in FeedDeskCenter.shared.applicationWillEnterForeground() }
        })
    }

    private func applicationWillEnterForeground() {
        guard let hubs = current else { return }
        hubs.chat.applicationWillEnterForeground()
        Task {
            await hubs.inbox.refresh()
            await checkPendingSurvey()
        }
    }
}
#endif
