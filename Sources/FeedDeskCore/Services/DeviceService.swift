import Foundation

package protocol DeviceServicing: Sendable {
    func register(token: String, sandbox: Bool, locale: String?, timezone: String?) async throws
    func remove(token: String) async throws
    func setMarketingOptIn(_ optIn: Bool) async throws -> PreferencesResponse
    func preferences() async throws -> PreferencesResponse
}

package struct DeviceService: DeviceServicing {
    private let client: AuthorizedRequesting

    package init(client: AuthorizedRequesting) {
        self.client = client
    }

    package func register(token: String, sandbox: Bool, locale: String?, timezone: String?) async throws {
        let _: EmptyBody = try await client.send(.post, "push-token", body: PushTokenRequest(
            token: token,
            platform: "ios",
            provider: "apns",
            sandbox: sandbox,
            locale: locale,
            timezone: timezone
        ))
    }

    package func remove(token: String) async throws {
        let _: EmptyBody = try await client.send(.delete, "push-token", body: PushTokenRemoval(token: token))
    }

    package func preferences() async throws -> PreferencesResponse {
        try await client.get("preferences")
    }

    package func setMarketingOptIn(_ optIn: Bool) async throws -> PreferencesResponse {
        try await client.send(.patch, "preferences", body: PreferencesRequest(marketingOptIn: optIn))
    }
}
