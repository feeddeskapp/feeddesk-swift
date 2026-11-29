#if canImport(SwiftUI)
import FeedDeskCore
import SwiftUI

@MainActor
final class OfferCoordinator: ObservableObject {
    @Published private(set) var dismissed: Set<String> = []
    @Published private(set) var unavailableOfferId: String?
    @Published private(set) var busyOfferId: String?

    private let tracker: OfferTracker
    private let handler: () -> FeedDeskOfferHandling?
    private let callback: () -> (@MainActor @Sendable (String) -> Void)?
    private let result: () -> (@MainActor (FeedDeskOffer, FeedDeskOfferOutcome) -> Void)?

    init(
        tracker: OfferTracker,
        handler: @escaping () -> FeedDeskOfferHandling? = { FeedDesk.offerHandler },
        callback: @escaping () -> (@MainActor @Sendable (String) -> Void)? = { FeedDesk.runtime?.options.onOfferTapped },
        result: @escaping () -> (@MainActor (FeedDeskOffer, FeedDeskOfferOutcome) -> Void)? = { FeedDesk.onOfferResult }
    ) {
        self.tracker = tracker
        self.handler = handler
        self.callback = callback
        self.result = result
    }

    func isVisible(_ offer: FeedDeskOffer) -> Bool {
        !dismissed.contains(offer.impressionId) && !tracker.isDismissed(offer)
    }

    func shown(_ offer: FeedDeskOffer) {
        let tracker = self.tracker
        Task { await tracker.record(.shown, for: offer) }
    }

    func dismiss(_ offer: FeedDeskOffer) {
        dismissed.insert(offer.impressionId)
        let tracker = self.tracker
        Task { await tracker.record(.dismissed, for: offer) }
    }

    func price(for offer: FeedDeskOffer) async -> String? {
        guard offer.purchaseMode == .direct, let handler = handler() else { return nil }
        return await handler.price(for: offer)
    }

    func buttonTitle(for offer: FeedDeskOffer, price: String?, localizer t: Localizer) -> String {
        guard offer.purchaseMode == .direct else { return t("offer.cta") }
        guard let price, !price.isEmpty else { return t("offer.buy") }
        return t("offer.buyPrice", ["price": price])
    }

    @discardableResult
    func tap(_ offer: FeedDeskOffer) async -> FeedDeskOfferOutcome {
        guard busyOfferId == nil else { return .cancelled }
        unavailableOfferId = nil
        await tracker.record(.tapped, for: offer)
        let outcome = await resolve(offer)
        result()?(offer, outcome)
        return outcome
    }

    private func resolve(_ offer: FeedDeskOffer) async -> FeedDeskOfferOutcome {
        if let handler = handler() {
            busyOfferId = offer.impressionId
            let outcome = await handler.handle(offer)
            busyOfferId = nil
            switch outcome {
            case .purchased:
                await tracker.record(.purchased, for: offer)
            case .unavailable:
                unavailableOfferId = offer.impressionId
            case .cancelled:
                break
            }
            return outcome
        }
        if let callback = callback() {
            callback(offer.offeringId)
            return .cancelled
        }
        unavailableOfferId = offer.impressionId
        return .unavailable
    }
}
#endif

#if canImport(UIKit)
import FeedDeskCore
import SwiftUI

struct OfferCardView: View {
    let offer: FeedDeskOffer
    @ObservedObject var coordinator: OfferCoordinator
    var onDismiss: (() -> Void)?
    var onPurchased: (() -> Void)?

    @State private var price: String?

    @Environment(\.feedDeskLocalizer) private var t
    @Environment(\.feedDeskAppearance) private var appearance

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(t("offer.badge"), systemImage: "gift.fill")
                .font(appearance.font(.caption).weight(.bold))
                .foregroundColor(appearance.accent)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(Capsule().fill(appearance.accent.opacity(0.14)))
            if !offer.title.isEmpty {
                Text(offer.title)
                    .font(appearance.font(.title3).weight(.bold))
                    .feedDeskTextColor()
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
            }
            if !offer.message.isEmpty {
                Text(MarkdownText.attributed(offer.message))
                    .font(appearance.font(.body))
                    .foregroundColor(appearance.mutedText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if coordinator.unavailableOfferId == offer.impressionId {
                Text(t("offer.unavailable"))
                    .font(appearance.font(.footnote))
                    .foregroundColor(.red)
            }
            PrimaryButton(title: coordinator.buttonTitle(for: offer, price: price, localizer: t), isLoading: coordinator.busyOfferId == offer.impressionId) {
                Task {
                    if await coordinator.tap(offer) == .purchased {
                        onPurchased?()
                    }
                }
            }
            Button(t("offer.dismiss")) {
                coordinator.dismiss(offer)
                onDismiss?()
            }
            .font(appearance.font(.subheadline).weight(.semibold))
            .foregroundColor(appearance.mutedText)
            .frame(maxWidth: .infinity, minHeight: 44)
        }
        .padding(18)
        .background(
            RoundedRectangle(cornerRadius: appearance.radius(20), style: .continuous)
                .fill(appearance.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: appearance.radius(20), style: .continuous)
                .stroke(appearance.accent.opacity(0.35), lineWidth: 1)
        )
        .accessibilityElement(children: .contain)
        .onAppear { coordinator.shown(offer) }
        .task(id: offer.impressionId) { price = await coordinator.price(for: offer) }
    }
}
#endif
