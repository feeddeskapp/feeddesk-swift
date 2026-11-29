#if canImport(UIKit)
import FeedDeskCore
import SwiftUI

enum MarkdownText {
    static func attributed(_ text: String) -> AttributedString {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        return (try? AttributedString(markdown: text, options: options)) ?? AttributedString(text)
    }
}

struct MarkdownView: View {
    let blocks: [MarkdownBlock]

    @Environment(\.feedDeskAppearance) private var appearance

    init(_ source: String) {
        blocks = MarkdownBlocks.parse(source)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                view(for: block)
            }
        }
        .tint(appearance.primary)
    }

    @ViewBuilder
    private func view(for block: MarkdownBlock) -> some View {
        switch block {
        case .heading(let level, let text):
            Text(MarkdownText.attributed(text))
                .font(level <= 1 ? appearance.font(.title3).weight(.bold) : (level == 2 ? appearance.font(.headline) : appearance.font(.subheadline).weight(.semibold)))
                .feedDeskTextColor()
                .accessibilityAddTraits(.isHeader)
                .fixedSize(horizontal: false, vertical: true)
        case .bullet(let text):
            listRow(marker: "•", text: text)
        case .numbered(let index, let text):
            listRow(marker: "\(index).", text: text)
        case .quote(let text):
            HStack(alignment: .top, spacing: 8) {
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(appearance.mutedText.opacity(0.4))
                    .frame(width: 3)
                Text(MarkdownText.attributed(text))
                    .font(appearance.font(.body).italic())
                    .foregroundColor(appearance.mutedText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        case .code(let text):
            Text(text)
                .font(.system(.footnote, design: .monospaced))
                .feedDeskTextColor()
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: appearance.radius(8)).fill(appearance.subtleFill))
        case .paragraph(let text):
            Text(MarkdownText.attributed(text))
                .font(appearance.font(.body))
                .feedDeskTextColor()
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func listRow(marker: String, text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(marker)
                .font(appearance.font(.body).weight(.semibold))
                .feedDeskTextColor()
                .accessibilityHidden(true)
            Text(MarkdownText.attributed(text))
                .font(appearance.font(.body))
                .feedDeskTextColor()
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
#endif
