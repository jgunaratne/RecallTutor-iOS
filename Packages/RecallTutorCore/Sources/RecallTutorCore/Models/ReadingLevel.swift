public enum ReadingLevel: String, Codable, CaseIterable, Identifiable, Sendable {
    case elementary, middle, high, university

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .elementary: "Elementary"
        case .middle: "Middle school"
        case .high: "High school"
        case .university: "University"
        }
    }
}
