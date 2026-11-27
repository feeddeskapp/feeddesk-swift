import XCTest
@testable import FeedDeskCore

final class MarkdownBlocksTests: XCTestCase {
    func testParsesCommonBlocks() {
        let source = """
        ## Yenilikler
        Koyu tema **eklendi**.
        İkinci satır.

        - Hızlı açılış
        * [Link](https://feeddesk.app)
        1. Birinci
        > Not
        ```
        let x = 1
        ```
        #etiket
        """
        XCTAssertEqual(MarkdownBlocks.parse(source), [
            .heading(level: 2, text: "Yenilikler"),
            .paragraph(text: "Koyu tema **eklendi**.\nİkinci satır."),
            .bullet(text: "Hızlı açılış"),
            .bullet(text: "[Link](https://feeddesk.app)"),
            .numbered(index: "1", text: "Birinci"),
            .quote(text: "Not"),
            .code(text: "let x = 1"),
            .paragraph(text: "#etiket")
        ])
    }

    func testEmptySource() {
        XCTAssertEqual(MarkdownBlocks.parse("\n\n"), [])
    }
}
