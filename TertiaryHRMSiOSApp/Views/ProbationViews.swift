import SwiftUI

// Probation and the Career Conversion Programme (web 16 Dec 2026): the Probation / CCP sections of
// My Profile, the tags on a Team row and the "Probation and CCP" card on Team → person.
// Models and the pill / tag rules are in `Models/ProbationModels.swift`.

extension ProbationTone {
    /// Amber, red, green, or the neutral brand blue.
    var color: Color {
        switch self {
        case .warning: return Theme.warning
        case .danger: return Theme.danger
        case .success: return Theme.success
        case .neutral: return Theme.sky
        }
    }
}

/// A titled block: a status pill beside the title, the start and end dates, then one sentence.
/// Used inside a `Card` for Probation and for CCP.
struct PeriodStatusBlock: View {
    let title: String
    let pill: String
    let tone: ProbationTone
    let start: String?
    let end: String?
    let detail: String
    /// Accessibility id prefix: `<id>.status`, `<id>.detail`.
    let id: String

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(title).font(.headline).foregroundStyle(Theme.ink)
                Spacer(minLength: 8)
                StatusPill(status: pill, label: pill, tint: tone.color)
                    .accessibilityIdentifier("\(id).status")
            }
            .padding(.bottom, 4)
            row("Start", Fmt.day(start))
            row("End", Fmt.day(end))
            if !detail.isEmpty {
                Text(detail)
                    .font(.footnote).foregroundStyle(Theme.mist)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 10)
                    .accessibilityIdentifier("\(id).detail")
            }
        }
    }

    private func row(_ label: String, _ value: String) -> some View {
        VStack(spacing: 0) {
            HStack {
                Text(label).font(.subheadline).foregroundStyle(Theme.ink.opacity(0.7))
                Spacer()
                Text(value).font(.subheadline.weight(.medium)).monospacedDigit().foregroundStyle(Theme.ink)
            }
            .padding(.vertical, 11)
            .accessibilityElement(children: .combine)
            Rectangle().fill(Theme.ink.opacity(0.08)).frame(height: 1)
        }
    }
}

extension PeriodStatusBlock {
    init(probation p: Probation, id: String) {
        self.init(title: "Probation", pill: p.pillText, tone: p.tone, start: p.start, end: p.end,
                  detail: p.detail, id: id)
    }

    init(ccp c: Ccp, id: String) {
        self.init(title: "Career Conversion Programme", pill: c.pillText, tone: c.tone, start: c.start,
                  end: c.end, detail: c.detail, id: id)
    }
}

/// A small capsule tag on a Team row ("On probation", "Probation ended", "CCP"), in the style of
/// the row's employment pill.
struct EmployeeTagView: View {
    let tag: EmployeeTag

    var body: some View {
        Text(tag.text)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 7).padding(.vertical, 2)
            .background(tag.tone == .neutral ? Theme.chipFill.opacity(0.55) : tag.tone.color.opacity(0.14))
            .foregroundStyle(tag.tone == .neutral ? Theme.chipInk : tag.tone.color)
            .clipShape(Capsule())
            .lineLimit(1)
            .fixedSize()
    }
}

/// Team → person: "Probation and CCP". Starts from what the Team list sent and refreshes from
/// `GET /api/employees/{id}/probation`. An admin (role ADMIN) can pass or fail a probation that is
/// open (`canDecide`) and tick CCP; each call's response replaces the card's content. Drawn only for
/// staff with probation or anyone on CCP: nothing for interns, the directors, or an older server.
struct ProbationCcpCard: View {
    let employeeId: String
    let name: String
    let viewerIsAdmin: Bool
    @State private var record: ProbationRecord?
    @State private var busy = false
    @State private var error: String?
    @State private var askingFail = false

    init(employee: Employee, viewerIsAdmin: Bool) {
        employeeId = employee.id
        name = employee.name
        self.viewerIsAdmin = viewerIsAdmin
        let known = employee.probation != nil || employee.ccp != nil
        _record = State(initialValue: known ? ProbationRecord(employeeId: employee.id, name: employee.name,
                                                              probation: employee.probation, ccp: employee.ccp) : nil)
    }

    var body: some View {
        Group {
            if let record, record.showsCard {
                Card {
                    VStack(alignment: .leading, spacing: 14) {
                        Label("Probation and CCP", systemImage: "person.badge.clock")
                            .font(.headline).foregroundStyle(Theme.ink)
                        if let error {
                            StatusBanner(kind: .error, text: error)
                                .accessibilityIdentifier("records.probation.error")
                        }
                        if let p = record.probation, p.applies { probationBlock(p, record) }
                        ccpBlock(record.ccp ?? Ccp())
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("records.probation")
            }
        }
        .task { await load() }
    }

    @ViewBuilder
    private func probationBlock(_ p: Probation, _ record: ProbationRecord) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if p.showsSection {
                PeriodStatusBlock(probation: p, id: "records.probation")
                if let by = p.decidedBy, !by.isEmpty {
                    Text("Decided by \(by)\(p.decidedAt.map { " on \(Fmt.date($0))" } ?? "")")
                        .font(.caption).foregroundStyle(Theme.mist)
                }
            } else {
                HStack {
                    Text("Probation").font(.headline).foregroundStyle(Theme.ink)
                    Spacer()
                    StatusPill(status: p.pillText, label: p.pillText, tint: p.tone.color)
                        .accessibilityIdentifier("records.probation.status")
                }
                if !p.detail.isEmpty { Text(p.detail).font(.footnote).foregroundStyle(Theme.mist) }
            }
            if record.showsDecision(viewerIsAdmin: viewerIsAdmin) {
                HStack(spacing: 12) {
                    Button { askingFail = true } label: {
                        Label("Fail probation", systemImage: "xmark.circle.fill").fontWeight(.semibold)
                            .lineLimit(1).minimumScaleFactor(0.8)
                            .frame(maxWidth: .infinity).frame(height: 48)
                    }
                    .buttonStyle(.bordered).tint(Theme.danger)
                    .accessibilityIdentifier("records.probation.fail")
                    .alert("Fail probation?", isPresented: $askingFail) {
                        Button("Fail probation", role: .destructive) { Task { await decide(pass: false) } }
                        Button("Cancel", role: .cancel) {}
                    } message: {
                        Text("This terminates \(name)'s account. They can no longer sign in.")
                    }
                    Button { Task { await decide(pass: true) } } label: {
                        Label("Pass probation", systemImage: "checkmark.circle.fill").fontWeight(.semibold)
                            .lineLimit(1).minimumScaleFactor(0.8)
                            .frame(maxWidth: .infinity).frame(height: 48)
                    }
                    .buttonStyle(.borderedProminent).tint(Theme.success)
                    .accessibilityIdentifier("records.probation.pass")
                }
                .disabled(busy)
            }
        }
    }

    @ViewBuilder
    private func ccpBlock(_ c: Ccp) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if viewerIsAdmin {
                Toggle(isOn: Binding(get: { c.ccp }, set: { on in Task { await setCcp(on) } })) {
                    Text("On the Career Conversion Programme (CCP)")
                        .font(.subheadline.weight(.medium)).foregroundStyle(Theme.ink)
                }
                .tint(Theme.premier)
                .disabled(busy)
                .frame(minHeight: 44)
                .accessibilityIdentifier("records.ccp.toggle")
            }
            if c.ccp { PeriodStatusBlock(ccp: c, id: "records.ccp") }
        }
    }

    private func load() async {
        guard let fresh = try? await HRMSAPI.shared.probationRecord(employeeId: employeeId) else { return }
        // A server that has the route but sent neither object adds nothing to the Team list's copy.
        if fresh.probation != nil || fresh.ccp != nil { record = fresh }
    }

    private func decide(pass: Bool) async {
        await run { try await HRMSAPI.shared.decideProbation(employeeId: employeeId, pass: pass) }
    }

    private func setCcp(_ on: Bool) async {
        await run { try await HRMSAPI.shared.setCcp(employeeId: employeeId, on: on) }
    }

    /// One write at a time; the response replaces the card, a refusal shows the server's message.
    private func run(_ call: () async throws -> ProbationRecord) async {
        guard !busy else { return }
        busy = true; error = nil
        do {
            let fresh = try await call()
            if fresh.probation != nil || fresh.ccp != nil { record = fresh } else { await load() }
        } catch let e {
            error = (e as? LocalizedError)?.errorDescription ?? (e as NSError).localizedDescription
        }
        busy = false
    }
}
