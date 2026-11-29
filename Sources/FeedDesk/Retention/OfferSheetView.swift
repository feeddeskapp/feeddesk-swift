#if canImport(UIKit)
import FeedDeskCore
import SwiftUI

struct OfferSheetView: View {
    let offer: FeedDeskOffer
    @ObservedObject var offers: OfferCoordinator
    let onClose: () -> Void

    @Environment(\.feedDeskLocalizer) private var t
    @Environment(\.feedDeskAppearance) private var appearance

    var body: some View {
        NavigationView {
            ScrollView {
                OfferCardView(
                    offer: offer,
                    coordinator: offers,
                    onDismiss: onClose,
                    onPurchased: onClose
                )
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(appearance.background.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(t("action.close"), action: onClose)
                }
            }
        }
        .navigationViewStyle(.stack)
        .tint(appearance.primary)
    }
}
#endif
