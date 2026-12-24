import Charts
import RecallTutorCore
import SwiftUI

/// A bar, line or pie chart.
struct ChartBlockView: View {
    /// Slices of a pie, dark enough for white text. Bars and lines only need the first.
    private static let palette = [0xC2410C, 0x1E3A5F, 0x0F766E, 0x92400E, 0x57534E, 0x9F0B2D].map { Color(hex: $0) }
    private static let plotHeight: CGFloat = 190
    private static let rowHeight: CGFloat = 34

    let chart: ChartSpec

    private var points: [(offset: Int, element: ChartSpec.Point)] { Array(chart.data.enumerated()) }
    private var categoryName: String { chart.xLabel ?? "Label" }
    private var valueName: String { chart.yLabel ?? "Value" }

    var body: some View {
        DiagramCard(title: chart.title) {
            switch chart.kind {
            case .pie: pie
            case .line: line
            case .bar where chart.hasCrowdedLabels: horizontalBars
            case .bar: verticalBars
            }
        }
        // Labels run into each other beyond this.
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }

    // MARK: - Kinds

    private var pie: some View {
        Chart(points, id: \.offset) { _, point in
            SectorMark(angle: .value(valueName, point.value), innerRadius: .ratio(0.55), angularInset: 1.5)
                .foregroundStyle(by: .value(categoryName, point.label))
                .cornerRadius(3)
                .annotation(position: .overlay) {
                    annotation(point, weight: .bold, color: .white)
                }
        }
        .chartForegroundStyleScale(range: Self.palette)
        .chartLegend(position: .bottom, alignment: .leading, spacing: 8)
        // The legend wraps when there's a lot in it.
        .frame(height: chart.data.count > 4 ? 230 : Self.plotHeight)
    }

    private var line: some View {
        Chart(points, id: \.offset) { _, point in
            LineMark(x: .value(categoryName, point.label), y: .value(valueName, point.value))
                .foregroundStyle(Theme.accent)
                .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))
            PointMark(x: .value(categoryName, point.label), y: .value(valueName, point.value))
                .foregroundStyle(Theme.accent)
                .annotation(position: .top) { annotation(point) }
        }
        .chartXAxis {
            AxisMarks { _ in
                AxisGridLine()
                AxisTick()
                AxisValueLabel(orientation: chart.hasCrowdedLabels ? .verticalReversed : .horizontal)
                    .font(.appBody(size: 13))
            }
        }
        .chartYAxis { valueAxis }
        .chartYAxisLabel(position: .leading, alignment: .center) { valueAxisTitle }
        // Upright labels go below the plot.
        .frame(height: Self.plotHeight + (chart.hasCrowdedLabels ? min(CGFloat(chart.longestLabel) * 5, 80) : 0))
    }

    private var verticalBars: some View {
        Chart(points, id: \.offset) { _, point in
            BarMark(x: .value(categoryName, point.label), y: .value(valueName, point.value))
                .foregroundStyle(Theme.accent)
                .cornerRadius(3)
                .annotation(position: .top) { annotation(point, weight: .medium) }
        }
        .chartXAxis { AxisMarks { AxisValueLabel().font(.appBody(size: 13)) } }
        .chartYAxis { valueAxis }
        .chartYAxisLabel(position: .leading, alignment: .center) { valueAxisTitle }
        .frame(height: Self.plotHeight)
    }

    /// Every label gets a line to itself.
    private var horizontalBars: some View {
        Chart(points, id: \.offset) { _, point in
            BarMark(x: .value(valueName, point.value), y: .value(categoryName, point.label))
                .foregroundStyle(Theme.accent)
                .cornerRadius(3)
                .annotation(position: .trailing) { annotation(point, weight: .medium) }
        }
        .chartYAxis { AxisMarks { AxisValueLabel().font(.appBody(size: 13)) } }
        .chartXAxis { valueAxis }
        .chartXAxisLabel(alignment: .center) { valueAxisTitle }
        .frame(height: CGFloat(chart.data.count) * Self.rowHeight + (chart.valueAxisTitle == nil ? 30 : 48))
    }

    // MARK: - Parts

    private var valueAxis: some AxisContent {
        AxisMarks {
            AxisGridLine()
            AxisValueLabel().font(.appBody(size: 13))
        }
    }

    private func annotation(
        _ point: ChartSpec.Point, weight: Font.Weight = .regular, color: Color = Theme.textSecondary
    ) -> some View {
        Text(chart.annotation(for: point))
            .font(.appBody(size: 13, weight: weight))
            .foregroundStyle(color)
    }

    @ViewBuilder
    private var valueAxisTitle: some View {
        if let title = chart.valueAxisTitle {
            Text(title)
                .font(.appBody(size: 13))
                .foregroundStyle(Theme.textTertiary)
        }
    }
}
