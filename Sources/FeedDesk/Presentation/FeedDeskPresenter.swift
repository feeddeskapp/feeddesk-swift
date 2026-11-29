#if canImport(UIKit)
import FeedDeskCore
import SwiftUI
import UIKit

@MainActor
final class FeedDeskPresenter: ObservableObject {
    static let shared = FeedDeskPresenter()

    @Published private(set) var remoteConfig: RemoteConfig?
    @Published private(set) var isSheetVisible = false
    @Published private(set) var isSurveyVisible = false
    @Published var inbox: InboxCenter?
    var shakeOverride: Bool?
    var openOnScreenshot = false

    private var activated = false
    private var boundEngine: ObjectIdentifier?
    private weak var host: UIViewController?
    private var sheetContext: FeedDeskSheetContext?
    @Published private(set) var windowTabs = FeedDeskWindowTabState()
    private weak var surveyHost: UIViewController?
    private var cachedLocalizer: (language: String, localizer: Localizer)?
    private var observers: [NSObjectProtocol] = []

    private init() {}

    var isShakeEnabled: Bool {
        shakeOverride ?? remoteConfig?.shakeToOpen ?? true
    }

    var isPresenting: Bool {
        host?.presentingViewController != nil
    }

    var localizer: Localizer {
        let language = FeedDesk.runtime?.options.language ?? Locale.preferredLanguages.first ?? LocaleResolver.primaryFallback
        if let cachedLocalizer, cachedLocalizer.language == language {
            return cachedLocalizer.localizer
        }
        let localizer = FeedDeskStrings.localizer(for: language)
        cachedLocalizer = (language, localizer)
        return localizer
    }

    var appearance: FeedDeskAppearance {
        let options = FeedDesk.runtime?.options
        return FeedDeskAppearance(
            localBrandHex: options?.brandColorHex,
            projectBrandHex: remoteConfig?.project?.brandColor,
            theme: options?.theme ?? remoteConfig?.theme ?? .auto,
            remote: remoteConfig?.appearance ?? .empty
        )
    }

    func activate() {
        bindEngine()
        guard !activated else { return }
        activated = true
        ShakeDetector.install()
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: .feedDeskDeviceDidShake, object: nil, queue: .main) { _ in
            Task { @MainActor in FeedDeskPresenter.shared.handleShake() }
        })
        observers.append(center.addObserver(forName: UIApplication.userDidTakeScreenshotNotification, object: nil, queue: .main) { _ in
            Task { @MainActor in FeedDeskPresenter.shared.handleUserScreenshot() }
        })
        scheduleWarmUp()
    }

    func bindEngine() {
        guard let engine = FeedDesk.engine else { return }
        let identifier = ObjectIdentifier(engine)
        guard boundEngine != identifier else { return }
        boundEngine = identifier
        remoteConfig = engine.remoteConfig
        engine.observeConfig { config in
            Task { @MainActor in
                FeedDeskPresenter.shared.remoteConfig = config
            }
        }
        if activated {
            scheduleWarmUp()
        }
    }

    var availableTabs: [FeedDeskTab] {
        let tabs = remoteConfig?.visibleTabs ?? [.feedback]
        return tabs.isEmpty ? [.feedback] : tabs
    }

    func present(_ type: FeedbackType?) {
        present(destination: .tab(.feedback), feedbackType: type)
    }

    func present(destination: FeedDeskDestination, feedbackType: FeedbackType? = nil, scope: FeedDeskTabScope = .unrestricted) {
        guard FeedDesk.engine != nil else {
            print("[FeedDesk] FeedDesk.configure(key:) must be called before FeedDesk.show().")
            return
        }
        bindEngine()
        if case .survey(let id) = destination {
            if let id {
                presentSurvey(id: id)
            } else {
                Task { await FeedDeskCenter.shared.checkPendingSurvey(force: true) }
            }
            return
        }
        if case .offer = destination {
            return
        }
        if isPresenting, let sheetContext {
            if let feedbackType {
                sheetContext.feedback.choose(feedbackType)
            }
            windowTabs.show(scope)
            sheetContext.navigator.route(to: destination, availableTabs: resolveTabs(scope))
            return
        }
        guard
            !isPresenting,
            let hubs = FeedDeskCenter.shared.hubs(),
            let window = WindowEnvironment.keyWindow(),
            let presenter = WindowEnvironment.topViewController(in: window)
        else { return }

        let engine = hubs.engine
        let screenshot = WindowEnvironment.screenshot(of: window)
        let device = WindowEnvironment.deviceSnapshot(window: window)
        let screen = FeedDesk.recorder.currentScreen
        let appearance = self.appearance
        let localizer = self.localizer
        let feedback = FeedbackFlowModel(
            engine: engine,
            initialType: feedbackType,
            screenshot: screenshot,
            device: device,
            screen: screen,
            asksForEmail: FeedDesk.profile.value.email == nil
        )
        let navigator = FeedDeskNavigator(selectedTab: availableTabs.first ?? .feedback)
        navigator.route(to: destination, availableTabs: resolveTabs(scope))
        let context = FeedDeskSheetContext(
            hubs: hubs,
            navigator: navigator,
            feedback: feedback,
            screenshot: screenshot,
            device: device,
            screen: screen
        )
        let root = FeedDeskSheetView(context: context) { [weak self] in
            self?.dismiss()
        }
        .feedDeskEnvironment(localizer: localizer, appearance: appearance)

        let controller = FeedDeskHostingController(rootView: root)
        controller.onDisappear = { [weak self] in
            self?.sheetDidDisappear()
        }
        controller.modalPresentationStyle = .pageSheet
        controller.overrideUserInterfaceStyle = appearance.theme.interfaceStyle
        if let sheet = controller.sheetPresentationController {
            sheet.detents = [.large()]
            sheet.prefersGrabberVisible = true
        }
        host = controller
        sheetContext = context
        windowTabs.show(scope)
        isSheetVisible = true
        presenter.present(controller, animated: true)
        if remoteConfig == nil {
            Task.detached(priority: .userInitiated) { await engine.warmUp() }
        }
    }

    func presentSurvey(_ survey: RetentionSurvey) {
        presentSurvey { engine, submit in
            SurveyModel(survey: survey, service: engine.retention, submitFeature: submit)
        }
    }

    func presentSurvey(id: String) {
        FeedDeskCenter.shared.markSurveyHandled(id)
        presentSurvey { engine, submit in
            SurveyModel(surveyId: id, service: engine.retention, submitFeature: submit)
        }
    }

    private func presentSurvey(makeModel: (FeedDeskEngine, @escaping (String) async throws -> Void) -> SurveyModel) {
        guard
            surveyHost == nil,
            let hubs = FeedDeskCenter.shared.hubs(),
            let window = WindowEnvironment.keyWindow(),
            let presenter = WindowEnvironment.topViewController(in: window)
        else { return }
        let engine = hubs.engine
        let device = WindowEnvironment.deviceSnapshot(window: window)
        let screen = FeedDesk.recorder.currentScreen
        let model = makeModel(engine) { text in
            let title = String(text.prefix(80))
            try await engine.submit(FeedbackDraft(type: .feature, message: text, title: title, device: device, screen: screen))
        }
        let root = SurveyView(
            model: model,
            offers: hubs.offers,
            onClose: { [weak self] in self?.dismissSurvey() },
            onReportBug: { [weak self] in self?.dismissSurvey { self?.present(destination: .tab(.feedback), feedbackType: .bug) } },
            onOpenChat: { [weak self] in self?.dismissSurvey { self?.present(destination: .conversation(nil)) } }
        )
        presentRetentionSheet(root, from: presenter)
    }

    func presentOffer(_ offer: FeedDeskOffer?) {
        guard let offer, FeedDesk.engine != nil else { return }
        bindEngine()
        guard let engine = FeedDeskCenter.shared.hubs()?.engine else { return }
        if let config = engine.remoteConfig {
            guard config.retentionEnabled else { return }
            showOffer(offer)
            return
        }
        Task {
            await engine.warmUp()
            guard engine.remoteConfig?.retentionEnabled == true else { return }
            FeedDeskPresenter.shared.showOffer(offer)
        }
    }

    private func showOffer(_ offer: FeedDeskOffer) {
        guard
            surveyHost == nil,
            let hubs = FeedDeskCenter.shared.hubs(),
            let window = WindowEnvironment.keyWindow(),
            let presenter = WindowEnvironment.topViewController(in: window)
        else { return }
        let root = OfferSheetView(offer: offer, offers: hubs.offers) { [weak self] in
            self?.dismissSurvey()
        }
        presentRetentionSheet(root, from: presenter)
    }

    private func presentRetentionSheet<Content: View>(_ content: Content, from presenter: UIViewController) {
        let appearance = self.appearance
        let root = content.feedDeskEnvironment(localizer: localizer, appearance: appearance)
        let controller = FeedDeskHostingController(rootView: root)
        controller.onDisappear = { [weak self] in
            self?.surveyHost = nil
            self?.isSurveyVisible = false
        }
        controller.modalPresentationStyle = .pageSheet
        controller.overrideUserInterfaceStyle = appearance.theme.interfaceStyle
        if let sheet = controller.sheetPresentationController {
            sheet.detents = [.large()]
            sheet.prefersGrabberVisible = true
        }
        surveyHost = controller
        isSurveyVisible = true
        presenter.present(controller, animated: true)
    }

    func dismissSurvey(then completion: (() -> Void)? = nil) {
        guard let surveyHost else {
            completion?()
            return
        }
        surveyHost.dismiss(animated: true) {
            completion?()
        }
        self.surveyHost = nil
        isSurveyVisible = false
    }

    func open(_ item: InboxItem) {
        FeedDeskCenter.shared.hubs()?.inbox.markSeen(ids: [item.id])
        let destination = item.link?.destination ?? (item.kind == "offer" ? .offer(nil) : .home)
        if case .offer = destination {
            presentOffer(item.offer)
            return
        }
        present(destination: destination)
    }

    func dismiss() {
        host?.dismiss(animated: true)
        sheetDidDisappear()
    }

    private func resolveTabs(_ scope: FeedDeskTabScope) -> [FeedDeskTab] {
        guard remoteConfig != nil else {
            return scope.resolve(visible: FeedDeskTab.allCases).tabs
        }
        let resolution = scope.resolve(visible: availableTabs)
        if resolution.fellBack {
            let requested = scope.requested?.map(\.rawValue).joined(separator: ", ") ?? ""
            print("[FeedDesk] None of the requested tabs (\(requested)) are enabled for this project; showing all visible tabs.")
        }
        return resolution.tabs
    }

    private func sheetDidDisappear() {
        host = nil
        sheetContext = nil
        windowTabs.close()
        isSheetVisible = false
    }

    private func handleShake() {
        guard isShakeEnabled, !isPresenting else { return }
        present(nil)
    }

    private func handleUserScreenshot() {
        guard openOnScreenshot, !isPresenting else { return }
        present(.bug)
    }

    private func scheduleWarmUp() {
        guard let engine = FeedDesk.engine else { return }
        Task.detached(priority: .utility) {
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            await engine.warmUp()
            await MainActor.run {
                FeedDeskCenter.shared.startDeferredWork()
            }
        }
    }
}

final class FeedDeskHostingController<Content: View>: UIHostingController<Content> {
    var onDisappear: (() -> Void)?

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        if isBeingDismissed || presentingViewController == nil {
            onDisappear?()
        }
    }
}

private extension FeedDeskTheme {
    var interfaceStyle: UIUserInterfaceStyle {
        switch self {
        case .light: return .light
        case .dark: return .dark
        case .auto: return .unspecified
        }
    }
}
#endif
