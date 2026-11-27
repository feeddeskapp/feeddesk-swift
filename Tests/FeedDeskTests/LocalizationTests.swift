import SwiftUI
import XCTest
@testable import FeedDesk
@testable import FeedDeskCore

final class LocalizationTests: XCTestCase {
    private let allCodes = Set(FeedDeskLanguages.supported)

    func testContractMappings() {
        XCTAssertEqual(LocaleResolver.contractMapping("no"), "nb")
        XCTAssertEqual(LocaleResolver.contractMapping("nn-NO"), "nb")
        XCTAssertEqual(LocaleResolver.contractMapping("iw_IL"), "he")
        XCTAssertEqual(LocaleResolver.contractMapping("zh-TW"), "zh-Hant")
        XCTAssertEqual(LocaleResolver.contractMapping("zh-HK"), "zh-Hant")
        XCTAssertEqual(LocaleResolver.contractMapping("zh-Hant-CN"), "zh-Hant")
        XCTAssertEqual(LocaleResolver.contractMapping("zh-Hans-TW"), "zh-Hans")
        XCTAssertEqual(LocaleResolver.contractMapping("zh-CN"), "zh-Hans")
        XCTAssertEqual(LocaleResolver.contractMapping("zh"), "zh-Hans")
        XCTAssertEqual(LocaleResolver.contractMapping("pt-BR"), "pt")
        XCTAssertEqual(LocaleResolver.contractMapping("tr_TR@calendar=gregorian"), "tr")
    }

    func testResolvesWithFallbacks() {
        let resolver = LocaleResolver(available: allCodes)
        XCTAssertEqual(resolver.resolve("de-AT"), "de")
        XCTAssertEqual(resolver.resolve("zh-Hant-TW"), "zh-Hant")
        XCTAssertEqual(resolver.resolve("xx-YY"), "en")
        XCTAssertEqual(LocaleResolver(available: ["tr"]).resolve("de"), "tr")
        XCTAssertEqual(LocaleResolver(available: ["tr", "pt-BR", "pt"]).resolve("pt_BR"), "pt-BR")
        XCTAssertEqual(LocaleResolver(available: ["tr", "en", "fr"]).candidates(for: "fr-CA"), ["fr", "en", "tr"])
    }

    func testRightToLeftLanguages() {
        XCTAssertTrue(FeedDeskLanguages.isRightToLeft("ar"))
        XCTAssertTrue(FeedDeskLanguages.isRightToLeft("ur-PK"))
        XCTAssertTrue(FeedDeskLanguages.isRightToLeft("iw"))
        XCTAssertFalse(FeedDeskLanguages.isRightToLeft("tr"))
    }

    func testLocalizerFallsBackPerKey() {
        let source = InMemoryStringTableSource([
            "tr": ["a": "A-tr", "b": "B-tr", "c": "C-tr", "rating": "{rating}/5"],
            "en": ["a": "A-en", "b": "B-en"],
            "de": ["a": "A-de"]
        ])
        let localizer = Localizer(requested: "de-DE", source: source)
        XCTAssertEqual(localizer.languageCode, "de")
        XCTAssertEqual(localizer("a"), "A-de")
        XCTAssertEqual(localizer("b"), "B-en")
        XCTAssertEqual(localizer("c"), "C-tr")
        XCTAssertEqual(localizer("missing"), "missing")
        XCTAssertEqual(localizer("rating", ["rating": "4"]), "4/5")
    }

    func testLocalizerRTLFlag() {
        let source = InMemoryStringTableSource(["tr": [:], "ar": [:]])
        XCTAssertTrue(Localizer(requested: "ar-SA", source: source).isRightToLeft)
        XCTAssertFalse(Localizer(requested: "fr", source: source).isRightToLeft)
    }

    func testBundledTurkishStringsLoad() throws {
        let codes = FeedDeskStrings.source.availableCodes()
        XCTAssertTrue(codes.contains("tr"))
        let table = try XCTUnwrap(FeedDeskStrings.source.table(for: "tr"))
        XCTAssertEqual(table["action.send"], "Gönder")
        let localizer = FeedDeskStrings.localizer(for: "tr-TR")
        XCTAssertEqual(localizer("form.rating.value", ["rating": "3"]), "3/5")
    }

    func testBundledTablesHaveSourceKeys() throws {
        let source = FeedDeskStrings.source
        let reference = try XCTUnwrap(source.table(for: "tr"))
        for code in source.availableCodes() {
            let table = try XCTUnwrap(source.table(for: code), code)
            XCTAssertTrue(allCodes.contains(code), "Unsupported locale file: \(code)")
            XCTAssertEqual(Set(table.keys).subtracting(reference.keys), [], "Unknown keys in \(code)")
        }
    }

    func testFaz1KeysFallBackToSourceLanguage() throws {
        let source = FeedDeskStrings.source
        let turkish = try XCTUnwrap(source.table(for: "tr"))
        for key in ["tab.board", "chat.subtitle.online", "marketing.title", "inbox.open", "roadmap.in_progress"] {
            XCTAssertNotNil(turkish[key], key)
        }
        let german = FeedDeskStrings.localizer(for: "de-DE")
        XCTAssertEqual(german.languageCode, "de")
        let expected = source.table(for: "de")?["tab.board"] ?? source.table(for: "en")?["tab.board"] ?? turkish["tab.board"]
        XCTAssertEqual(german("tab.board"), expected)
        XCTAssertNotEqual(german("chat.typing", ["name": "Ada"]), "chat.typing")
        XCTAssertFalse(german("chat.typing", ["name": "Ada"]).contains("{name}"))
    }

    func testHebrewUsesRightToLeftLayout() {
        let hebrew = FeedDeskStrings.localizer(for: "he-IL")
        XCTAssertEqual(hebrew.languageCode, "he")
        XCTAssertTrue(hebrew.isRightToLeft)
        XCTAssertEqual(hebrew.layoutDirection, .rightToLeft)
        XCTAssertEqual(FeedDeskStrings.localizer(for: "iw").layoutDirection, .rightToLeft)
        XCTAssertEqual(FeedDeskStrings.localizer(for: "tr").layoutDirection, .leftToRight)
    }

    func testEffectiveLanguageForIdentify() {
        XCTAssertEqual(FeedDeskStrings.effectiveLanguage(for: "pt-BR"), "pt")
        XCTAssertEqual(FeedDeskStrings.effectiveLanguage(for: "nn-NO"), "nb")
        XCTAssertEqual(FeedDeskStrings.effectiveLanguage(for: "xx-YY"), "en")
        XCTAssertEqual(FeedDeskStrings.localizer(for: "tr")("myFeedback.replies", ["count": "2"]), "2 yanıt")
    }
}
