import RecallTutorCore
import SwiftUI

/// The text and diagrams of a lecture card.
struct MarkdownText: View {
    let content: String

    var body: some View {
        // Identified by position, so that a card that's being written keeps the views it
        // already has.
        let blocks = MarkdownBlock.parse(content)
        VStack(alignment: .leading, spacing: 14) {
            ForEach(blocks.indices, id: \.self) { view(for: blocks[$0]) }
        }
    }

    @ViewBuilder
    private func view(for block: MarkdownBlock) -> some View {
        switch block {
        case .heading(let level, let text):
            Text(styled(text))
                .font(.serifDisplay(size: level <= 2 ? 22 : 17, weight: .semibold))
                .lineSpacing(4)
                .foregroundStyle(Theme.textPrimary)
                .padding(.top, 6)
        case .paragraph(let text):
            bodyText(text)
        case .bullets(let items):
            list(items) { _ in Text("•") }
        case .numbered(let items):
            list(items) {
                Text("\($0 + 1).")
                    .font(.appBody(size: 17, weight: .medium))
                    .monospacedDigit()
            }
        case .table(let header, let rows):
            table(header: header, rows: rows)
        case .chart(let chart):
            ChartBlockView(chart: chart)
        case .flow(let flow):
            FlowBlockView(flow: flow)
        case .code(let code):
            codeBlock(code)
        case .unfinished:
            unfinished
        }
    }

    /// Handles bold, italics, links and code within a line.
    private func styled(_ text: String) -> AttributedString {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        return (try? AttributedString(markdown: text, options: options)) ?? AttributedString(text)
    }

    private func bodyText(_ text: String) -> some View {
        Text(styled(text))
            .font(.appBody(size: 17))
            .lineSpacing(6)
            .foregroundStyle(Theme.textPrimary)
    }

    private func list(_ items: [String], @ViewBuilder marker: @escaping (Int) -> some View) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(items.indices, id: \.self) { index in
                HStack(alignment: .top, spacing: 10) {
                    marker(index).foregroundStyle(Theme.accent)
                    bodyText(items[index])
                }
            }
        }
    }

    /// Scrolls sideways, because wrapped code is hard to read.
    private func codeBlock(_ code: String) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            Text(code)
                .font(.system(.footnote, design: .monospaced))
                .foregroundStyle(Theme.textSecondary)
                .lineSpacing(4)
                .fixedSize(horizontal: true, vertical: false)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.statePill, in: .rect(cornerRadius: 8))
    }

    private var unfinished: some View {
        HStack(spacing: 8) {
            ProgressView().controlSize(.small).tint(Theme.accent)
            Text("Drawing…")
                .font(.appBody(size: 13))
                .foregroundStyle(Theme.textTertiary)
        }
        .frame(maxWidth: .infinity, minHeight: 60)
        .background(Theme.page.opacity(0.6), in: .rect(cornerRadius: 10))
    }

    // MARK: - Tables

    private func table(header: [String], rows: [[String]]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            Grid(alignment: .leading, horizontalSpacing: 0, verticalSpacing: 0) {
                row(header, weight: .semibold, color: Theme.textPrimary)
                    .background(Theme.statePill)
                ForEach(rows.indices, id: \.self) { index in
                    row(rows[index], weight: .regular, color: Theme.textSecondary)
                        .background(index.isMultiple(of: 2) ? .clear : Theme.borderSoft.opacity(0.5))
                }
            }
            .clipShape(.rect(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(Theme.borderSubtle, lineWidth: 0.5))
        }
    }

    private func row(_ cells: [String], weight: Font.Weight, color: Color) -> some View {
        GridRow {
            ForEach(cells.indices, id: \.self) { index in
                Text(styled(cells[index]))
                    .font(.appBody(size: 17, weight: weight))
                    .foregroundStyle(color)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}
