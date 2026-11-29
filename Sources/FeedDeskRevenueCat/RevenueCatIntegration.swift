import FeedDesk
import Foundation
import RevenueCat

public struct PurchasesOfferingFetcher: OfferingFetching {
    public init() {}

    public func offering(identifier: String) async throws -> Offering? {
        guard Purchases.isConfigured else { return nil }
        return try await Purchases.shared.offerings().offering(identifier: identifier)
    }
}

@MainActor
public final class PurchasesPackagePurchaser: PackagePurchasing {
    public init() {}

    public func packages(in offering: Offering) -> [Package] {
        offering.availablePackages
    }

    public func identifier(of package: Package) -> String {
        package.identifier
    }

    public func localizedPrice(of package: Package) -> String? {
        package.storeProduct.localizedPriceString
    }

    public func purchase(_ package: Package) async -> FeedDeskOfferOutcome {
        guard Purchases.isConfigured else { return .unavailable }
        do {
            let result = try await Purchases.shared.purchase(package: package)
            return result.userCancelled ? .cancelled : .purchased
        } catch let error as ErrorCode where error == .purchaseCancelledError {
            return .cancelled
        } catch {
            return .unavailable
        }
    }
}

public struct PurchasesIdentity: RevenueCatIdentityProviding {
    public init() {}

    public var appUserID: String? {
        Purchases.isConfigured ? Purchases.shared.appUserID : nil
    }
}

#if canImport(UIKit)
import RevenueCatUI
import SwiftUI
import UIKit

@MainActor
public final class RevenueCatPaywallPresenter: PaywallPresenting {
    public init() {}

    public func presentPaywall(for offering: Offering) async -> FeedDeskOfferOutcome {
        guard let host = Self.topViewController() else { return .unavailable }
        return await withCheckedContinuation { continuation in
            let resolver = OutcomeResolver(continuation: continuation)
            let paywall = PaywallView(offering: offering, displayCloseButton: true)
                .onPurchaseCompleted { _ in
                    resolver.resolve(.purchased)
                }
            let controller = PaywallHostingController(rootView: AnyView(paywall))
            controller.onDisappear = { resolver.resolve(.cancelled) }
            controller.dismissOnPurchase = resolver
            controller.modalPresentationStyle = .pageSheet
            host.present(controller, animated: true)
        }
    }

    private static func topViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let windows = scenes.sorted { lhs, _ in lhs.activationState == .foregroundActive }.flatMap(\.windows)
        var top = (windows.first(where: \.isKeyWindow) ?? windows.first)?.rootViewController
        while let presented = top?.presentedViewController, !presented.isBeingDismissed {
            top = presented
        }
        return top
    }
}

@MainActor
private final class OutcomeResolver {
    private var continuation: CheckedContinuation<FeedDeskOfferOutcome, Never>?
    var onResolve: ((FeedDeskOfferOutcome) -> Void)?

    init(continuation: CheckedContinuation<FeedDeskOfferOutcome, Never>) {
        self.continuation = continuation
    }

    func resolve(_ outcome: FeedDeskOfferOutcome) {
        guard let continuation else { return }
        self.continuation = nil
        continuation.resume(returning: outcome)
        onResolve?(outcome)
    }
}

private final class PaywallHostingController: UIHostingController<AnyView> {
    var onDisappear: (() -> Void)?
    var dismissOnPurchase: OutcomeResolver? {
        didSet {
            dismissOnPurchase?.onResolve = { [weak self] outcome in
                if outcome == .purchased {
                    self?.dismiss(animated: true)
                }
            }
        }
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        if isBeingDismissed || presentingViewController == nil {
            onDisappear?()
        }
    }
}

extension FeedDeskRevenueCat {
    @MainActor
    public static func install() {
        install(
            fetcher: PurchasesOfferingFetcher(),
            presenter: RevenueCatPaywallPresenter(),
            purchaser: PurchasesPackagePurchaser(),
            identity: PurchasesIdentity()
        )
    }
}
#endif
