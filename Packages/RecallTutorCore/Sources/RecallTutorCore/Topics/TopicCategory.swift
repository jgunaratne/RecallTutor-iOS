/// Home screen topic sections, in display order.
public enum TopicCategory: String, CaseIterable, Sendable {
    case science = "Science"
    case humanities = "Humanities"
    case socialScience = "Social Science"
    case business = "Business & Finance"
    case technology = "Technology"
    case careers = "Jobs & Careers"

    /// SF Symbol shown next to the section title on the home screen.
    public var icon: String {
        switch self {
        case .science: "atom"
        case .humanities: "books.vertical"
        case .socialScience: "person.2"
        case .business: "chart.line.uptrend.xyaxis"
        case .technology: "cpu"
        case .careers: "briefcase"
        }
    }
}
