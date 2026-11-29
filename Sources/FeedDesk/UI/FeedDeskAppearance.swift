#if canImport(UIKit)
import FeedDeskCore
import SwiftUI
import UIKit

struct FeedDeskAppearance: Sendable {
    static let navyHex = AppearanceColors.navyHex
    static let coralHex = AppearanceColors.coralHex

    let primary: Color
    let onPrimary: Color
    let accent: Color
    let annotation: UIColor
    let theme: FeedDeskTheme
    let text: Color
    let mutedText: Color
    let border: Color
    private let settings: WidgetAppearance
    private let fontName: String?

    init(localBrandHex: String? = nil, projectBrandHex: String? = nil, theme: FeedDeskTheme, remote: WidgetAppearance = .empty) {
        settings = remote
        let primaryColor = UIColor.feedDeskDynamic { mode in
            UIColor(feedDeskHex: AppearanceColors.primaryHex(local: localBrandHex, appearance: remote, brand: projectBrandHex, mode: mode)) ?? .systemBlue
        }
        primary = Color(primaryColor)
        onPrimary = Self.color(remote, \.onPrimary, fallback: .white, dynamicFallback: .white)
        let coral = UIColor(feedDeskHex: Self.coralHex) ?? .systemOrange
        let accentColor = remote.colors.light.accent == nil && remote.colors.dark.accent == nil
            ? coral
            : UIColor.feedDeskDynamic { UIColor(feedDeskHex: AppearanceColors.accentHex(appearance: remote, mode: $0)) ?? coral }
        accent = Color(accentColor)
        annotation = coral
        self.theme = theme
        text = Self.color(remote, \.text, fallback: .primary, dynamicFallback: .label)
        mutedText = Self.color(remote, \.mutedText, fallback: .secondary, dynamicFallback: .secondaryLabel)
        border = Self.color(remote, \.border, fallback: Color(.separator), dynamicFallback: .separator)
        fontName = remote.fontFamily.flatMap(Self.resolveFontName)
    }

    static let standard = FeedDeskAppearance(theme: .auto)

    var background: Color { background(or: .systemGroupedBackground) }

    var surface: Color { surface(or: .secondarySystemGroupedBackground) }

    var subtleFill: Color {
        hasColor(\.mutedText) ? mutedText.opacity(0.14) : Color(.tertiarySystemFill)
    }

    var hasCustomFont: Bool { fontName != nil }

    var hasBorder: Bool { hasColor(\.border) }

    var hasTextColor: Bool { hasColor(\.text) }

    var hasBackground: Bool { hasColor(\.background) }

    var rowSurface: Color? { hasColor(\.surface) ? surface : nil }

    func background(or fallback: UIColor) -> Color {
        Self.color(settings, \.background, fallback: Color(fallback), dynamicFallback: fallback)
    }

    func surface(or fallback: UIColor) -> Color {
        Self.color(settings, \.surface, fallback: Color(fallback), dynamicFallback: fallback)
    }

    func mutedText(or fallback: Color) -> Color {
        hasColor(\.mutedText) ? mutedText : fallback
    }

    func border(or fallback: Color) -> Color {
        hasColor(\.border) ? border : fallback
    }

    func radius(_ base: CGFloat) -> CGFloat {
        CGFloat(settings.scaledRadius(Double(base)))
    }

    func font(_ style: Font.TextStyle) -> Font {
        guard let fontName else { return Self.systemFont(style) }
        let base = UIFont.preferredFont(
            forTextStyle: style.feedDeskUIStyle,
            compatibleWith: UITraitCollection(preferredContentSizeCategory: .large)
        ).pointSize
        let font = Font.custom(fontName, size: base, relativeTo: style)
        return style == .headline ? font.weight(.semibold) : font
    }

    private func hasColor(_ key: KeyPath<WidgetAppearance.Palette, String?>) -> Bool {
        settings.colors.light[keyPath: key] != nil || settings.colors.dark[keyPath: key] != nil
    }

    private static func color(_ settings: WidgetAppearance, _ key: KeyPath<WidgetAppearance.Palette, String?>, fallback: Color, dynamicFallback: UIColor) -> Color {
        let light = settings.colors.light[keyPath: key].flatMap(UIColor.init(feedDeskHex:))
        let dark = settings.colors.dark[keyPath: key].flatMap(UIColor.init(feedDeskHex:))
        guard light != nil || dark != nil else { return fallback }
        return Color(UIColor { traits in
            let value = traits.userInterfaceStyle == .dark ? dark : light
            return value ?? dynamicFallback.resolvedColor(with: traits)
        })
    }

    private static func resolveFontName(_ family: String) -> String? {
        if UIFont(name: family, size: 12) != nil { return family }
        let names = UIFont.fontNames(forFamilyName: family)
        guard !names.isEmpty else { return nil }
        return names.first { $0.hasSuffix("-Regular") } ?? names.first { !$0.contains("-") } ?? names.first
    }

    private static func systemFont(_ style: Font.TextStyle) -> Font {
        switch style {
        case .largeTitle: return .largeTitle
        case .title: return .title
        case .title2: return .title2
        case .title3: return .title3
        case .headline: return .headline
        case .subheadline: return .subheadline
        case .body: return .body
        case .callout: return .callout
        case .footnote: return .footnote
        case .caption: return .caption
        case .caption2: return .caption2
        @unknown default: return .system(style)
        }
    }
}

private extension Font.TextStyle {
    var feedDeskUIStyle: UIFont.TextStyle {
        switch self {
        case .largeTitle: return .largeTitle
        case .title: return .title1
        case .title2: return .title2
        case .title3: return .title3
        case .headline: return .headline
        case .subheadline: return .subheadline
        case .body: return .body
        case .callout: return .callout
        case .footnote: return .footnote
        case .caption: return .caption1
        case .caption2: return .caption2
        @unknown default: return .body
        }
    }
}

extension UIColor {
    static func feedDeskDynamic(_ provider: @escaping (WidgetAppearance.Mode) -> UIColor) -> UIColor {
        UIColor { $0.userInterfaceStyle == .dark ? provider(.dark) : provider(.light) }
    }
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
            .modifier(FeedDeskFontModifier(appearance: appearance))
    }
}

private struct FeedDeskFontModifier: ViewModifier {
    let appearance: FeedDeskAppearance

    func body(content: Content) -> some View {
        if appearance.hasCustomFont {
            content.font(appearance.font(.body))
        } else {
            content
        }
    }
}
#endif
