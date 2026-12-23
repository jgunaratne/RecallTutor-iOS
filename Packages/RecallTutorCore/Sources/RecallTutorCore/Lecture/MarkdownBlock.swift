import Foundation

/// A piece of a lecture card, ready to lay out. Bold, links and the like are left in the
/// text for `AttributedString`, which doesn't handle anything larger.
public enum MarkdownBlock: Equatable, Sendable {
    case heading(level: Int, String)
    case paragraph(String)
    case bullets([String])
    case numbered([String])
    case table(header: [String], rows: [[String]])
    case chart(ChartSpec)
    case flow(FlowSpec)
    case code(String)
    /// A diagram or code that's still being written.
    case unfinished

    public static func parse(_ markdown: String) -> [MarkdownBlock] {
        var parser = Parser()
        for line in markdown.components(separatedBy: "\n") { parser.read(line) }
        return parser.finish()
    }
}

/// Reads a card line by line, collecting lines that belong together.
private struct Parser {
    private var blocks: [MarkdownBlock] = []
    private var paragraph: [String] = []
    private var bullets: [String] = []
    private var numbered: [String] = []
    private var table: [String] = []
    /// Between a pair of ``` lines.
    private var fence: (language: String, lines: [String])?

    mutating func read(_ rawLine: String) {
        let line = rawLine.trimmingCharacters(in: .whitespaces)

        if line.hasPrefix("```") {
            if let fence {
                finishFence(fence.language, fence.lines.joined(separator: "\n"))
                self.fence = nil
            } else {
                flush()
                fence = (line.dropFirst(3).trimmingCharacters(in: .whitespaces).lowercased(), [])
            }
        } else if fence != nil {
            fence?.lines.append(rawLine)
        } else if line.isEmpty || line.wholeMatch(of: /-{3,}|\*{3,}|_{3,}/) != nil {
            flush()
        } else if line.hasPrefix("|") {
            flushText()
            table.append(line)
        } else {
            flushTable()
            readText(line)
        }
    }

    private mutating func readText(_ line: String) {
        if let match = line.prefixMatch(of: /(#{1,6})\s+/) {
            flush()
            blocks.append(.heading(level: match.1.count, MathText.plain(String(line[match.range.upperBound...]))))
        } else if let match = line.prefixMatch(of: /[-*+]\s+/) {
            flushParagraph()
            bullets.append(MathText.plain(String(line[match.range.upperBound...])))
        } else if let match = line.prefixMatch(of: /\d+[.)]\s+/) {
            flushParagraph()
            numbered.append(MathText.plain(String(line[match.range.upperBound...])))
        } else {
            flushLists()
            paragraph.append(line)
        }
    }

    mutating func finish() -> [MarkdownBlock] {
        flush()
        return fence == nil ? blocks : blocks + [.unfinished]
    }

    // MARK: - Finishing blocks

    private mutating func flush() {
        flushText()
        flushTable()
    }

    private mutating func flushText() {
        flushParagraph()
        flushLists()
    }

    private mutating func flushParagraph() {
        guard !paragraph.isEmpty else { return }
        blocks.append(.paragraph(MathText.plain(paragraph.joined(separator: " "))))
        paragraph = []
    }

    private mutating func flushLists() {
        if !bullets.isEmpty { blocks.append(.bullets(bullets)) }
        if !numbered.isEmpty { blocks.append(.numbered(numbered)) }
        bullets = []
        numbered = []
    }

    private mutating func flushTable() {
        defer { table = [] }
        // One line isn't a table yet.
        guard table.count >= 2 else {
            blocks += table.map { .paragraph(MathText.plain($0)) }
            return
        }
        let cells = table.map { line in
            line.trimmingCharacters(in: CharacterSet(charactersIn: "| "))
                .components(separatedBy: "|")
                .map { MathText.plain($0.trimmingCharacters(in: .whitespaces)) }
        }
        // Leaves out the |---|---| line.
        let rows = cells.dropFirst().filter { row in
            !row.allSatisfy { $0.allSatisfy { "-:".contains($0) } }
        }
        blocks.append(.table(header: cells[0], rows: Array(rows)))
    }

    /// A diagram that can't be read is left out, because its JSON means nothing to a student.
    private mutating func finishFence(_ language: String, _ body: String) {
        switch language {
        case "chart":
            if let chart = try? JSONDecoder().decode(ChartSpec.self, from: Data(body.utf8)), !chart.data.isEmpty {
                blocks.append(.chart(chart))
            }
        case "flow":
            if let flow = try? JSONDecoder().decode(FlowSpec.self, from: Data(body.utf8)), !flow.steps.isEmpty {
                blocks.append(.flow(flow))
            }
        default:
            blocks.append(.code(body))
        }
    }
}
