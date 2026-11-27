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
                .font(level <= 1 ? .title3.weight(.bold) : (level == 2 ? .headline : .subheadline.weight(.semibold)))
                .accessibilityAddTraits(.isHeader)
                .fixedSize(horizontal: false, vertical: true)
        case .bullet(let text):
            listRow(marker: "•", text: text)
        case .numbered(let index, let text):
            listRow(marker: "\(index).", text: text)
        case .quote(let text):
            HStack(alignment: .top, spacing: 8) {
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(Color.secondary.opacity(0.4))
                    .frame(width: 3)
                Text(MarkdownText.attributed(text))
                    .font(.body.italic())
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        case .code(let text):
            Text(text)
                .font(.system(.footnote, design: .monospaced))
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color(.tertiarySystemFill)))
        case .paragraph(let text):
            Text(MarkdownText.attributed(text))
                .font(.body)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func listRow(marker: String, text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(marker)
                .font(.body.weight(.semibold))
                .accessibilityHidden(true)
            Text(MarkdownText.attributed(text))
                .font(.body)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
#endif
