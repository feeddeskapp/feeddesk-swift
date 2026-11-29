#if canImport(UIKit)
import SwiftUI

struct StatusView: View {
    struct Action {
        let title: String
        let perform: () -> Void
    }

    let symbol: String
    let tint: Color
    let title: String?
    let message: String
    let primary: Action
    let secondary: Action?

    @Environment(\.feedDeskAppearance) private var appearance

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                Image(systemName: symbol)
                    .font(.system(size: 56, weight: .semibold))
                    .foregroundColor(tint)
                    .accessibilityHidden(true)
                    .padding(.top, 48)
                if let title {
                    Text(title)
                        .font(appearance.font(.title2).weight(.bold))
                        .foregroundColor(appearance.text)
                        .multilineTextAlignment(.center)
                        .accessibilityAddTraits(.isHeader)
                }
                Text(message)
                    .font(appearance.font(.body))
                    .foregroundColor(appearance.mutedText)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                PrimaryButton(title: primary.title, isLoading: false, action: primary.perform)
                    .padding(.top, 12)
                if let secondary {
                    Button(secondary.title, action: secondary.perform)
                        .font(appearance.font(.body).weight(.semibold))
                        .frame(minHeight: 44)
                }
            }
            .padding(24)
            .frame(maxWidth: .infinity)
        }
        .accessibilityElement(children: .contain)
    }
}
#endif
