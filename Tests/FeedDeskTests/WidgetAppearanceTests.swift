import XCTest
@testable import FeedDeskCore

final class WidgetAppearanceTests: XCTestCase {
    private func decode(_ json: String) throws -> RemoteConfig {
        try JSONDecoder().decode(RemoteConfig.self, from: Data(json.utf8))
    }

    func testMissingAppearanceIsEmpty() throws {
        let config = try decode(##"{"widget":{"position":"bottom-right","theme":"dark","showLauncher":false}}"##)
        XCTAssertNil(config.widget?.appearance)
        XCTAssertTrue(config.appearance.isEmpty)
        XCTAssertEqual(config.theme, .dark)
        XCTAssertFalse(config.showLauncher)
    }

    func testMissingWidgetIsEmpty() throws {
        XCTAssertTrue(try decode("{}").appearance.isEmpty)
    }

    func testFullAppearanceDecodes() throws {
        let config = try decode(##"""
        {"widget":{"appearance":{"fontFamily":"Inter","cornerRadius":20,"colors":{
          "light":{"primary":"#112233","onPrimary":"#ffffff","accent":"#ff0000","background":"#fafafa","surface":"#ffffff","text":"#111111","mutedText":"#666666","border":"#dddddd"},
          "dark":{"primary":"#AABBCC"}}}}}
        """##)
        let appearance = config.appearance
        XCTAssertEqual(appearance.fontFamily, "Inter")
        XCTAssertEqual(appearance.cornerRadius, 20)
        XCTAssertEqual(appearance.colors.light.primary, "#112233")
        XCTAssertEqual(appearance.colors.light.onPrimary, "#FFFFFF")
        XCTAssertEqual(appearance.colors.light.border, "#DDDDDD")
        XCTAssertEqual(appearance.colors.dark.primary, "#AABBCC")
        XCTAssertNil(appearance.colors.dark.surface)
    }

    func testPartialAppearanceDecodes() throws {
        let config = try decode(##"{"widget":{"appearance":{"fontFamily":null,"cornerRadius":null,"colors":{"light":{"accent":"#00FF00"}}}}}"##)
        let appearance = config.appearance
        XCTAssertNil(appearance.fontFamily)
        XCTAssertNil(appearance.cornerRadius)
        XCTAssertEqual(appearance.colors.light.accent, "#00FF00")
        XCTAssertTrue(appearance.colors.dark.isEmpty)
        XCTAssertFalse(appearance.isEmpty)
    }

    func testInvalidAppearanceValuesAreDropped() throws {
        let config = try decode(##"""
        {"project":{"brandColor":"#123456"},"widget":{"theme":"light","appearance":{"fontFamily":"  ","cornerRadius":99,
          "colors":{"light":{"primary":"red","accent":12,"text":"#12345","surface":"#ABCDEF"},"dark":"oops"}}}}
        """##)
        let appearance = config.appearance
        XCTAssertNil(appearance.fontFamily)
        XCTAssertNil(appearance.cornerRadius)
        XCTAssertNil(appearance.colors.light.primary)
        XCTAssertNil(appearance.colors.light.accent)
        XCTAssertNil(appearance.colors.light.text)
        XCTAssertEqual(appearance.colors.light.surface, "#ABCDEF")
        XCTAssertTrue(appearance.colors.dark.isEmpty)
        XCTAssertEqual(config.project?.brandColor, "#123456")
        XCTAssertEqual(config.theme, .light)
    }

    func testAppearanceOfWrongTypeDoesNotFailConfig() throws {
        let config = try decode(##"{"features":{"chat":true},"widget":{"shakeToOpen":false,"appearance":"broken"}}"##)
        XCTAssertTrue(config.appearance.isEmpty)
        XCTAssertTrue(config.chatEnabled)
        XCTAssertFalse(config.shakeToOpen)
    }

    func testFractionalRadiusRounds() throws {
        let config = try decode(##"{"widget":{"appearance":{"cornerRadius":7.6}}}"##)
        XCTAssertEqual(config.appearance.cornerRadius, 8)
    }

    func testAppearanceRoundTripsThroughEncoding() throws {
        let original = try decode(##"{"widget":{"appearance":{"fontFamily":"Inter","cornerRadius":4,"colors":{"dark":{"text":"#EEEEEE"}}}}}"##)
        let data = try JSONEncoder().encode(original)
        XCTAssertEqual(try JSONDecoder().decode(RemoteConfig.self, from: data), original)
    }

    func testPrimaryDefaultsToNavyAndCoral() {
        XCTAssertEqual(AppearanceColors.primaryHex(local: nil, appearance: .empty, brand: nil, mode: .light), "#14213D")
        XCTAssertEqual(AppearanceColors.primaryHex(local: nil, appearance: .empty, brand: nil, mode: .dark), "#FF6B4A")
        XCTAssertEqual(AppearanceColors.primaryHex(local: nil, appearance: .empty, brand: "#14213d", mode: .dark), "#FF6B4A")
    }

    func testPrimaryUsesProjectBrand() {
        XCTAssertEqual(AppearanceColors.primaryHex(local: nil, appearance: .empty, brand: "#00aa00", mode: .light), "#00AA00")
        XCTAssertEqual(AppearanceColors.primaryHex(local: nil, appearance: .empty, brand: "#00aa00", mode: .dark), "#00AA00")
    }

    func testPalettePrimaryBeatsProjectBrandPerMode() {
        let appearance = WidgetAppearance(colors: .init(light: .init(primary: "#111111")))
        XCTAssertEqual(AppearanceColors.primaryHex(local: nil, appearance: appearance, brand: "#00AA00", mode: .light), "#111111")
        XCTAssertEqual(AppearanceColors.primaryHex(local: nil, appearance: appearance, brand: "#00AA00", mode: .dark), "#00AA00")
        XCTAssertEqual(AppearanceColors.primaryHex(local: nil, appearance: appearance, brand: nil, mode: .dark), "#FF6B4A")
    }

    func testLocalBrandWins() {
        let appearance = WidgetAppearance(colors: .init(light: .init(primary: "#111111"), dark: .init(primary: "#222222")))
        XCTAssertEqual(AppearanceColors.primaryHex(local: "#ABCDEF", appearance: appearance, brand: "#00AA00", mode: .light), "#ABCDEF")
        XCTAssertEqual(AppearanceColors.primaryHex(local: "#ABCDEF", appearance: appearance, brand: "#00AA00", mode: .dark), "#ABCDEF")
        XCTAssertEqual(AppearanceColors.primaryHex(local: "invalid", appearance: appearance, brand: "#00AA00", mode: .dark), "#222222")
    }

    func testAccentFallsBackToCoral() {
        let appearance = WidgetAppearance(colors: .init(dark: .init(accent: "#00FFAA")))
        XCTAssertEqual(AppearanceColors.accentHex(appearance: appearance, mode: .light), "#FF6B4A")
        XCTAssertEqual(AppearanceColors.accentHex(appearance: appearance, mode: .dark), "#00FFAA")
    }

    func testRadiusScaling() {
        XCTAssertEqual(WidgetAppearance.empty.scaledRadius(14), 14)
        XCTAssertEqual(WidgetAppearance.empty.scaledRadius(1.5), 1.5)
        XCTAssertEqual(WidgetAppearance(cornerRadius: 12).scaledRadius(18), 18)
        XCTAssertEqual(WidgetAppearance(cornerRadius: 0).scaledRadius(18), 0)
        XCTAssertEqual(WidgetAppearance(cornerRadius: 24).scaledRadius(14), 28)
        XCTAssertEqual(WidgetAppearance(cornerRadius: 6).scaledRadius(14), 7)
        XCTAssertEqual(WidgetAppearance(cornerRadius: 20).scaledRadius(10), 17)
        XCTAssertEqual(WidgetAppearance(cornerRadius: 28).scaledRadius(20), 47)
    }
}
