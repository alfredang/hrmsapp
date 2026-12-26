import SwiftUI

/// Admin: every active staff member's and intern's leave and MC for a month —
/// approved vs pending days per type, intern time-off hours, and year balances.
/// Same data the HRMS sends to the AI agent (`/api/mobile/leave-summary`).
struct LeaveSummaryView: View {
    @State private var month = AttendanceMonth.current()
    @State private var state: LoadState<LeaveSummary> = .idle
    @State private var interns = false
    /// People (per-person totals) or Requests (every request as a one-line row).
    @State private var showRequests = PreviewData.flag("requests")
    @State private var typeFilter = "ALL"
    @State private var openRequest: LeaveRow?

    var body: some View {
        GradientScreen {
            AsyncContent(state: $state, load: load) { data in
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text("Leave & MC").font(.headline).foregroundStyle(Theme.ink.opacity(0.9))
                            Spacer()
                            MonthSwitcher(month: $month)
                        }
                        totals(data)
                        Picker("Group", selection: $interns) {
                            Text("Staff (\(data.totals.headcount.staff))").tag(false)
                            Text("Interns (\(data.totals.headcount.interns))").tag(true)
                        }
                        .pickerStyle(.segmented)
                        let rows = data.employees.filter { $0.isIntern == interns }
                        HStack {
                            Picker("View", selection: $showRequests) {
                                Text("People").tag(false)
                                Text("Requests").tag(true)
                            }
                            .pickerStyle(.segmented)
                            .frame(maxWidth: 220)
                            Spacer()
                            if showRequests { typeMenu(data) }
                        }
                        if showRequests {
                            let reqs = requestRows(rows)
                            if reqs.isEmpty {
                                EmptyHint(icon: "calendar.badge.checkmark",
                                          text: "No \(typeFilter == "ALL" ? "" : typeFilter + " ")requests in \(AttendanceMonth.label(month)).")
                            } else {
                                LeaveRequestTable(rows: reqs, showApplied: false) { openRequest = $0 }
                                Text("Tap a request for the details.").font(.caption).foregroundStyle(Theme.mist)
                            }
                        } else {
                            if rows.isEmpty {
                                EmptyHint(icon: "person.crop.circle.badge.questionmark",
                                          text: "No \(interns ? "interns" : "staff") for \(AttendanceMonth.label(month)).")
                            }
                            ForEach(rows) { e in
                                NavigationLink {
                                    LeaveSummaryDetailView(employee: e, month: month)
                                } label: { row(e) }
                            }
                        }
                    }
                    .padding(20)
                    .readableColumn()
                }
                .refreshable { await load() }
            }
        }
        .brandBar()
        .onChange(of: month) { _ in Task { await load() } }
        .sheet(item: $openRequest) { r in
            RecordSheet(title: r.name, status: r.status, fields: r.fields)
        }
    }

    /// Leave-type filter for the Requests view (codes present this month).
    private func typeMenu(_ data: LeaveSummary) -> some View {
        Menu {
            Picker("Type", selection: $typeFilter) {
                Text("All types").tag("ALL")
                ForEach(data.totals.byLeaveType) { t in Text(t.name).tag(t.code) }
            }
        } label: {
            Label(typeFilter == "ALL" ? "All types" : (data.totals.byLeaveType.first { $0.code == typeFilter }?.name ?? typeFilter), systemImage: "line.3.horizontal.decrease.circle")
                .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.sky)
        }
    }

    /// Every request of the group this month, newest first, as one-line rows.
    private func requestRows(_ people: [LeaveSummaryEmployee]) -> [LeaveRow] {
        people.flatMap { e in
            e.requests
                .filter { typeFilter == "ALL" || $0.leaveType == typeFilter }
                .map { r in
                    LeaveRow(id: "\(e.employeeId)|\(r.id)", name: e.name, status: r.status, type: r.leaveTypeName,
                             start: r.startDate, end: r.endDate, days: r.daysInMonth,
                             extra: [RecordField(label: "Employee ID", value: e.employeeId)]
                                + (r.daysInMonth != r.totalDays ? [RecordField(label: "Whole request", value: Fmt.days(r.totalDays))] : [])
                                + (r.hasDocument ? [RecordField(label: "Certificate", value: "Attached")] : []))
                }
        }
        .sorted { ($0.start ?? "") > ($1.start ?? "") }
    }

    /// The four month tiles. Labels say what is counted and for which month (Alfred, 22 Nov 2026:
    /// "AL days" alone was not understood). Days are approved days in the month; pending is separate.
    private func totals(_ data: LeaveSummary) -> some View {
        let al = data.totals.byLeaveType.first { $0.code == "AL" }
        let pending = data.totals.byLeaveType.reduce(0) { $0 + $1.pendingDays }
        let mon = AttendanceMonth.shortName(month)
        let onMc = data.totals.mc.employeesOnMc
        return VStack(spacing: 12) {
            HStack(spacing: 12) {
                StatTile(value: "\(data.totals.headcount.total)", label: "Staff and interns",
                         icon: "person.2.fill", tint: Theme.sky)
                StatTile(value: Self.num(data.totals.mc.approvedDays),
                         label: "MC days taken in \(mon) · \(onMc) \(onMc == 1 ? "person" : "people")",
                         icon: "cross.case.fill", tint: .pink)
            }
            HStack(spacing: 12) {
                StatTile(value: Self.num(al?.approvedDays ?? 0), label: "Annual leave days taken in \(mon)",
                         icon: "sun.max.fill", tint: .orange)
                StatTile(value: Self.num(pending), label: "Leave days waiting for approval",
                         icon: "hourglass", tint: Theme.gold600)
            }
        }
        .accessibilityIdentifier("leaveSummary.tiles")
    }

    private func row(_ e: LeaveSummaryEmployee) -> some View {
        Card {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(e.name).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink)
                    Text([e.employeeId, e.position].compactMap { $0 }.joined(separator: " · "))
                        .font(.caption).foregroundStyle(Theme.ink.opacity(0.7))
                    HStack(spacing: 10) {
                        metric("MC", e.approved("MC"), .pink)
                        metric("Annual leave", e.approved("AL"), .orange)
                        if e.otherApproved > 0 { metric("Other", e.otherApproved, Theme.sky) }
                        if e.isIntern, let t = e.timeOff, t.approvedHours + t.pendingHours > 0 {
                            Text("\(Self.num(t.approvedHours)) h off")
                                .font(.caption2.weight(.semibold)).foregroundStyle(Theme.mist)
                        }
                    }
                }
                Spacer()
                if e.pendingDays > 0 { StatusPill(status: "PENDING") }
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(Theme.ink.opacity(0.4))
            }
        }
    }

    private func metric(_ label: String, _ v: Double, _ tint: Color) -> some View {
        Text("\(label) \(v == 0 ? "–" : Self.num(v))")
            .font(.caption2.weight(.semibold)).monospacedDigit()
            .foregroundStyle(v == 0 ? Theme.ink.opacity(0.45) : tint)
    }

    /// "2" / "1.5"
    static func num(_ v: Double) -> String {
        v.truncatingRemainder(dividingBy: 1) == 0 ? String(format: "%.0f", v) : String(format: "%.1f", v)
    }

    private func load() async {
        if case .loaded = state {} else { state = .loading }
        do { state = .loaded(try await HRMSAPI.shared.leaveSummary(month: month)) }
        catch { state = .failed((error as? LocalizedError)?.errorDescription ?? "Could not load.") }
    }
}

/// One person's leave requests in the month plus their year balances.
struct LeaveSummaryDetailView: View {
    let employee: LeaveSummaryEmployee
    let month: String

    var body: some View {
        GradientScreen {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text([employee.name, employee.employeeId, employee.department].compactMap { $0 }.joined(separator: " · "))
                        .font(.subheadline).foregroundStyle(Theme.ink.opacity(0.7))

                    HStack(spacing: 12) {
                        StatTile(value: balance("AL"), label: "Annual leave available", icon: "sun.max.fill", tint: .orange)
                        StatTile(value: balance("MC"), label: "MC available", icon: "cross.case.fill", tint: .pink)
                    }

                    Text(AttendanceMonth.label(month)).font(.headline).foregroundStyle(Theme.ink.opacity(0.9))
                        .padding(.top, 4)
                    if employee.requests.isEmpty {
                        EmptyHint(icon: "calendar.badge.checkmark", text: "No leave in \(AttendanceMonth.label(month)).")
                    }
                    ForEach(employee.requests) { r in
                        Card {
                            HStack(alignment: .top, spacing: 12) {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(r.leaveTypeName).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink)
                                    Text(dates(r)).font(.caption).foregroundStyle(Theme.ink.opacity(0.7))
                                    if r.daysInMonth != r.totalDays {
                                        Text("\(Fmt.days(r.daysInMonth)) this month of \(Fmt.days(r.totalDays))")
                                            .font(.caption2).foregroundStyle(Theme.ink.opacity(0.55))
                                    }
                                    if r.hasDocument {
                                        Label("Certificate attached", systemImage: "paperclip")
                                            .font(.caption2).foregroundStyle(Theme.sky)
                                    }
                                }
                                Spacer()
                                VStack(alignment: .trailing, spacing: 6) {
                                    Text(Fmt.days(r.daysInMonth)).font(.subheadline.weight(.bold))
                                        .monospacedDigit().foregroundStyle(Theme.ink)
                                    StatusPill(status: r.status)
                                }
                            }
                        }
                    }

                    if let t = employee.timeOff, !t.requests.isEmpty {
                        Text("Time off (hourly)").font(.headline).foregroundStyle(Theme.ink.opacity(0.9))
                            .padding(.top, 4)
                        ForEach(t.requests) { x in
                            Card {
                                HStack {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(AttendanceMonth.dayLabel(x.date)).font(.subheadline.weight(.semibold))
                                            .foregroundStyle(Theme.ink)
                                        Text(x.isOffDay ? "Full day · Off Day" : "\(x.startTime)–\(x.endTime) · \(x.reason)")
                                            .font(.caption).foregroundStyle(Theme.ink.opacity(0.7))
                                    }
                                    Spacer()
                                    VStack(alignment: .trailing, spacing: 6) {
                                        Text(x.isOffDay ? "Day" : "\(LeaveSummaryView.num(x.hours)) h").font(.subheadline.weight(.bold))
                                            .monospacedDigit().foregroundStyle(Theme.ink)
                                        StatusPill(status: x.status)
                                    }
                                }
                            }
                        }
                    }

                    if !employee.balances.isEmpty {
                        Text("Year balances").font(.headline).foregroundStyle(Theme.ink.opacity(0.9))
                            .padding(.top, 4)
                        Card {
                            VStack(spacing: 10) {
                                ForEach(employee.balances) { b in
                                    HStack {
                                        Text(b.name).font(.subheadline).foregroundStyle(Theme.ink)
                                        Spacer()
                                        Text("\(LeaveSummaryView.num(b.usedYtd)) used · \(LeaveSummaryView.num(b.available)) left")
                                            .font(.caption).monospacedDigit().foregroundStyle(Theme.ink.opacity(0.75))
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(20)
                .readableColumn()
            }
        }
        .brandBar()
    }

    private func balance(_ code: String) -> String {
        employee.available(code).map(LeaveSummaryView.num) ?? "—"
    }

    private func dates(_ r: LeaveSummaryRequest) -> String {
        r.startDate == r.endDate
            ? AttendanceMonth.dayLabel(r.startDate)
            : "\(AttendanceMonth.dayLabel(r.startDate)) – \(AttendanceMonth.dayLabel(r.endDate))"
    }
}
