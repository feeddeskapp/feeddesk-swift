@_exported import FeedDeskCore
import Foundation

public struct FeedDeskOptions: Sendable {
    public var language: String?
    public var theme: FeedDeskTheme?
    public var brandColorHex: String?
    public var autoLinkPurchases: Bool
    public var captureCrashes: Bool

    public init(
        language: String? = nil,
        theme: FeedDeskTheme? = nil,
        brandColorHex: String? = nil,
        autoLinkPurchases: Bool = true,
        captureCrashes: Bool = true
    ) {
        self.language = language
        self.theme = theme
        self.brandColorHex = brandColorHex
        self.autoLinkPurchases = autoLinkPurchases
        self.captureCrashes = captureCrashes
    }
}

public enum FeedDesk {
    public static let sdkName = "feeddesk-swift"
    public static let sdkVersion = "0.6.0"
    public static let defaultAPIURL = URL(string: "https://api.feeddesk.app")!

    package struct Runtime: Sendable {
        package let engine: FeedDeskEngine
        package let options: FeedDeskOptions
    }

    package static let recorder = ContextRecorder()
    package static let profile = Locked(UserProfile())
    private static let runtimeStorage = Locked<Runtime?>(nil)
    #if canImport(MetricKit) && os(iOS)
    private static let crashObserver = Locked<CrashDiagnosticsObserver?>(nil)
    #endif
    private static let purchaseObserver = Locked<StoreKitPurchaseObserver?>(nil)

    package static var runtime: Runtime? { runtimeStorage.value }
    package static var engine: FeedDeskEngine? { runtime?.engine }

    public static func configure(key: String, apiURL: URL = defaultAPIURL, options: FeedDeskOptions = FeedDeskOptions()) {
        let sdk = SDKInfo(name: sdkName, version: sdkVersion)
        let language = options.language
        let engine = FeedDeskEngine(
            key: key,
            apiURL: apiURL,
            recorder: recorder,
            profile: { profile.value },
            environment: {
                ClientEnvironment.current(sdk: sdk, language: language, effectiveLanguage: FeedDeskStrings.effectiveLanguage(for: language))
            },
            session: FeedDeskEngine.defaultSession(),
            secureStorage: KeychainWithFallbackStorage(),
            cacheStorage: UserDefaultsStorage()
        )
        runtimeStorage.withLock { $0 = Runtime(engine: engine, options: options) }
        startPurchaseObserver(engine: engine, enabled: options.autoLinkPurchases)
        startCrashObserver(journal: engine.crashes, enabled: options.captureCrashes)
        #if canImport(UIKit)
        Task { @MainActor in
            FeedDeskPresenter.shared.bindEngine()
        }
        #endif
    }

    public static func identify(
        userId: String? = nil,
        email: String? = nil,
        name: String? = nil,
        traits: [String: FeedDeskValue] = [:],
        revenueCatAppUserId: String? = nil,
        adaptyProfileId: String? = nil
    ) {
        profile.withLock { profile in
            profile.userId = userId
            profile.email = email
            profile.name = name
            profile.setTraits(traits)
            profile.revenueCatAppUserId = revenueCatAppUserId
            profile.adaptyProfileId = adaptyProfileId
        }
        engine?.refreshIdentity()
        notifyIdentityChange(reset: false)
    }

    public static func reset() {
        profile.withLock { $0 = UserProfile() }
        engine?.reset()
        notifyIdentityChange(reset: true)
    }

    public static func setMarketingOptIn(_ optIn: Bool) {
        #if canImport(UIKit)
        Task { @MainActor in
            MarketingPreferenceModel.shared.set(optIn)
        }
        #else
        profile.withLock { $0.marketingOptIn = optIn }
        guard let push = engine?.push else { return }
        Task { try? await push.setMarketingOptIn(optIn) }
        #endif
    }

    public static var marketingOptIn: Bool? {
        engine?.push.marketingOptIn ?? profile.value.marketingOptIn
    }

    public static func setPushToken(_ deviceToken: Data, sandbox: Bool? = nil) {
        guard let push = engine?.push else { return }
        let isSandbox = sandbox ?? APNsEnvironment.isSandbox
        Task.detached(priority: .utility) {
            try? await push.register(deviceToken: deviceToken, sandbox: isSandbox)
        }
    }

    public static func removePushToken() {
        guard let push = engine?.push else { return }
        Task.detached(priority: .utility) {
            try? await push.removeToken()
        }
    }

    public static func linkPurchase(store: FeedDeskPurchaseStore, id: String) {
        guard let purchases = engine?.purchases else { return }
        Task.detached(priority: .utility) {
            await purchases.link(store: store, id: id)
        }
    }

    public static var purchaseAccountToken: UUID? {
        engine?.purchaseAccountToken
    }

    private static func startPurchaseObserver(engine: FeedDeskEngine, enabled: Bool) {
        let observer = enabled ? StoreKitPurchaseObserver(linker: engine.purchases) : nil
        let previous = purchaseObserver.withLock { stored -> StoreKitPurchaseObserver? in
            let old = stored
            stored = observer
            return old
        }
        previous?.stop()
        guard let observer else { return }
        engine.observeSession { _ in observer.refresh() }
        if engine.store.currentEndUserId() != nil {
            observer.refresh()
        }
    }

    private static func startCrashObserver(journal: CrashJournal, enabled: Bool) {
        #if canImport(MetricKit) && os(iOS)
        let observer = enabled ? CrashDiagnosticsObserver(journal: journal) : nil
        let previous = crashObserver.withLock { stored -> CrashDiagnosticsObserver? in
            let old = stored
            stored = observer
            return old
        }
        previous?.stop()
        guard let observer else { return }
        Task.detached(priority: .utility) {
            journal.restore()
            observer.start()
        }
        #endif
    }

    private static func notifyIdentityChange(reset: Bool) {
        #if canImport(UIKit)
        Task { @MainActor in
            FeedDeskCenter.shared.identityDidChange(reset: reset)
        }
        #endif
    }

    public static func log(_ message: String, level: FeedDeskLogLevel = .info) {
        recorder.log(message, level: level)
    }

    public static func recordError(_ error: Error, file: String = #fileID, line: Int = #line, function: String = #function) {
        let callStack = Array(Thread.callStackSymbols.dropFirst())
        recorder.log(ErrorDescription.text(for: error, file: file, line: line, function: function, callStack: callStack), level: .error)
        recorder.breadcrumb(.log, ErrorDescription.summary(of: error), data: ["level": "error"])
    }

    public static func fatal(_ message: @autoclosure () -> String = String(), file: StaticString = #fileID, line: UInt = #line, function: String = #function) -> Never {
        let text = message()
        if let runtime, runtime.options.captureCrashes {
            runtime.engine.crashes.record(FatalNote(
                message: "Fatal error: \(text)",
                location: "\(function) (\(file):\(line))",
                callStack: Array(Thread.callStackSymbols.dropFirst())
            ))
        }
        fatalError(text, file: file, line: line)
    }

    public static func track(_ event: String, data: [String: FeedDeskValue] = [:]) {
        recorder.track(event, data: data)
    }

    public static func setScreen(_ name: String) {
        recorder.setScreen(name)
    }

    public static func captureNetwork(in configuration: URLSessionConfiguration) {
        FeedDeskNetworkProtocol.recorder = recorder
        var classes = configuration.protocolClasses ?? []
        guard !classes.contains(where: { $0 == FeedDeskNetworkProtocol.self }) else { return }
        classes.insert(FeedDeskNetworkProtocol.self, at: 0)
        configuration.protocolClasses = classes
    }
}

enum APNsEnvironment {
    static var isSandbox: Bool {
        #if targetEnvironment(simulator)
        return true
        #else
        guard
            let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
            let data = try? Data(contentsOf: url)
        else { return false }
        let text = String(decoding: data, as: UTF8.self)
        guard let range = text.range(of: "<key>aps-environment</key>") else { return false }
        let tail = text[range.upperBound...].prefix(80)
        return tail.contains("development")
        #endif
    }
}
