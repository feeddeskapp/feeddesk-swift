import Foundation

package final class FeedDeskEngine: Sendable {
    package let recorder: ContextRecorder
    package let sessions: SessionManager
    private let api: APIClient
    private let identity: IdentityStore
    private let configStore: ConfigStore
    private let environment: @Sendable () -> ClientEnvironment
    private let builder = FeedbackPayloadBuilder()
    private let realtimeTransport: WebSocketTransport
    private let realtimeStorage = Locked<ChatRealtimeService?>(nil)
    private let sessionObservers: Locked<[@Sendable (String) -> Void]>

    package let board: BoardServicing
    package let chat: ChatServicing
    package let inbox: InboxServicing
    package let devices: DeviceServicing
    package let push: PushRegistrar
    package let retention: RetentionServicing
    package let myFeedback: MyFeedbackServicing
    package let purchases: PurchaseLinker
    package let crashes: CrashJournal

    package init(
        key: String,
        apiURL: URL,
        recorder: ContextRecorder,
        profile: @escaping @Sendable () -> UserProfile,
        environment: @escaping @Sendable () -> ClientEnvironment,
        session: URLSession,
        secureStorage: SecureStorage,
        cacheStorage: SecureStorage,
        realtimeTransport: WebSocketTransport = URLSessionWebSocketTransport()
    ) {
        let identity = IdentityStore(secure: secureStorage, cache: cacheStorage)
        let configStore = ConfigStore(identity: identity)
        let api = APIClient(baseURL: apiURL, key: key, session: session) { environment().language }
        self.recorder = recorder
        self.crashes = CrashJournal(store: identity, recorder: recorder)
        self.identity = identity
        self.configStore = configStore
        self.environment = environment
        self.api = api
        let sessionObservers = Locked<[@Sendable (String) -> Void]>([])
        self.sessionObservers = sessionObservers
        let sessions = SessionManager(
            api: api,
            identity: identity,
            profile: profile,
            environment: environment,
            onConfig: { configStore.update($0) },
            onSession: { endUserId in
                for observer in sessionObservers.value {
                    observer(endUserId)
                }
            }
        )
        self.sessions = sessions
        self.realtimeTransport = realtimeTransport
        let client = AuthorizedClient(api: api, sessions: sessions)
        self.board = BoardService(client: client)
        self.chat = ChatService(client: client)
        self.inbox = InboxService(client: client)
        let devices = DeviceService(client: client)
        self.devices = devices
        self.push = PushRegistrar(devices: devices, store: identity, environment: environment)
        let retention = RetentionService(client: client)
        self.retention = retention
        self.myFeedback = MyFeedbackService(client: client)
        self.purchases = PurchaseLinker(client: client, sessions: sessions, ledger: PurchaseLinkLedger(store: identity))
    }

    package func observeSession(_ observer: @escaping @Sendable (String) -> Void) {
        sessionObservers.withLock { $0.append(observer) }
    }

    package var purchaseAccountToken: UUID? {
        identity.currentEndUserId().flatMap(UUID.init(uuidString:))
    }

    package var realtime: ChatRealtimeService {
        realtimeStorage.withLock { stored in
            if let stored { return stored }
            let created = ChatRealtimeService(
                origin: api.origin,
                key: api.publishableKey,
                sessions: sessions,
                transport: realtimeTransport
            )
            stored = created
            return created
        }
    }

    package var currentEnvironment: ClientEnvironment {
        environment()
    }

    package var store: IdentityStore {
        identity
    }

    package func sendChatMessage(body: String?, attachmentIds: [String], device: DeviceSnapshot, screen: String?) async throws -> ChatMessage {
        let maskingEnabled = configStore.current?.piiMaskingEnabled ?? true
        let crash = recorder.previousCrash
        let context = builder.buildContext(device: device, screen: screen, environment: environment(), maskingEnabled: maskingEnabled)
        let logs = builder.maskLogs(recorder.snapshot(), maskingEnabled: maskingEnabled)
        let message = try await chat.send(body: body, attachmentIds: attachmentIds, context: context, logs: logs)
        crashes.markSent(crash)
        return message
    }

    package static func defaultSession() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 30
        configuration.timeoutIntervalForResource = 120
        configuration.waitsForConnectivity = false
        return URLSession(configuration: configuration)
    }

    package var remoteConfig: RemoteConfig? {
        configStore.current
    }

    package func observeConfig(_ observer: @escaping @Sendable (RemoteConfig) -> Void) {
        configStore.observe(observer)
    }

    package func warmUp() async {
        do {
            let token = try await sessions.token()
            guard await !sessions.hasIdentifiedInProcess else { return }
            let config = try await api.fetchConfig(token: token)
            configStore.update(config)
        } catch {
            return
        }
    }

    package func refreshIdentity() {
        let sessions = self.sessions
        Task.detached(priority: .utility) {
            _ = try? await sessions.token()
        }
    }

    package func reset() {
        let previousSession = identity.loadSession()?.token
        let pushToken = push.storedToken
        identity.rotateAnonymousId()
        crashes.clear()
        let sessions = self.sessions
        let api = self.api
        let push = self.push
        Task.detached(priority: .utility) {
            if let previousSession, let pushToken {
                let _: EmptyBody? = try? await api.send(.delete, "push-token", body: PushTokenRemoval(token: pushToken.token), token: previousSession)
            }
            await sessions.reset()
            if pushToken != nil {
                try? await push.registerStoredToken()
            }
        }
    }

    @discardableResult
    package func submit(_ draft: FeedbackDraft) async throws -> FeedbackResponse {
        let api = self.api
        var attachmentIds: [String] = []
        if let attachment = draft.attachment {
            let uploaded = try await sessions.authorized { token in
                try await api.uploadAttachment(attachment, token: token)
            }
            attachmentIds.append(uploaded.id)
        }
        let crash = recorder.previousCrash
        let request = builder.build(
            draft: draft,
            attachmentIds: attachmentIds,
            environment: environment(),
            logs: recorder.snapshot(),
            maskingEnabled: configStore.current?.piiMaskingEnabled ?? true
        )
        let response = try await sessions.authorized { token in
            try await api.submitFeedback(request, token: token)
        }
        crashes.markSent(crash)
        return response
    }
}
