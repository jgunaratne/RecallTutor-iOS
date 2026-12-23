import Foundation

/// A chart in a lecture, written by Gemini as JSON.
public struct ChartSpec: Decodable, Equatable, Sendable {
    public struct Point: Decodable, Equatable, Sendable {
        public var label: String
        public var value: Double
    }

    public enum Kind: Sendable {
        case bar, line, pie
    }

    public var title: String?
    public var xLabel: String?
    public var yLabel: String?
    public var data: [Point]
    private var type: String
    private var unit: String?

    public var kind: Kind {
        switch type {
        case "pie": .pie
        case "line": .line
        default: .bar
        }
    }

    /// Lectures from before charts had units don't have one.
    private var trimmedUnit: String { unit?.trimmingCharacters(in: .whitespaces) ?? "" }

    /// The value with its unit: "30%", "$30" or "30 km".
    private func valueWithUnit(_ value: Double) -> String {
        let number = value.formatted(), unit = trimmedUnit
        return switch unit {
        case "": number
        case "%": number + unit
        case "$", "€", "£", "¥": unit + number
        default: "\(number) \(unit)"
        }
    }

    /// What to write next to a point. A long unit goes on the axis, rather than being
    /// repeated for every point. Pie charts have no axis.
    public func annotation(for point: Point) -> String {
        kind == .pie || trimmedUnit.count <= 3 ? valueWithUnit(point.value) : point.value.formatted()
    }

    /// Such as "Population (millions)", or just the unit if there's no label.
    public var valueAxisTitle: String? {
        let unit = trimmedUnit
        guard let label = yLabel, !label.isEmpty else { return unit.isEmpty ? nil : unit }
        return unit.isEmpty || label.localizedCaseInsensitiveContains(unit) ? label : "\(label) (\(unit))"
    }

    public var longestLabel: Int { data.map(\.label.count).max() ?? 0 }

    /// Whether the labels would run into each other side by side.
    public var hasCrowdedLabels: Bool {
        data.count > 6 || longestLabel > 8 || data.reduce(0) { $0 + $1.label.count } > 32
    }
}

/// The steps of a process in a lecture, written by Gemini as JSON.
public struct FlowSpec: Decodable, Equatable, Sendable {
    public var title: String?
    public var steps: [String]
}
