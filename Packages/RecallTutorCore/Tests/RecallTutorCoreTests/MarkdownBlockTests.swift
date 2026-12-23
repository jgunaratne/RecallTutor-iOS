import Testing
@testable import RecallTutorCore

struct MarkdownBlockTests {
    @Test func readsEveryKindOfText() {
        let blocks = MarkdownBlock.parse("""
            ## Why it's blue
            Light **scatters**
            in the air.
            - one
            * two

            ---
            1. first
            2) second
            """)
        #expect(blocks == [
            .heading(level: 2, "Why it's blue"),
            .paragraph("Light **scatters** in the air."),
            .bullets(["one", "two"]),
            .numbered(["first", "second"]),
        ])
    }

    @Test func readsTables() {
        let blocks = MarkdownBlock.parse("| A | B |\n|---|:-:|\n| 1 | 2 |\nAfter")
        #expect(blocks == [.table(header: ["A", "B"], rows: [["1", "2"]]), .paragraph("After")])
        // The rest of it is still on its way.
        #expect(MarkdownBlock.parse("| A | B |") == [.paragraph("| A | B |")])
    }

    @Test func readsDiagramsAndCode() throws {
        let blocks = MarkdownBlock.parse("""
            ```chart
            {"type": "pie", "unit": "%", "data": [{"label": "A", "value": 30}]}
            ```
            ```flow
            {"steps": ["One", "Two"]}
            ```
            ```python
              print("- not a list")
            ```
            ```chart
            {"oops"
            ```
            """)
        try #require(blocks.count == 3)
        guard case .chart(let chart) = blocks[0], case .flow(let flow) = blocks[1] else {
            Issue.record("Expected a chart and a flow")
            return
        }
        #expect(chart.kind == .pie && chart.annotation(for: chart.data[0]) == "30%")
        #expect(flow.steps == ["One", "Two"])
        #expect(blocks[2] == .code("  print(\"- not a list\")"))
    }

    @Test func showsThatADiagramIsBeingDrawn() {
        #expect(MarkdownBlock.parse("Look:\n```chart\n{\"type\"") == [.paragraph("Look:"), .unfinished])
    }

    @Test(arguments: [
        (#"$E = mc^2$"#, "E = mc²"),
        (#"$$\frac{a}{b} \leq \infty$$"#, "(a)/(b) ≤ ∞"),
        (#"x \in S, \int f"#, "x ∈ S, ∫ f"),
        (#"\text{speed} = x^{10}"#, "speed = x^(10)"),
        ("H_{2}O", "H_(2)O"),
        // Not math.
        ("It costs $5 and $10.", "It costs $5 and $10."),
        ("let x = {1}", "let x = {1}"),
    ])
    func rewritesMath(latex: String, plain: String) {
        #expect(MathText.plain(latex) == plain)
    }
}

struct ChartSpecTests {
    private func chart(_ fields: String) throws -> ChartSpec {
        let blocks = MarkdownBlock.parse("```chart\n{\"type\": \"bar\", \"data\": [{\"label\": \"A\", \"value\": 30}], \(fields)}\n```")
        guard case .chart(let chart) = try #require(blocks.first) else { throw AIError.unreadableAnswer }
        return chart
    }

    @Test func putsLongUnitsOnTheAxis() throws {
        let people = try chart(#""yLabel": "Population", "unit": "millions""#)
        #expect(people.annotation(for: people.data[0]) == "30")
        #expect(people.valueAxisTitle == "Population (millions)")

        let price = try chart(#""unit": "$""#)
        #expect(price.annotation(for: price.data[0]) == "$30")
        #expect(price.valueAxisTitle == "$")
    }
}
