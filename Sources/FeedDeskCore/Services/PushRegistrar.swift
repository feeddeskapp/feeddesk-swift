import Foundation

package struct StoredPushToken: Codable, Sendable, Equatable {
    package var token: String
    package var sandbox: Bool
}

package final class PushRegistrar: Sendable {
    private static let tokenKey = "pushToken"
    private static let marketingKey = "marketingOptIn"

    private let devices: DeviceServicing
    private let store: IdentityStore
    private let environment: @Sendable () -> ClientEnvironment

    package init(devices: DeviceServicing, store: IdentityStore, environment: @escaping @Sendable () -> ClientEnvironment) {
        self.devices = devices
        self.store = store
        self.environment = environment
    }

    package var storedToken: StoredPushToken? {
        store.cachedValue(StoredPushToken.self, forKey: Self.tokenKey)
    }

    package var marketingOptIn: Bool? {
        store.cachedValue(Bool.self, forKey: Self.marketingKey)
    }

    package func register(deviceToken: Data, sandbox: Bool) async throws {
        let stored = StoredPushToken(token: PushTokenFormatter.hex(deviceToken), sandbox: sandbox)
        store.setCachedValue(stored, forKey: Self.tokenKey)
        try await send(stored)
    }

    package func registerStoredToken() async throws {
        guard let stored = storedToken else { return }
        try await send(stored)
    }

    package func removeToken() async throws {
        guard let stored = storedToken else { return }
        store.setCachedValue(Optional<StoredPushToken>.none, forKey: Self.tokenKey)
        try await devices.remove(token: stored.token)
    }

    @discardableResult
    package func setMarketingOptIn(_ optIn: Bool) async throws -> PreferencesResponse {
        let response = try await devices.setMarketingOptIn(optIn)
        store.setCachedValue(response.marketingOptIn, forKey: Self.marketingKey)
        return response
    }

    @discardableResult
    package func refreshMarketingOptIn() async throws -> Bool {
        let response = try await devices.preferences()
        store.setCachedValue(response.marketingOptIn, forKey: Self.marketingKey)
        return response.marketingOptIn
    }

    private func send(_ stored: StoredPushToken) async throws {
        let environment = environment()
        try await devices.register(token: stored.token, sandbox: stored.sandbox, locale: environment.locale, timezone: environment.timezone)
    }
}
