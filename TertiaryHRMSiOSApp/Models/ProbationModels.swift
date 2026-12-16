import Foundation

// MARK: - Probation and the Career Conversion Programme  (web 16 Dec 2026, `src/lib/probation.ts`)
//
// Staff have a probation period (default 3 months from the start date; never interns, never the
// directors). While it runs, and until a director passes or fails it, every leave and MC is filed as
// No Pay Leave by the server. Fail terminates the account. CCP is a tick on staff: one year from the
// start date. The server sends the same two objects on `/api/mobile/profile` (`employee.probation`,
// `employee.ccp`), on each `/api/mobile/employees` item (admins) and on
// `GET|POST|PATCH /api/employees/{id}/probation`.
//
// Both decode leniently and never throw: a missing field takes its default, and a value of the wrong
// shape gives the "nothing to show" object, so an older or changed server cannot fail a whole response.

/// Colour of a probation / CCP pill or tag (mapped to `Theme` in `ProbationViews.swift`).
enum ProbationTone: Equatable { case warning, danger, success, neutral }

struct Probation: Codable, Equatable {
    enum Phase: String {
        case none = "NONE", exempt = "EXEMPT", notStarted = "NOT_STARTED", onProbation = "ON_PROBATION"
        case reviewDue = "REVIEW_DUE", passed = "PASSED", failed = "FAILED"
        /// A phase this build does not know (a newer server).
        case unknown = "UNKNOWN"
    }

    /// False for interns and the directors.
    var applies = false
    var phaseCode = Phase.none.rawValue
    /// Leave and MC are unpaid now: on probation, or the period is over with no decision yet.
    var restricted = false
    /// "YYYY-MM-DD"
    var start: String? = nil
    /// "YYYY-MM-DD", the last day of probation.
    var end: String? = nil
    var daysLeft = 0
    /// "On probation", "Probation passed", "Probation ended: decision due" …
    var label = ""
    /// One ready-made sentence.
    var detail = ""
    var decidedAt: String? = nil
    var decidedBy: String? = nil
    /// There is a probation to pass or fail (the server still checks who is asking).
    var canDecide = false

    init(applies: Bool = false, phase: Phase = .none, restricted: Bool = false, start: String? = nil,
         end: String? = nil, daysLeft: Int = 0, label: String = "", detail: String = "",
         decidedAt: String? = nil, decidedBy: String? = nil, canDecide: Bool = false) {
        self.applies = applies; self.phaseCode = phase.rawValue; self.restricted = restricted
        self.start = start; self.end = end; self.daysLeft = daysLeft; self.label = label
        self.detail = detail; self.decidedAt = decidedAt; self.decidedBy = decidedBy; self.canDecide = canDecide
    }

    private enum K: String, CodingKey {
        case applies, phase, restricted, start, end, daysLeft, label, detail, decidedAt, decidedBy, canDecide
    }

    init(from decoder: Decoder) throws {
        guard let c = try? decoder.container(keyedBy: K.self) else { return }
        applies = (try? c.decodeIfPresent(Bool.self, forKey: .applies)) ?? false
        phaseCode = (try? c.decodeIfPresent(String.self, forKey: .phase)) ?? Phase.none.rawValue
        restricted = (try? c.decodeIfPresent(Bool.self, forKey: .restricted)) ?? false
        start = try? c.decodeIfPresent(String.self, forKey: .start)
        end = try? c.decodeIfPresent(String.self, forKey: .end)
        if let i = try? c.decodeIfPresent(Int.self, forKey: .daysLeft) { daysLeft = i }
        else if let d = try? c.decodeIfPresent(Double.self, forKey: .daysLeft) { daysLeft = Int(d) }
        label = (try? c.decodeIfPresent(String.self, forKey: .label)) ?? ""
        detail = (try? c.decodeIfPresent(String.self, forKey: .detail)) ?? ""
        decidedAt = try? c.decodeIfPresent(String.self, forKey: .decidedAt)
        decidedBy = try? c.decodeIfPresent(String.self, forKey: .decidedBy)
        canDecide = (try? c.decodeIfPresent(Bool.self, forKey: .canDecide)) ?? false
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: K.self)
        try c.encode(applies, forKey: .applies)
        try c.encode(phaseCode, forKey: .phase)
        try c.encode(restricted, forKey: .restricted)
        try c.encodeIfPresent(start, forKey: .start)
        try c.encodeIfPresent(end, forKey: .end)
        try c.encode(daysLeft, forKey: .daysLeft)
        try c.encode(label, forKey: .label)
        try c.encode(detail, forKey: .detail)
        try c.encodeIfPresent(decidedAt, forKey: .decidedAt)
        try c.encodeIfPresent(decidedBy, forKey: .decidedBy)
        try c.encode(canDecide, forKey: .canDecide)
    }

    var phase: Phase { Phase(rawValue: phaseCode.uppercased()) ?? .unknown }

    /// Has a probation to show: staff (not interns or the directors) with a period on file.
    var showsSection: Bool { applies && phase != .none && phase != .exempt }

    /// Amber while on probation or before it starts, red when a decision is due or it was failed,
    /// green once passed.
    var tone: ProbationTone {
        switch phase {
        case .onProbation, .notStarted: return .warning
        case .reviewDue, .failed: return .danger
        case .passed: return .success
        case .none, .exempt, .unknown: return .neutral
        }
    }

    /// The pill text: the server's label, else a fallback for the phase.
    var pillText: String {
        let l = label.trimmingCharacters(in: .whitespaces)
        if !l.isEmpty { return l }
        switch phase {
        case .onProbation: return "On probation"
        case .notStarted: return "Probation not started"
        case .reviewDue: return "Probation ended: decision due"
        case .passed: return "Probation passed"
        case .failed: return "Probation failed"
        case .none, .exempt, .unknown: return "No probation"
        }
    }
}

struct Ccp: Codable, Equatable {
    enum Phase: String {
        case none = "NONE", notStarted = "NOT_STARTED", active = "ACTIVE", over = "OVER"
        case unknown = "UNKNOWN"
    }

    /// Ticked as on the Career Conversion Programme.
    var ccp = false
    var phaseCode = Phase.none.rawValue
    var start: String? = nil
    var end: String? = nil
    /// "CCP", "CCP (over)" …
    var label = ""
    var detail = ""

    init(ccp: Bool = false, phase: Phase = .none, start: String? = nil, end: String? = nil,
         label: String = "", detail: String = "") {
        self.ccp = ccp; self.phaseCode = phase.rawValue; self.start = start; self.end = end
        self.label = label; self.detail = detail
    }

    private enum K: String, CodingKey { case ccp, phase, start, end, label, detail }

    init(from decoder: Decoder) throws {
        guard let c = try? decoder.container(keyedBy: K.self) else { return }
        ccp = (try? c.decodeIfPresent(Bool.self, forKey: .ccp)) ?? false
        phaseCode = (try? c.decodeIfPresent(String.self, forKey: .phase)) ?? Phase.none.rawValue
        start = try? c.decodeIfPresent(String.self, forKey: .start)
        end = try? c.decodeIfPresent(String.self, forKey: .end)
        label = (try? c.decodeIfPresent(String.self, forKey: .label)) ?? ""
        detail = (try? c.decodeIfPresent(String.self, forKey: .detail)) ?? ""
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: K.self)
        try c.encode(ccp, forKey: .ccp)
        try c.encode(phaseCode, forKey: .phase)
        try c.encodeIfPresent(start, forKey: .start)
        try c.encodeIfPresent(end, forKey: .end)
        try c.encode(label, forKey: .label)
        try c.encode(detail, forKey: .detail)
    }

    var phase: Phase { Phase(rawValue: phaseCode.uppercased()) ?? .unknown }

    /// Running or about to start: the Team list tags these; a CCP that is over is not tagged.
    var isCurrent: Bool { ccp && (phase == .active || phase == .notStarted) }

    /// Neutral while it runs, green once the year is over.
    var tone: ProbationTone { phase == .over ? .success : .neutral }

    var pillText: String {
        let l = label.trimmingCharacters(in: .whitespaces)
        return l.isEmpty ? "CCP" : l
    }
}

/// `GET | POST | PATCH /api/employees/{id}/probation`: one person's probation and CCP.
struct ProbationRecord: Decodable, Equatable {
    var employeeId: String? = nil
    var name: String? = nil
    /// The account status ("ACTIVE", "TERMINATED" after a failed probation).
    var status: String? = nil
    var startDate: String? = nil
    var probation: Probation? = nil
    var ccp: Ccp? = nil

    init(employeeId: String? = nil, name: String? = nil, status: String? = nil, startDate: String? = nil,
         probation: Probation? = nil, ccp: Ccp? = nil) {
        self.employeeId = employeeId; self.name = name; self.status = status
        self.startDate = startDate; self.probation = probation; self.ccp = ccp
    }

    private enum K: String, CodingKey { case employeeId, name, status, startDate, probation, ccp }

    init(from decoder: Decoder) throws {
        guard let c = try? decoder.container(keyedBy: K.self) else { return }
        employeeId = try? c.decodeIfPresent(String.self, forKey: .employeeId)
        name = try? c.decodeIfPresent(String.self, forKey: .name)
        status = try? c.decodeIfPresent(String.self, forKey: .status)
        startDate = try? c.decodeIfPresent(String.self, forKey: .startDate)
        probation = try? c.decodeIfPresent(Probation.self, forKey: .probation)
        ccp = try? c.decodeIfPresent(Ccp.self, forKey: .ccp)
    }

    /// Team → person: the "Probation and CCP" card shows for staff with probation, or anyone on CCP.
    /// Hidden for interns and the directors (no probation, not on CCP) and on a server that sends
    /// neither object.
    var showsCard: Bool { (probation?.applies ?? false) || (ccp?.ccp ?? false) }

    /// Pass / Fail buttons: there is a probation to decide and the viewer is an admin (role ADMIN;
    /// the server refuses everyone else, and refuses deciding your own).
    func showsDecision(viewerIsAdmin: Bool) -> Bool { viewerIsAdmin && (probation?.canDecide ?? false) }

    /// The account was terminated by a failed probation.
    var isTerminated: Bool { status?.uppercased() == "TERMINATED" }
}

/// A small tag on a Team row.
struct EmployeeTag: Identifiable, Equatable {
    enum Kind: String { case probation, probationEnded, ccp }
    let kind: Kind
    let text: String
    let tone: ProbationTone
    var id: String { kind.rawValue }
}

extension Employee {
    /// Team list tags (admins, staff rows): "On probation" while it runs or before it starts,
    /// "Probation ended" when a decision is due, and "CCP" while the programme runs or is about to.
    /// Interns and an older server (no objects) get none.
    var statusTags: [EmployeeTag] {
        guard intern != true else { return [] }
        var tags: [EmployeeTag] = []
        if let p = probation, p.applies {
            switch p.phase {
            case .onProbation, .notStarted:
                tags.append(EmployeeTag(kind: .probation, text: "On probation", tone: .warning))
            case .reviewDue:
                tags.append(EmployeeTag(kind: .probationEnded, text: "Probation ended", tone: .danger))
            default: break
            }
        }
        if let c = ccp, c.isCurrent {
            tags.append(EmployeeTag(kind: .ccp, text: "CCP", tone: .neutral))
        }
        return tags
    }
}

// MARK: - Applying for leave while on probation

enum ProbationLeave {
    /// Shown on the Apply for leave form before submitting.
    static let formNotice = "You are on probation, so there is no paid leave or paid MC yet. This request will be filed as No Pay Leave."
    /// The server's notice after such a request is filed (`PROBATION_LEAVE_MESSAGE`); used when a
    /// response says `onProbation` without a `notice`.
    static let filedNotice = "You are on probation, so there is no paid leave or paid MC yet. This request is filed as No Pay Leave."
}

/// The extra fields a successful `POST /api/leave` (201) may carry. All optional: a plain leave
/// request has none of them.
struct LeaveSubmitResult: Equatable {
    /// The request was filed as No Pay Leave (an intern's MC, or any leave while on probation).
    var convertedToNpl = false
    var onProbation = false
    var notice: String? = nil

    /// Reads the flags off the created leave request; anything else in the body is ignored, and a
    /// body that is not a JSON object gives the plain result.
    static func parse(_ data: Data) -> LeaveSubmitResult {
        guard let o = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return .init() }
        let notice = (o["notice"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        return LeaveSubmitResult(convertedToNpl: (o["convertedToNpl"] as? Bool) ?? false,
                                 onProbation: (o["onProbation"] as? Bool) ?? false,
                                 notice: notice?.isEmpty == false ? notice : nil)
    }

    /// The text of the "Request submitted" alert. `asNoPay`: the form itself sent No Pay Leave.
    func message(asNoPay: Bool) -> String {
        if onProbation { return notice ?? ProbationLeave.filedNotice }
        return asNoPay || convertedToNpl ? "Your No Pay Leave request was submitted for approval."
                                         : "Your leave request was submitted for approval."
    }
}
