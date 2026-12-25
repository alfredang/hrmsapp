import XCTest
@testable import TertiaryHRMSiOSApp

/// My Employment and Job Responsibilities (web 26 Dec 2026): `summary.employment`, `profile.managers|jobResponsibilities`.
final class EmploymentTests: XCTestCase {
    private func summary(_ extra: String) throws -> DashboardSummary {
        try JSONDecoder().decode(DashboardSummary.self, from: Data("""
        {"name":"A","role":"STAFF","isAdmin":false,"expenseYtd":0,"pendingLeaves":0,"pendingClaims":0\(extra)}
        """.utf8))
    }

    func testDecodesEmploymentAndBuildsTheRows() throws {
        let e = try XCTUnwrap(summary("""
        ,"employment":{"id":"x","employeeId":"E0014","startDate":"8 Jun 2026","employmentType":"Full Time","department":"Training",
         "managers":["TAN SOIK CHING"],"position":"Trainer","responsibilities":["Support training","Handle PEI"]}
        """).employment)
        XCTAssertEqual(e.rows.map(\.label), ["Employee ID", "Start date", "Employment type", "Department", "Manager"])
        XCTAssertEqual(e.rows.map(\.value), ["E0014", "8 Jun 2026", "Full Time", "Training", "TAN SOIK CHING"])
        XCTAssertEqual(e.responsibilities, ["Support training", "Handle PEI"])
    }

    func testBlanksAndSeveralManagers() throws {
        let e = try XCTUnwrap(summary(#","employment":{"employeeId":"E1","startDate":null,"department":null,"managers":["A","B"]}"#).employment)
        XCTAssertEqual(e.rows.map(\.value), ["E1", "—", "—", "—", "A, B"])
        XCTAssertEqual(e.rows.last?.label, "Managers")
        XCTAssertEqual(MyEmployment(employeeId: "E1", managers: []).rows.last?.value, "—")
    }

    func testOlderServerNullAndWrongShapeShowNothing() throws {
        XCTAssertNil(try summary("").employment)
        XCTAssertNil(try summary(#","employment":null"#).employment)
        XCTAssertNil(try summary(#","employment":"soon""#).employment, "never fails Home")
    }
}
