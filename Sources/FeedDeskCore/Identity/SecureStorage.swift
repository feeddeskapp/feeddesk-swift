import Foundation
import Security

package protocol SecureStorage: Sendable {
    func data(forKey key: String) -> Data?
    func set(_ data: Data?, forKey key: String)
    func flush()
}

extension SecureStorage {
    package func flush() {}
}

package struct KeychainStorage: SecureStorage {
    private let service: String

    package init(service: String = "com.feeddesk.sdk") {
        self.service = service
    }

    package func data(forKey key: String) -> Data? {
        var query = baseQuery(key)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess else { return nil }
        return result as? Data
    }

    package func set(_ data: Data?, forKey key: String) {
        write(data, forKey: key)
    }

    @discardableResult
    package func write(_ data: Data?, forKey key: String) -> Bool {
        let query = baseQuery(key)
        SecItemDelete(query as CFDictionary)
        guard let data else { return true }
        var attributes = query
        attributes[kSecValueData as String] = data
        attributes[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(attributes as CFDictionary, nil) == errSecSuccess
    }

    private func baseQuery(_ key: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key
        ]
    }
}

package struct UserDefaultsStorage: SecureStorage {
    private let prefix: String

    package init(prefix: String = "com.feeddesk.sdk.") {
        self.prefix = prefix
    }

    package func data(forKey key: String) -> Data? {
        UserDefaults.standard.data(forKey: prefix + key)
    }

    package func set(_ data: Data?, forKey key: String) {
        if let data {
            UserDefaults.standard.set(data, forKey: prefix + key)
        } else {
            UserDefaults.standard.removeObject(forKey: prefix + key)
        }
    }

    package func flush() {
        UserDefaults.standard.synchronize()
    }
}

package struct KeychainWithFallbackStorage: SecureStorage {
    private let keychain: KeychainStorage
    private let fallback: UserDefaultsStorage

    package init(keychain: KeychainStorage = KeychainStorage(), fallback: UserDefaultsStorage = UserDefaultsStorage()) {
        self.keychain = keychain
        self.fallback = fallback
    }

    package func data(forKey key: String) -> Data? {
        keychain.data(forKey: key) ?? fallback.data(forKey: key)
    }

    package func set(_ data: Data?, forKey key: String) {
        if keychain.write(data, forKey: key) {
            fallback.set(nil, forKey: key)
        } else {
            fallback.set(data, forKey: key)
        }
    }
}

package final class InMemoryStorage: SecureStorage {
    private let values = Locked<[String: Data]>([:])

    package init() {}

    package func data(forKey key: String) -> Data? {
        values.value[key]
    }

    package func set(_ data: Data?, forKey key: String) {
        values.withLock { $0[key] = data }
    }
}
