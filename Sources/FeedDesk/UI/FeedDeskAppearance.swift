#if canImport(UIKit)
import FeedDeskCore
import SwiftUI
import UIKit

struct FeedDeskAppearance: Sendable {
    static let navyHex = "#14213D"
    static let coralHex = "#FF6B4A"

    let primary: Color
    let accent: Color
    let annotation: UIColor
    let theme: FeedDeskTheme

    init(brandHex: String?, theme: FeedDeskTheme) {
        let navy = UIColor(feedDeskHex: Self.navyHex) ?? .systemBlue
        let coral = UIColor(feedDeskHex: Self.coralHex) ?? .systemOrange
        let brand = brandHex.flatMap(UIColor.init(feedDeskHex:))
        let isDefaultBrand = brand == nil || brandHex?.uppercased() == Self.navyHex
        let primaryColor: UIColor
        if isDefaultBrand {
            primaryColor = UIColor { $0.userInterfaceStyle == .dark ? coral : navy }
        } else {
            primaryColor = brand ?? navy
        }
        primary = Color(primaryColor)
        accent = Color(coral)
        annotation = coral
        self.theme = theme
    }

    static let standard = FeedDeskAppearance(brandHex: nil, theme: .auto)
}

extension UIColor {
    convenience init?(feedDeskHex hex: String) {
        var text = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("#") { text.removeFirst() }
        guard text.count == 6 || text.count == 8, let value = UInt64(text, radix: 16) else { return nil }
        let hasAlpha = text.count == 8
        let red = CGFloat((value >> (hasAlpha ? 24 : 16)) & 0xFF) / 255
        let green = CGFloat((value >> (hasAlpha ? 16 : 8)) & 0xFF) / 255
        let blue = CGFloat((value >> (hasAlpha ? 8 : 0)) & 0xFF) / 255
        let alpha = hasAlpha ? CGFloat(value & 0xFF) / 255 : 1
        self.init(red: red, green: green, blue: blue, alpha: alpha)
    }
}

private struct LocalizerKey: EnvironmentKey {
    static let defaultValue = Localizer.empty
}

private struct AppearanceKey: EnvironmentKey {
    static let defaultValue = FeedDeskAppearance.standard
}

extension EnvironmentValues {
    var feedDeskLocalizer: Localizer {
        get { self[LocalizerKey.self] }
        set { self[LocalizerKey.self] = newValue }
    }

    var feedDeskAppearance: FeedDeskAppearance {
        get { self[AppearanceKey.self] }
        set { self[AppearanceKey.self] = newValue }
    }
}

extension View {
    func feedDeskEnvironment(localizer: Localizer, appearance: FeedDeskAppearance) -> some View {
        environment(\.feedDeskLocalizer, localizer)
            .environment(\.feedDeskAppearance, appearance)
            .environment(\.layoutDirection, localizer.layoutDirection)
            .environment(\.locale, Locale(identifier: localizer.languageCode))
    }
}
#endif
