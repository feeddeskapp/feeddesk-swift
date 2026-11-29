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
public protocol PackagePurchasing: AnyObject {
    associatedtype OfferingType
    associatedtype PackageType
    func packages(in offering: OfferingType) -> [PackageType]
    func identifier(of package: PackageType) -> String
    func localizedPrice(of package: PackageType) -> String?
    func purchase(_ package: PackageType) async -> FeedDeskOfferOutcome
}

@MainActor
public final class PaywallFlow<Fetcher: OfferingFetching, Presenter: PaywallPresenting>: FeedDeskOfferHandling
where Presenter.OfferingType == Fetcher.OfferingType {
    private struct DirectPurchase {
        let price: @MainActor (Fetcher.OfferingType, String?) -> String?
        let purchase: @MainActor (Fetcher.OfferingType, String?) async -> FeedDeskOfferOutcome
    }

    private let fetcher: Fetcher
    private let presenter: Presenter
    private let direct: DirectPurchase?

    public init(fetcher: Fetcher, presenter: Presenter) {
        self.fetcher = fetcher
        self.presenter = presenter
        self.direct = nil
    }

    public init<Purchaser: PackagePurchasing>(fetcher: Fetcher, presenter: Presenter, purchaser: Purchaser)
    where Purchaser.OfferingType == Fetcher.OfferingType {
        self.fetcher = fetcher
        self.presenter = presenter
        self.direct = DirectPurchase(
            price: { offering, packageId in
                Self.selectPackage(purchaser, in: offering, packageId: packageId).flatMap { purchaser.localizedPrice(of: $0) }
            },
            purchase: { offering, packageId in
                guard let package = Self.selectPackage(purchaser, in: offering, packageId: packageId) else { return .unavailable }
                return await purchaser.purchase(package)
            }
        )
    }

    public func handle(_ offer: FeedDeskOffer) async -> FeedDeskOfferOutcome {
        guard let offering = await fetchOffering(for: offer) else { return .unavailable }
        if offer.purchaseMode == .direct, let direct {
            return await direct.purchase(offering, offer.packageId)
        }
        return await presenter.presentPaywall(for: offering)
    }

    public func price(for offer: FeedDeskOffer) async -> String? {
        guard offer.purchaseMode == .direct, let direct, let offering = await fetchOffering(for: offer) else { return nil }
        return direct.price(offering, offer.packageId)
    }

    private func fetchOffering(for offer: FeedDeskOffer) async -> Fetcher.OfferingType? {
        guard !offer.offeringId.isEmpty else { return nil }
        return (try? await fetcher.offering(identifier: offer.offeringId)) ?? nil
    }

    private static func selectPackage<Purchaser: PackagePurchasing>(
        _ purchaser: Purchaser,
        in offering: Purchaser.OfferingType,
        packageId: String?
    ) -> Purchaser.PackageType? {
        let packages = purchaser.packages(in: offering)
        if let packageId, let match = packages.first(where: { purchaser.identifier(of: $0) == packageId }) {
            return match
        }
        return packages.first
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
    public static func install<Fetcher: OfferingFetching, Presenter: PaywallPresenting, Purchaser: PackagePurchasing>(
        fetcher: Fetcher,
        presenter: Presenter,
        purchaser: Purchaser,
        identity: RevenueCatIdentityProviding
    ) where Presenter.OfferingType == Fetcher.OfferingType, Purchaser.OfferingType == Fetcher.OfferingType {
        let handler = PaywallFlow(fetcher: fetcher, presenter: presenter, purchaser: purchaser)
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
