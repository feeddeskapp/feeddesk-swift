import CryptoKit
import Foundation

package actor SessionManager {
    private static let expiryLeeway: TimeInterval = 60
    private static let defaultLifetime: TimeInterval = 30 * 24 * 60 * 60

    private let api: APIClient
    private let identity: IdentityStore
    private let profile: @Sendable () -> UserProfile
    private let environment: @Sendable () -> ClientEnvironment
    private let onConfig: @Sendable (RemoteConfig) -> Void
    private let onSession: @Sendable (String) -> Void
    private let now: @Sendable () -> Date

    private var session: StoredSession?
    private var didLoadSession = false
    private var pending: (fingerprint: String, task: Task<IdentifyResponse, Error>)?
    package private(set) var hasIdentifiedInProcess = false

    package init(
        api: APIClient,
        identity: IdentityStore,
        profile: @escaping @Sendable () -> UserProfile,
        environment: @escaping @Sendable () -> ClientEnvironment,
        onConfig: @escaping @Sendable (RemoteConfig) -> Void,
        onSession: @escaping @Sendable (String) -> Void = { _ in },
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.api = api
        self.identity = identity
        self.profile = profile
        self.environment = environment
        self.onConfig = onConfig
        self.onSession = onSession
        self.now = now
    }

    package func token() async throws -> String {
        if !didLoadSession {
            session = identity.loadSession()
            didLoadSession = true
        }
        let request = makeIdentifyRequest()
        let fingerprint = Self.fingerprint(of: request)
        if let session, session.fingerprint == fingerprint,
           session.expiresAt > now().addingTimeInterval(Self.expiryLeeway) {
            return session.token
        }
        if let pending, pending.fingerprint == fingerprint {
            return try await complete(pending.task, fingerprint: fingerprint)
        }
        let api = self.api
        let task = Task { try await api.identify(request) }
        pending = (fingerprint, task)
        return try await complete(task, fingerprint: fingerprint)
    }

    package func endUserId() async throws -> String? {
        _ = try await token()
        return session?.endUserId
    }

    package func authorized<Result: Sendable>(_ operation: @Sendable (String) async throws -> Result) async throws -> Result {
        let current = try await token()
        do {
            return try await operation(current)
        } catch FeedDeskError.sessionExpired {
            invalidate(token: current)
            return try await operation(try await token())
        }
    }

    package func invalidate(token: String) {
        guard session?.token == token else { return }
        session = nil
        identity.saveSession(nil)
    }

    package func reset() {
        pending?.task.cancel()
        pending = nil
        session = nil
        didLoadSession = true
        identity.saveSession(nil)
    }

    private func complete(_ task: Task<IdentifyResponse, Error>, fingerprint: String) async throws -> String {
        do {
            let response = try await task.value
            clearPending(task)
            let stored = StoredSession(
                token: response.token,
                expiresAt: Timestamp.date(from: response.expiresAt) ?? now().addingTimeInterval(Self.defaultLifetime),
                fingerprint: fingerprint,
                endUserId: response.endUserId
            )
            if session != stored {
                session = stored
                identity.saveSession(stored)
                hasIdentifiedInProcess = true
                onConfig(response.config)
                onSession(response.endUserId)
            }
            return response.token
        } catch {
            clearPending(task)
            throw error
        }
    }

    private func clearPending(_ task: Task<IdentifyResponse, Error>) {
        if pending?.task == task {
            pending = nil
        }
    }

    private func makeIdentifyRequest() -> IdentifyRequest {
        let environment = environment()
        let profile = profile()
        return IdentifyRequest(
            anonymousId: identity.anonymousId(),
            userId: profile.userId,
            email: profile.email,
            name: profile.name,
            traits: profile.traits.isEmpty ? nil : profile.traits,
            revenueCatAppUserId: profile.revenueCatAppUserId,
            adaptyProfileId: profile.adaptyProfileId,
            locale: environment.language,
            timezone: environment.timezone,
            country: environment.country,
            platform: environment.platform,
            appVersion: environment.appVersion,
            marketingOptIn: profile.marketingOptIn
        )
    }

    private static func fingerprint(of request: IdentifyRequest) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = (try? encoder.encode(request)) ?? Data()
        return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}
