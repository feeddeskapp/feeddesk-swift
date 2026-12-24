import Foundation

package struct StoredSession: Codable, Sendable, Equatable {
    package var token: String
    package var expiresAt: Date
    package var fingerprint: String
    package var endUserId: String
}

package final class IdentityStore: Sendable {
    private enum Keys {
        static let anonymousId = "anonymousId"
        static let session = "session"
        static let config = "config"
    }

    private let secure: SecureStorage
    private let cache: SecureStorage
    private let anonymousIdCache = Locked<String?>(nil)

    package init(secure: SecureStorage, cache: SecureStorage) {
        self.secure = secure
        self.cache = cache
    }

    package func anonymousId() -> String {
        anonymousIdCache.withLock { cached in
            if let cached { return cached }
            if let data = secure.data(forKey: Keys.anonymousId),
               let stored = String(data: data, encoding: .utf8), !stored.isEmpty {
                cached = stored
                return stored
            }
            let created = UUID().uuidString.lowercased()
            secure.set(Data(created.utf8), forKey: Keys.anonymousId)
            cached = created
            return created
        }
    }

    package func rotateAnonymousId() {
        anonymousIdCache.withLock { cached in
            let created = UUID().uuidString.lowercased()
            secure.set(Data(created.utf8), forKey: Keys.anonymousId)
            cached = created
        }
    }

    package func loadSession() -> StoredSession? {
        decode(StoredSession.self, from: secure.data(forKey: Keys.session))
    }

    package func saveSession(_ session: StoredSession?) {
        secure.set(session.flatMap { try? JSONEncoder().encode($0) }, forKey: Keys.session)
    }

    package func loadConfig() -> RemoteConfig? {
        decode(RemoteConfig.self, from: cache.data(forKey: Keys.config))
    }

    package func saveConfig(_ config: RemoteConfig?) {
        cache.set(config.flatMap { try? JSONEncoder().encode($0) }, forKey: Keys.config)
    }

    package func cachedValue<Value: Decodable>(_ type: Value.Type, forKey key: String) -> Value? {
        decode(type, from: cache.data(forKey: key))
    }

    package func setCachedValue<Value: Encodable>(_ value: Value?, forKey key: String) {
        cache.set(value.flatMap { try? JSONEncoder().encode($0) }, forKey: key)
    }

    package func flushCache() {
        cache.flush()
    }

    package func currentEndUserId() -> String? {
        loadSession()?.endUserId
    }

    private func decode<Value: Decodable>(_ type: Value.Type, from data: Data?) -> Value? {
        guard let data else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }
}
