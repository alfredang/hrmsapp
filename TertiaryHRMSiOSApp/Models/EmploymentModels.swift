import Foundation

/// The signed-in person's own employment details and job responsibilities (`summary.employment`,
/// web 26 Dec 2026; `src/lib/my-employment.ts`). The server sends ready-made text ("8 Jun 2026", "Full Time").
struct MyEmployment: Codable, Equatable {
    let employeeId: String
    var startDate: String? = nil
    var employmentType: String? = nil
    var department: String? = nil
    var managers: [String]? = nil
    var position: String? = nil
    var responsibilities: [String]? = nil

    /// The rows of the My Employment card, in the web card's order.
    var rows: [(label: String, value: String)] {
        [
            ("Employee ID", Self.text(employeeId)),
            ("Start date", Self.text(startDate)),
            ("Employment type", Self.text(employmentType)),
            ("Department", Self.text(department)),
            (Self.managerLabel(managers), Self.text(managers?.joined(separator: ", "))),
        ]
    }

    static func managerLabel(_ managers: [String]?) -> String { (managers?.count ?? 0) > 1 ? "Managers" : "Manager" }

    private static func text(_ s: String?) -> String {
        guard let s, !s.isEmpty else { return "—" }
        return s
    }
}
