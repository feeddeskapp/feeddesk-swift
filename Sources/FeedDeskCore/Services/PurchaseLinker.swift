import Foundation

package struct SubscriberLinkRequest: Codable, Sendable, Equatable {
    package var provider: String
    package var subscriberKey: String

    package init(provider: String, subscriberKey: String) {
        self.provider = provider
        self.subscriberKey = subscriberKey
    }
}

package final class PurchaseLinkLedger: Sendable {
    private static let keyPrefix = "linkedPurchases."

    private let store: IdentityStore
    private let memory = Locked<[String: Set<String>]>([:])

    package init(store: IdentityStore) {
        self.store = store
    }

    package static func entry(store: FeedDeskPurchaseStore, id: String) -> String {
        "\(store.rawValue):\(id)"
    }

    package func contains(_ entry: String, endUserId: String) -> Bool {
        entries(for: endUserId).contains(entry)
    }

    package func insert(_ entry: String, endUserId: String) {
        let updated = memory.withLock { cache -> Set<String> in
            var current = cache[endUserId] ?? load(endUserId)
            current.insert(entry)
            cache[endUserId] = current
            return current
        }
        store.setCachedValue(updated.sorted(), forKey: Self.keyPrefix + endUserId)
    }

    private func entries(for endUserId: String) -> Set<String> {
        memory.withLock { cache in
            if let cached = cache[endUserId] { return cached }
            let loaded = load(endUserId)
            cache[endUserId] = loaded
            return loaded
        }
    }

    private func load(_ endUserId: String) -> Set<String> {
        Set(store.cachedValue([String].self, forKey: Self.keyPrefix + endUserId) ?? [])
    }
}

package actor PurchaseLinker {
    package static let maxKeyLength = 512

    private let client: AuthorizedRequesting
    private let sessions: SessionManager
    private let ledger: PurchaseLinkLedger
    private var inFlight: Set<String> = []

    package init(client: AuthorizedRequesting, sessions: SessionManager, ledger: PurchaseLinkLedger) {
        self.client = client
        self.sessions = sessions
        self.ledger = ledger
    }

    package static func normalized(_ id: String) -> String? {
        let trimmed = id.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= maxKeyLength else { return nil }
        return trimmed
    }

    @discardableResult
    package func link(store: FeedDeskPurchaseStore, id: String) async -> Bool {
        guard let key = Self.normalized(id) else { return false }
        guard let endUserId = try? await sessions.endUserId() else { return false }
        let entry = PurchaseLinkLedger.entry(store: store, id: key)
        let flightKey = "\(endUserId)|\(entry)"
        guard !ledger.contains(entry, endUserId: endUserId), !inFlight.contains(flightKey) else { return false }
        inFlight.insert(flightKey)
        defer { inFlight.remove(flightKey) }
        do {
            let _: OKResponse = try await client.send(.post, "subscriber-links", body: SubscriberLinkRequest(provider: store.rawValue, subscriberKey: key))
            ledger.insert(entry, endUserId: endUserId)
            return true
        } catch {
            return false
        }
    }
}
