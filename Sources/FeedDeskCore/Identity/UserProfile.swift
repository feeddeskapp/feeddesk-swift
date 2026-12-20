package struct UserProfile: Sendable, Equatable {
    package static let maxTraits = 50

    package var userId: String?
    package var email: String?
    package var name: String?
    package var traits: [String: FeedDeskValue] = [:]
    package var revenueCatAppUserId: String?
    package var adaptyProfileId: String?
    package var marketingOptIn: Bool?

    package init() {}

    package mutating func setTraits(_ newTraits: [String: FeedDeskValue]) {
        guard newTraits.count > Self.maxTraits else {
            traits = newTraits
            return
        }
        let kept = newTraits.keys.sorted().prefix(Self.maxTraits)
        traits = Dictionary(uniqueKeysWithValues: kept.compactMap { key in newTraits[key].map { (key, $0) } })
    }
}
