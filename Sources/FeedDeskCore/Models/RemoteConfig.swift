package struct RemoteConfig: Codable, Sendable, Equatable {
    package struct Project: Codable, Sendable, Equatable {
        package var id: String?
        package var name: String?
        package var brandColor: String?
        package var defaultLanguage: String?
    }

    package struct Features: Codable, Sendable, Equatable {
        package var feedback: Bool?
        package var chat: Bool?
        package var board: Bool?
        package var changelog: Bool?
        package var roadmap: Bool?
        package var retention: Bool?

        package init(feedback: Bool? = nil, chat: Bool? = nil, board: Bool? = nil, changelog: Bool? = nil, roadmap: Bool? = nil, retention: Bool? = nil) {
            self.feedback = feedback
            self.chat = chat
            self.board = board
            self.changelog = changelog
            self.roadmap = roadmap
            self.retention = retention
        }
    }

    package struct Privacy: Codable, Sendable, Equatable {
        package var piiMasking: Bool?
    }

    package struct Widget: Codable, Sendable, Equatable {
        package var position: String?
        package var theme: String?
        package var showLauncher: Bool?
        package var shakeToOpen: Bool?
        package var appearance: WidgetAppearance?

        package init(position: String? = nil, theme: String? = nil, showLauncher: Bool? = nil, shakeToOpen: Bool? = nil, appearance: WidgetAppearance? = nil) {
            self.position = position
            self.theme = theme
            self.showLauncher = showLauncher
            self.shakeToOpen = shakeToOpen
            self.appearance = appearance
        }

        package init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            position = try? container.decodeIfPresent(String.self, forKey: .position)
            theme = try? container.decodeIfPresent(String.self, forKey: .theme)
            showLauncher = try? container.decodeIfPresent(Bool.self, forKey: .showLauncher)
            shakeToOpen = try? container.decodeIfPresent(Bool.self, forKey: .shakeToOpen)
            appearance = (try? container.decodeIfPresent(WidgetAppearance.self, forKey: .appearance)) ?? nil
        }
    }

    package var project: Project?
    package var features: Features?
    package var privacy: Privacy?
    package var widget: Widget?

    package init(project: Project? = nil, features: Features? = nil, privacy: Privacy? = nil, widget: Widget? = nil) {
        self.project = project
        self.features = features
        self.privacy = privacy
        self.widget = widget
    }

    package var piiMaskingEnabled: Bool { privacy?.piiMasking ?? true }
    package var shakeToOpen: Bool { widget?.shakeToOpen ?? true }
    package var showLauncher: Bool { widget?.showLauncher ?? true }
    package var theme: FeedDeskTheme? { widget?.theme.flatMap(FeedDeskTheme.init(rawValue:)) }
    package var appearance: WidgetAppearance { widget?.appearance ?? .empty }
    package var feedbackEnabled: Bool { features?.feedback ?? true }
}

extension RemoteConfig {
    package var boardEnabled: Bool { features?.board ?? false }
    package var changelogEnabled: Bool { features?.changelog ?? false }
    package var chatEnabled: Bool { features?.chat ?? false }
    package var roadmapEnabled: Bool { features?.roadmap ?? boardEnabled }
    package var retentionEnabled: Bool { features?.retention ?? false }

    package var visibleTabs: [FeedDeskTab] {
        FeedDeskTab.allCases.filter(isEnabled)
    }

    package func isEnabled(_ tab: FeedDeskTab) -> Bool {
        switch tab {
        case .feedback: return feedbackEnabled
        case .board: return boardEnabled
        case .roadmap: return roadmapEnabled
        case .changelog: return changelogEnabled
        case .chat: return chatEnabled
        }
    }
}

package struct WidgetAppearance: Codable, Sendable, Equatable {
    package static let defaultCornerRadius = 12
    package static let cornerRadiusRange = 0...28
    package static let empty = WidgetAppearance()

    package struct Palette: Codable, Sendable, Equatable {
        package var primary: String?
        package var onPrimary: String?
        package var accent: String?
        package var background: String?
        package var surface: String?
        package var text: String?
        package var mutedText: String?
        package var border: String?

        package init(primary: String? = nil, onPrimary: String? = nil, accent: String? = nil, background: String? = nil, surface: String? = nil, text: String? = nil, mutedText: String? = nil, border: String? = nil) {
            self.primary = WidgetAppearance.hex(primary)
            self.onPrimary = WidgetAppearance.hex(onPrimary)
            self.accent = WidgetAppearance.hex(accent)
            self.background = WidgetAppearance.hex(background)
            self.surface = WidgetAppearance.hex(surface)
            self.text = WidgetAppearance.hex(text)
            self.mutedText = WidgetAppearance.hex(mutedText)
            self.border = WidgetAppearance.hex(border)
        }

        package init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            func value(_ key: CodingKeys) -> String? {
                WidgetAppearance.hex((try? container.decodeIfPresent(String.self, forKey: key)) ?? nil)
            }
            self.init(
                primary: value(.primary),
                onPrimary: value(.onPrimary),
                accent: value(.accent),
                background: value(.background),
                surface: value(.surface),
                text: value(.text),
                mutedText: value(.mutedText),
                border: value(.border)
            )
        }

        package var isEmpty: Bool { self == Palette() }
    }

    package struct Colors: Codable, Sendable, Equatable {
        package var light: Palette
        package var dark: Palette

        package init(light: Palette = Palette(), dark: Palette = Palette()) {
            self.light = light
            self.dark = dark
        }

        package init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            light = ((try? container.decodeIfPresent(Palette.self, forKey: .light)) ?? nil) ?? Palette()
            dark = ((try? container.decodeIfPresent(Palette.self, forKey: .dark)) ?? nil) ?? Palette()
        }
    }

    package enum Mode: Sendable {
        case light
        case dark
    }

    package var fontFamily: String?
    package var cornerRadius: Int?
    package var colors: Colors

    package init(fontFamily: String? = nil, cornerRadius: Int? = nil, colors: Colors = Colors()) {
        self.fontFamily = Self.family(fontFamily)
        self.cornerRadius = cornerRadius.flatMap(Self.radius)
        self.colors = colors
    }

    package init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let family = (try? container.decodeIfPresent(String.self, forKey: .fontFamily)) ?? nil
        let radius = ((try? container.decodeIfPresent(Double.self, forKey: .cornerRadius)) ?? nil)
            .flatMap { $0.isFinite ? Int($0.rounded()) : nil }
        let colors = ((try? container.decodeIfPresent(Colors.self, forKey: .colors)) ?? nil) ?? Colors()
        self.init(fontFamily: family, cornerRadius: radius, colors: colors)
    }

    package var isEmpty: Bool { self == .empty }

    package func palette(_ mode: Mode) -> Palette {
        mode == .dark ? colors.dark : colors.light
    }

    package func scaledRadius(_ base: Double) -> Double {
        guard let cornerRadius else { return base }
        return (base * Double(cornerRadius) / Double(Self.defaultCornerRadius)).rounded()
    }

    package static func hex(_ value: String?, allowsAlpha: Bool = false) -> String? {
        guard var text = value?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
        if text.hasPrefix("#") { text.removeFirst() }
        guard text.count == 6 || (allowsAlpha && text.count == 8), text.allSatisfy(\.isHexDigit) else { return nil }
        return "#" + text.uppercased()
    }

    private static func family(_ value: String?) -> String? {
        guard let text = value?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
        return text
    }

    private static func radius(_ value: Int) -> Int? {
        cornerRadiusRange.contains(value) ? value : nil
    }
}

package enum AppearanceColors {
    package static let navyHex = "#14213D"
    package static let coralHex = "#FF6B4A"

    package static func primaryHex(local: String?, appearance: WidgetAppearance, brand: String?, mode: WidgetAppearance.Mode) -> String {
        let fallback = mode == .dark ? coralHex : navyHex
        if let local = WidgetAppearance.hex(local, allowsAlpha: true) {
            return local == navyHex ? fallback : local
        }
        if let primary = appearance.palette(mode).primary {
            return primary
        }
        if let brand = WidgetAppearance.hex(brand, allowsAlpha: true), brand != navyHex {
            return brand
        }
        return fallback
    }

    package static func accentHex(appearance: WidgetAppearance, mode: WidgetAppearance.Mode) -> String {
        appearance.palette(mode).accent ?? coralHex
    }
}
