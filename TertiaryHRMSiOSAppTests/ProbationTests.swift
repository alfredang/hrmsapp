import XCTest
@testable import TertiaryHRMSiOSApp

/// Probation and CCP (web 16 Dec 2026): the objects on `/api/mobile/profile`, `/api/mobile/employees`
/// and `/api/employees/{id}/probation` decode with and without the new fields, and the pill, tag,
/// card and leave-notice rules follow the phase.
final class ProbationTests: XCTestCase {
    private func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
        try JSONDecoder().decode(T.self, from: Data(json.utf8))
    }

    private let onProbation = """
    {"applies":true,"phase":"ON_PROBATION","restricted":true,"start":"2026-10-07","end":"2027-01-06","daysLeft":22,
     "label":"On probation","detail":"On probation 7 Oct 2026 to 6 Jan 2027 (22 days left).","decidedAt":null,"decidedBy":null,"canDecide":true}
    """
    private let ccpActive = """
    {"ccp":true,"phase":"ACTIVE","start":"2026-10-07","end":"2027-10-06","label":"CCP","detail":"Career Conversion Programme: 7 Oct 2026 to 6 Oct 2027."}
    """
    private let profileBase = """
    "id":"e5","employeeId":"E0041","name":"Marcus Wong","email":"marcus@tertiaryinfotech.com","phone":null,
    "position":null,"department":null,"employmentType":"FULL_TIME","nationality":"Singaporean","gender":"MALE",
    "dateOfBirth":null,"address":null,"startDate":"2026-10-07T00:00:00.000Z","endDate":null,"status":"ACTIVE",
    "avatarUrl":null,"monthlyLeaveRate":null,"roles":["STAFF"],"role":"STAFF"
    """
    private let employeeBase = """
    "id":"e5","employeeId":"E0041","name":"Marcus Wong","position":null,"department":null,"avatarUrl":null,
    "email":null,"phone":null,"employmentType":"FULL_TIME","startDate":null
    """

    // MARK: Decoding

    func testProfileDecodesProbationAndCcp() throws {
        let r = try decode(ProfileResponse.self,
                           "{\"employee\":{\(profileBase),\"probation\":\(onProbation),\"ccp\":\(ccpActive)}}")
        let p = try XCTUnwrap(r.employee?.probation)
        XCTAssertTrue(p.applies)
        XCTAssertEqual(p.phase, .onProbation)
        XCTAssertTrue(p.restricted)
        XCTAssertEqual(p.start, "2026-10-07")
        XCTAssertEqual(p.end, "2027-01-06")
        XCTAssertEqual(p.daysLeft, 22)
        XCTAssertEqual(p.label, "On probation")
        XCTAssertTrue(p.canDecide)
        XCTAssertNil(p.decidedBy)
        let c = try XCTUnwrap(r.employee?.ccp)
        XCTAssertTrue(c.ccp)
        XCTAssertEqual(c.phase, .active)
        XCTAssertEqual(c.end, "2027-10-06")
    }

    /// An older server: no `probation`, no `ccp`. The profile still decodes and shows no section.
    func testProfileWithoutTheNewFields() throws {
        let r = try decode(ProfileResponse.self, "{\"employee\":{\(profileBase)}}")
        XCTAssertEqual(r.employee?.name, "Marcus Wong")
        XCTAssertNil(r.employee?.probation)
        XCTAssertNil(r.employee?.ccp)
    }

    /// The Team list sends null for non-admins, and nothing at all on an older server.
    func testEmployeesDecodeWithNullMissingAndMalformedObjects() throws {
        let r = try decode(EmployeesResponse.self, """
        {"isAdmin":true,"employees":[
          {\(employeeBase),"intern":false,"probation":\(onProbation),"ccp":\(ccpActive)},
          {\(employeeBase),"intern":false,"probation":null,"ccp":null},
          {\(employeeBase)},
          {\(employeeBase),"probation":"soon","ccp":[1,2]},
          {\(employeeBase),"probation":{"applies":"yes","phase":7,"daysLeft":"many"},"ccp":{}}
        ]}
        """)
        XCTAssertEqual(r.employees.count, 5, "one odd row never fails the whole list")
        XCTAssertEqual(r.employees[0].probation?.phase, .onProbation)
        XCTAssertNil(r.employees[1].probation)
        XCTAssertNil(r.employees[2].ccp)
        // The wrong shape gives the "nothing to show" object.
        XCTAssertEqual(r.employees[3].probation, Probation())
        XCTAssertEqual(r.employees[3].ccp, Ccp())
        XCTAssertEqual(r.employees[4].probation, Probation())
        XCTAssertFalse(r.employees[4].probation?.showsSection ?? true)
        XCTAssertTrue(r.employees[3].statusTags.isEmpty)
    }

    func testPartialAndUnknownValues() throws {
        let p = try decode(Probation.self, #"{"applies":true,"phase":"EXTENDED","daysLeft":3.0}"#)
        XCTAssertEqual(p.phase, .unknown)
        XCTAssertEqual(p.daysLeft, 3)
        XCTAssertFalse(p.restricted)
        XCTAssertFalse(p.canDecide)
        XCTAssertEqual(p.tone, .neutral)
        XCTAssertEqual(try decode(Ccp.self, #"{"ccp":true,"phase":"PAUSED"}"#).phase, .unknown)
    }

    func testProbationRecordDecodes() throws {
        let r = try decode(ProbationRecord.self, """
        {"employeeId":"e5","name":"Marcus Wong","status":"ACTIVE","startDate":"2026-10-07T00:00:00.000Z",
         "probation":\(onProbation),"ccp":\(ccpActive)}
        """)
        XCTAssertEqual(r.employeeId, "e5")
        XCTAssertTrue(r.showsCard)
        XCTAssertFalse(r.isTerminated)
        XCTAssertTrue(r.showsDecision(viewerIsAdmin: true))
        XCTAssertFalse(r.showsDecision(viewerIsAdmin: false), "only an admin gets Pass / Fail")

        let failed = try decode(ProbationRecord.self, """
        {"employeeId":"e5","name":"Marcus Wong","status":"TERMINATED","startDate":null,
         "probation":{"applies":true,"phase":"FAILED","restricted":false,"start":"2026-10-07","end":"2027-01-06","daysLeft":0,
                      "label":"Probation failed","detail":"Failed.","decidedAt":"2026-12-16T02:00:00.000Z","decidedBy":"Alfred Ang","canDecide":false},
         "ccp":{"ccp":false,"phase":"NONE","start":null,"end":null,"label":"Not on CCP","detail":""}}
        """)
        XCTAssertTrue(failed.isTerminated)
        XCTAssertEqual(failed.probation?.decidedBy, "Alfred Ang")
        XCTAssertFalse(failed.showsDecision(viewerIsAdmin: true), "nothing left to decide")
        XCTAssertTrue(failed.showsCard)
    }

    /// A server without the fields (or an unrelated body) gives a record with no card.
    func testProbationRecordWithoutFieldsHidesTheCard() throws {
        XCTAssertFalse(try decode(ProbationRecord.self, #"{"employeeId":"e1","name":"A"}"#).showsCard)
        XCTAssertFalse(try decode(ProbationRecord.self, "[]").showsCard)
    }

    // MARK: Pill

    func testPillToneFollowsThePhase() {
        func tone(_ phase: Probation.Phase) -> ProbationTone { Probation(applies: true, phase: phase).tone }
        XCTAssertEqual(tone(.onProbation), .warning)
        XCTAssertEqual(tone(.notStarted), .warning)
        XCTAssertEqual(tone(.reviewDue), .danger)
        XCTAssertEqual(tone(.failed), .danger)
        XCTAssertEqual(tone(.passed), .success)
        XCTAssertEqual(tone(.none), .neutral)
        XCTAssertEqual(tone(.exempt), .neutral)
    }

    func testSectionShowsOnlyForStaffWithAProbation() {
        for phase in [Probation.Phase.notStarted, .onProbation, .reviewDue, .passed, .failed] {
            XCTAssertTrue(Probation(applies: true, phase: phase).showsSection, "\(phase)")
        }
        XCTAssertFalse(Probation(applies: true, phase: Probation.Phase.none).showsSection)
        XCTAssertFalse(Probation(applies: false, phase: .exempt).showsSection, "directors")
        XCTAssertFalse(Probation(applies: false, phase: .onProbation).showsSection, "applies wins")
    }

    func testPillTextIsTheServerLabelElseAFallback() {
        XCTAssertEqual(Probation(applies: true, phase: .reviewDue, label: "Probation ended: decision due").pillText,
                       "Probation ended: decision due")
        XCTAssertEqual(Probation(applies: true, phase: .passed, label: " ").pillText, "Probation passed")
        XCTAssertEqual(Ccp(ccp: true, phase: .over, label: "CCP (over)").pillText, "CCP (over)")
        XCTAssertEqual(Ccp(ccp: true, phase: .active).pillText, "CCP")
    }

    // MARK: Team tags

    private func person(intern: Bool? = false, _ probation: Probation?, _ ccp: Ccp?) -> Employee {
        Employee(id: "e", employeeId: "E1", name: "N", position: nil, department: nil, avatarUrl: nil,
                 email: nil, phone: nil, employmentType: "FULL_TIME", startDate: nil, intern: intern,
                 probation: probation, ccp: ccp)
    }

    func testTeamTags() {
        let on = Probation(applies: true, phase: .onProbation), soon = Probation(applies: true, phase: .notStarted)
        let due = Probation(applies: true, phase: .reviewDue), passed = Probation(applies: true, phase: .passed)
        XCTAssertEqual(person(on, nil).statusTags.map(\.text), ["On probation"])
        XCTAssertEqual(person(soon, nil).statusTags.map(\.kind), [.probation])
        XCTAssertEqual(person(due, nil).statusTags, [EmployeeTag(kind: .probationEnded, text: "Probation ended", tone: .danger)])
        XCTAssertEqual(person(on, nil).statusTags.first?.tone, .warning)
        XCTAssertTrue(person(passed, nil).statusTags.isEmpty)
        XCTAssertTrue(person(Probation(applies: true, phase: .failed), nil).statusTags.isEmpty)

        XCTAssertEqual(person(passed, Ccp(ccp: true, phase: .active)).statusTags.map(\.text), ["CCP"])
        XCTAssertEqual(person(on, Ccp(ccp: true, phase: .notStarted)).statusTags.map(\.text), ["On probation", "CCP"])
        XCTAssertTrue(person(passed, Ccp(ccp: true, phase: .over)).statusTags.isEmpty, "a CCP that is over is not tagged")
        XCTAssertTrue(person(passed, Ccp(ccp: false, phase: .active)).statusTags.isEmpty)

        XCTAssertTrue(person(nil, nil).statusTags.isEmpty, "older server")
        XCTAssertTrue(person(intern: true, on, Ccp(ccp: true, phase: .active)).statusTags.isEmpty, "staff rows only")
        XCTAssertTrue(person(Probation(applies: false, phase: .onProbation), nil).statusTags.isEmpty)
    }

    // MARK: Team → person card

    func testCardHiddenForInternsDirectorsAndOlderServers() {
        let intern = ProbationRecord(probation: Probation(applies: false, phase: Probation.Phase.none), ccp: Ccp())
        XCTAssertFalse(intern.showsCard)
        XCTAssertFalse(ProbationRecord().showsCard)
        XCTAssertTrue(ProbationRecord(probation: Probation(applies: true, phase: .passed), ccp: Ccp()).showsCard)
        XCTAssertTrue(ProbationRecord(probation: Probation(applies: false, phase: .exempt),
                                      ccp: Ccp(ccp: true, phase: .active)).showsCard, "on CCP")
    }

    func testOnlyRoleAdminDecides() {
        func user(_ role: String?, _ roles: [String]?) -> SessionUser {
            SessionUser(id: "u", email: "a@b.c", name: "A", role: role, roles: roles, employeeId: "e")
        }
        XCTAssertTrue(AuthViewModel.isAdminRole(user("ADMIN", ["ADMIN", "HR"])))
        XCTAssertTrue(AuthViewModel.isAdminRole(user(nil, ["admin"])))
        XCTAssertFalse(AuthViewModel.isAdminRole(user("HR", ["HR", "MANAGER"])), "the server refuses HR and managers")
        XCTAssertFalse(AuthViewModel.isAdminRole(user("STAFF", ["STAFF"])))
        XCTAssertFalse(AuthViewModel.isAdminRole(nil))
    }

    // MARK: Applying for leave

    func testLeaveResultOnProbation() {
        let body = #"{"id":"lr1","status":"PENDING","convertedToNpl":true,"onProbation":true,"notice":"You are on probation, so there is no paid leave or paid MC yet. This request is filed as No Pay Leave."}"#
        let r = LeaveSubmitResult.parse(Data(body.utf8))
        XCTAssertTrue(r.convertedToNpl)
        XCTAssertTrue(r.onProbation)
        XCTAssertEqual(r.message(asNoPay: true), ProbationLeave.filedNotice)
        // `onProbation` without a notice still explains itself.
        let bare = LeaveSubmitResult.parse(Data(#"{"id":"lr1","convertedToNpl":true,"onProbation":true}"#.utf8))
        XCTAssertEqual(bare.message(asNoPay: false), ProbationLeave.filedNotice)
    }

    func testLeaveResultWithoutTheNewFields() {
        let plain = LeaveSubmitResult.parse(Data(#"{"id":"lr1","status":"PENDING"}"#.utf8))
        XCTAssertEqual(plain, LeaveSubmitResult())
        XCTAssertEqual(plain.message(asNoPay: false), "Your leave request was submitted for approval.")
        XCTAssertEqual(plain.message(asNoPay: true), "Your No Pay Leave request was submitted for approval.")
        // An intern's MC filed as No Pay Leave by the server.
        let intern = LeaveSubmitResult.parse(Data(#"{"id":"lr2","convertedToNpl":true}"#.utf8))
        XCTAssertFalse(intern.onProbation)
        XCTAssertEqual(intern.message(asNoPay: false), "Your No Pay Leave request was submitted for approval.")
        XCTAssertEqual(LeaveSubmitResult.parse(Data()), LeaveSubmitResult())
        XCTAssertEqual(LeaveSubmitResult.parse(Data("[]".utf8)), LeaveSubmitResult())
    }

    /// The server's 400 while on probation (`code: "ON_PROBATION"`) shows its own message.
    func testOnProbationErrorShowsTheServerMessage() {
        let body = #"{"error":"You are on probation, so there is no annual leave to replace a No Pay Leave day with.","code":"ON_PROBATION"}"#
        let err = LeaveSubmitError.parse(status: 400, data: Data(body.utf8))
        XCTAssertEqual(err.errorDescription, "You are on probation, so there is no annual leave to replace a No Pay Leave day with.")
        XCTAssertFalse(err.suggestsNoPayLeave)
    }

    func testDayFormatting() {
        XCTAssertEqual(Fmt.day("2026-10-07"), "7 Oct 2026")
        XCTAssertEqual(Fmt.day("2027-01-06"), "6 Jan 2027")
        XCTAssertEqual(Fmt.day(nil), "—")
        XCTAssertEqual(Fmt.day(""), "—")
    }

    // MARK: Preview data

    func testPreviewDataCoversEveryState() {
        let people = PreviewData.employees.employees
        XCTAssertTrue(people.allSatisfy { $0.probation != nil && $0.ccp != nil })
        XCTAssertEqual(people.first { $0.id == "e5" }?.statusTags.map(\.text), ["On probation", "CCP"])
        XCTAssertEqual(people.first { $0.id == "e6" }?.statusTags.map(\.text), ["Probation ended"])
        XCTAssertTrue(people.filter { $0.intern == true }.allSatisfy { $0.statusTags.isEmpty })
        XCTAssertFalse(PreviewData.probationRecord(id: "e1").showsCard, "director")
        XCTAssertFalse(PreviewData.probationRecord(id: "e7").showsCard, "intern")
        XCTAssertEqual(PreviewData.probationRecord(id: "e5", decided: true).probation?.phase, .passed)
        let failed = PreviewData.probationRecord(id: "e5", decided: false)
        XCTAssertEqual(failed.probation?.phase, .failed)
        XCTAssertTrue(failed.isTerminated)
        XCTAssertEqual(PreviewData.probationRecord(id: "e5", ccp: false).ccp?.ccp, false)
    }
}
