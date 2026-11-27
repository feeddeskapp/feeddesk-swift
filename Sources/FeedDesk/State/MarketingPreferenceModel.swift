#if canImport(UIKit)
import FeedDeskCore
import SwiftUI

@MainActor
final class MarketingPreferenceModel: ObservableObject {
    static let shared = MarketingPreferenceModel()

    @Published private(set) var optIn: Bool
    @Published private(set) var isSaving = false

    private init() {
        optIn = FeedDesk.engine?.push.marketingOptIn ?? FeedDesk.profile.value.marketingOptIn ?? false
    }

    func reload() {
        if let stored = FeedDesk.engine?.push.marketingOptIn {
            optIn = stored
        }
    }

    func set(_ value: Bool) {
        let previous = optIn
        optIn = value
        FeedDesk.profile.withLock { $0.marketingOptIn = value }
        guard let push = FeedDesk.engine?.push else { return }
        isSaving = true
        Task {
            do {
                let response = try await push.setMarketingOptIn(value)
                optIn = response.marketingOptIn
            } catch {
                optIn = previous
                FeedDesk.profile.withLock { $0.marketingOptIn = previous }
            }
            isSaving = false
        }
    }
}
#endif
