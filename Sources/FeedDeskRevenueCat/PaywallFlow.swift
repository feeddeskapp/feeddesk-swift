import FeedDesk
import Foundation

public protocol OfferingFetching: Sendable {
    associatedtype OfferingType
    func offering(identifier: String) async throws -> OfferingType?
}

public protocol RevenueCatIdentityProviding: Sendable {
    var appUserID: String? { get }
}

@MainActor
public protocol PaywallPresenting: AnyObject {
    associatedtype OfferingType
    func presentPaywall(for offering: OfferingType) async -> FeedDeskOfferOutcome
}

@MainActor
public final class PaywallFlow<Fetcher: OfferingFetching, Presenter: PaywallPresenting>: FeedDeskOfferHandling
where Presenter.OfferingType == Fetcher.OfferingType {
    private let fetcher: Fetcher
    private let presenter: Presenter

    public init(fetcher: Fetcher, presenter: Presenter) {
        self.fetcher = fetcher
        self.presenter = presenter
    }

    public func handle(_ offer: FeedDeskOffer) async -> FeedDeskOfferOutcome {
        guard
            !offer.offeringId.isEmpty,
            let offering = try? await fetcher.offering(identifier: offer.offeringId)
        else { return .unavailable }
        return await presenter.presentPaywall(for: offering)
    }
}

public enum FeedDeskRevenueCat {
    @MainActor private static var installedHandler: FeedDeskOfferHandling?

    @MainActor
    public static func install<Fetcher: OfferingFetching, Presenter: PaywallPresenting>(
        fetcher: Fetcher,
        presenter: Presenter,
        identity: RevenueCatIdentityProviding
    ) where Presenter.OfferingType == Fetcher.OfferingType {
        let handler = PaywallFlow(fetcher: fetcher, presenter: presenter)
        installedHandler = handler
        FeedDesk.offerHandler = handler
        FeedDesk.revenueCatAppUserIdProvider = { identity.appUserID }
    }

    @MainActor
    public static func uninstall() {
        installedHandler = nil
        FeedDesk.offerHandler = nil
        FeedDesk.revenueCatAppUserIdProvider = nil
    }
}
