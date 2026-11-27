import Foundation

package enum MarkdownBlock: Sendable, Equatable {
    case heading(level: Int, text: String)
    case bullet(text: String)
    case numbered(index: String, text: String)
    case quote(text: String)
    case code(text: String)
    case paragraph(text: String)
}

package enum MarkdownBlocks {
    package static func parse(_ source: String) -> [MarkdownBlock] {
        var blocks: [MarkdownBlock] = []
        var paragraph: [String] = []
        var code: [String]?

        func flushParagraph() {
            guard !paragraph.isEmpty else { return }
            blocks.append(.paragraph(text: paragraph.joined(separator: "\n")))
            paragraph = []
        }

        for rawLine in source.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n") {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("```") {
                if let lines = code {
                    blocks.append(.code(text: lines.joined(separator: "\n")))
                    code = nil
                } else {
                    flushParagraph()
                    code = []
                }
                continue
            }
            if code != nil {
                code?.append(rawLine)
                continue
            }
            if line.isEmpty {
                flushParagraph()
                continue
            }
            if let heading = heading(in: line) {
                flushParagraph()
                blocks.append(heading)
            } else if let bullet = strip(prefixes: ["- ", "* ", "+ "], from: line) {
                flushParagraph()
                blocks.append(.bullet(text: bullet))
            } else if let numbered = numbered(in: line) {
                flushParagraph()
                blocks.append(numbered)
            } else if let quote = strip(prefixes: ["> ", ">"], from: line) {
                flushParagraph()
                blocks.append(.quote(text: quote))
            } else {
                paragraph.append(line)
            }
        }
        if let lines = code {
            blocks.append(.code(text: lines.joined(separator: "\n")))
        }
        flushParagraph()
        return blocks
    }

    private static func heading(in line: String) -> MarkdownBlock? {
        let hashes = line.prefix(while: { $0 == "#" }).count
        guard (1...6).contains(hashes) else { return nil }
        let rest = line.dropFirst(hashes)
        guard rest.first == " " else { return nil }
        return .heading(level: hashes, text: rest.trimmingCharacters(in: .whitespaces))
    }

    private static func numbered(in line: String) -> MarkdownBlock? {
        let digits = line.prefix(while: \.isNumber)
        guard !digits.isEmpty, digits.count <= 3 else { return nil }
        let rest = line.dropFirst(digits.count)
        guard rest.hasPrefix(". ") || rest.hasPrefix(") ") else { return nil }
        return .numbered(index: String(digits), text: rest.dropFirst(2).trimmingCharacters(in: .whitespaces))
    }

    private static func strip(prefixes: [String], from line: String) -> String? {
        for prefix in prefixes where line.hasPrefix(prefix) {
            return String(line.dropFirst(prefix.count)).trimmingCharacters(in: .whitespaces)
        }
        return nil
    }
}
