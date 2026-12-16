import Foundation

/// Read (and a few write) calls against the HRMS backend's mobile JSON API
/// (`/api/mobile/*`) plus a couple of existing endpoints. Uses the shared cookie
/// store, so it rides the same authenticated session established at login.
actor HRMSAPI {
    static let shared = HRMSAPI()

    private let base = AuthService.baseURL
    private let session: URLSession
    private let decoder = JSONDecoder()

    private init() {
        let config = URLSessionConfiguration.default
        config.httpCookieStorage = .shared
        config.httpCookieAcceptPolicy = .always
        config.httpShouldSetCookies = true
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.timeoutIntervalForRequest = 30
        session = URLSession(configuration: config)
    }

    enum APIError: LocalizedError {
        case unauthorized
        case http(Int)
        case network
        case decoding
        case forbidden(String)
        case notFound

        var errorDescription: String? {
            switch self {
            case .unauthorized: return "Your session expired. Please sign in again."
            case .forbidden(let m): return m
            case .notFound: return "Not found. It may have been removed."
            case .http(let c): return "Request failed (\(c))."
            case .network: return "Network error. Check your connection."
            case .decoding: return "Unexpected response from the server."
            }
        }
    }

    // Screenshot/demo seed: when launched with `-uiPreview`, every read returns realistic
    // sample data instead of hitting the backend (no fake data ships to real installs).
    private let isPreview = ProcessInfo.processInfo.arguments.contains("-uiPreview")

    // MARK: - Typed reads

    func summary()  async throws -> DashboardSummary { isPreview ? PreviewData.summary   : try await get("api/mobile/summary") }
    /// `view` ("staff" | "intern" | "accountant"): an approver previewing that role's Home. The server
    /// then adds the leave tiles (staff, intern) or the finance tiles (accountant), which it leaves
    /// out of an admin's own summary.
    func summary(view: String?) async throws -> DashboardSummary {
        guard let view else { return try await summary() }
        if isPreview { return PreviewData.summary(view: view) }
        var comps = URLComponents(url: base.appendingPathComponent("api/mobile/summary"), resolvingAgainstBaseURL: false)!
        comps.queryItems = [URLQueryItem(name: "view", value: view)]
        return try await get(url: comps.url!)
    }
    func leave()    async throws -> LeaveResponse     { isPreview ? PreviewData.leave     : try await get("api/mobile/leave") }
    func employees()async throws -> EmployeesResponse { isPreview ? PreviewData.employees : try await get("api/mobile/employees") }
    func expenses() async throws -> ExpensesResponse  { isPreview ? PreviewData.expenses  : try await get("api/mobile/expenses") }
    func payslips() async throws -> PayslipsResponse  { isPreview ? PreviewData.payslips  : try await get("api/mobile/payslips") }
    func calendar() async throws -> CalendarResponse  { isPreview ? PreviewData.calendar  : try await get("api/mobile/calendar") }
    func profile()  async throws -> ProfileResponse   { isPreview ? PreviewData.profile   : try await get("api/mobile/profile") }

    /// Company-wide approved leave for the team calendar.
    func teamCalendar(year: Int) async throws -> TeamCalendarResponse {
        if isPreview { return PreviewData.teamCalendar }
        // A query string passed to appendingPathComponent is treated as part of
        // the path and turns `?` into `%3F`, which makes this endpoint 404.
        // Build the query separately so the server receives the intended route.
        var comps = URLComponents(url: base.appendingPathComponent("api/mobile/team-calendar"),
                                  resolvingAgainstBaseURL: false)!
        comps.queryItems = [URLQueryItem(name: "year", value: String(year))]
        return try await get(url: comps.url!)
    }
    func attendance() async throws -> AttendanceResponse { isPreview ? PreviewData.attendance : try await get("api/mobile/attendance") }

    /// One person's full clock-in/out, MC and leave history (approvers, or self).
    func employeeRecords(id: String) async throws -> EmployeeRecords {
        if isPreview { return PreviewData.employeeRecords(id: id) }
        return try await get("api/mobile/employees/\(id)/records")
    }
    /// One person's month for working out their pay (approvers, or self): Annual Leave, No Pay Leave,
    /// MC (No Pay MC for interns, Paid MC for staff) and Payback. `month` is "YYYY-MM".
    func payMonth(employeeId: String, month: String) async throws -> PayMonthSummary {
        if isPreview { return PreviewData.payMonth(month: month) }
        var comps = URLComponents(url: base.appendingPathComponent("api/mobile/employees/\(employeeId)/pay-month"),
                                  resolvingAgainstBaseURL: false)!
        comps.queryItems = [URLQueryItem(name: "month", value: month)]
        return try await get(url: comps.url!)
    }
    /// One month of daily check-in/out history. Without `employeeId` the
    /// server returns the signed-in user's own; admins may pass anyone's.
    func attendanceHistory(month: String, employeeId: String? = nil) async throws -> AttendanceHistory {
        if isPreview { return PreviewData.attendanceHistory(month: month) }
        var comps = URLComponents(url: base.appendingPathComponent("api/mobile/attendance/history"),
                                  resolvingAgainstBaseURL: false)!
        comps.queryItems = [URLQueryItem(name: "month", value: month)]
        if let employeeId { comps.queryItems?.append(URLQueryItem(name: "employeeId", value: employeeId)) }
        return try await get(url: comps.url!)
    }

    /// Admin roll-up: each intern's days worked + total hours for the month.
    func attendanceSummary(month: String) async throws -> AttendanceSummary {
        if isPreview { return PreviewData.attendanceSummary(month: month) }
        var comps = URLComponents(url: base.appendingPathComponent("api/mobile/attendance/summary"),
                                  resolvingAgainstBaseURL: false)!
        comps.queryItems = [URLQueryItem(name: "month", value: month)]
        return try await get(url: comps.url!)
    }

    /// Admin roll-up: every active staff member's and intern's leave and MC for the month.
    func leaveSummary(month: String) async throws -> LeaveSummary {
        if isPreview { return PreviewData.leaveSummary(month: month) }
        var comps = URLComponents(url: base.appendingPathComponent("api/mobile/leave-summary"),
                                  resolvingAgainstBaseURL: false)!
        comps.queryItems = [URLQueryItem(name: "month", value: month)]
        return try await get(url: comps.url!)
    }

    /// The Standard Operating Procedures (every signed-in employee).
    func sops() async throws -> [Sop] {
        if isPreview { return PreviewData.sops }
        let r: SopsResponse = try await get("api/mobile/sops")
        return r.sops
    }

    // MARK: Finance details (admin / accountant; the accountant Home's Finance card)

    /// One month of bank credits (income) or debits (expenses), newest first.
    func bankTransactions(_ direction: BankDirection, month: String) async throws -> BankTransactionsMonth {
        if isPreview { return PreviewData.bankTransactions(direction, month: month) }
        var comps = URLComponents(url: base.appendingPathComponent("api/mobile/finance/transactions"),
                                  resolvingAgainstBaseURL: false)!
        comps.queryItems = [URLQueryItem(name: "direction", value: direction.rawValue),
                            URLQueryItem(name: "month", value: month)]
        return try await get(url: comps.url!)
    }

    /// Past CPF EZPay submission statements, latest first (server order). Admins and accountants
    /// only: a 403 is `APIError.forbidden`, not an expired session. Download each with
    /// `downloadPDF(path: $0.downloadPath)`.
    func cpfSubmissions() async throws -> [CpfSubmission] {
        if isPreview { return PreviewData.cpfSubmissions }
        let r: CpfSubmissionsResponse = try await get(
            url: base.appendingPathComponent("api/mobile/cpf-submissions"),
            forbidden: .forbidden("CPF submissions are for admins and accountants only."))
        return r.cpfSubmissions
    }

    /// Every bank statement import, newest first.
    func statementImports() async throws -> [StatementImport] {
        if isPreview { return PreviewData.statementImports }
        let r: StatementImportsResponse = try await get("api/mobile/finance/statements")
        return r.imports
    }

    /// Bank reconciliation runs (the web's Accounting → Reconciliation), newest first.
    func reconciliationRuns() async throws -> [ReconciliationRun] {
        if isPreview { return PreviewData.reconciliationRuns }
        let r: ReconciliationRunsResponse = try await get("api/accounting/reconciliation")
        return r.runs
    }

    /// One reconciliation run with every line.
    func reconciliation(id: String) async throws -> ReconciliationDetail {
        if isPreview { return PreviewData.reconciliationDetail(id: id) }
        return try await get("api/accounting/reconciliation/\(id)")
    }

    /// Weekly timesheet (existing /api/timesheet). `weekStart` is a Monday
    /// `yyyy-MM-dd`; nil returns the server's current week.
    func timesheet(weekStart: String? = nil) async throws -> TimesheetResponse {
        if isPreview { return PreviewData.timesheet }
        guard let weekStart else { return try await get("api/timesheet") }
        // Note: appendingPathComponent percent-encodes "?", so build the query URL properly.
        var comps = URLComponents(url: base.appendingPathComponent("api/timesheet"),
                                  resolvingAgainstBaseURL: false)!
        comps.queryItems = [URLQueryItem(name: "weekStart", value: weekStart)]
        return try await get(url: comps.url!)
    }

    /// The signed-in employee's OWN hourly time-off requests, newest first.
    /// (`/api/time-off` returns everyone's for approvers, so "mine" uses the mobile route.)
    func timeOff() async throws -> [TimeOffRequest] {
        if isPreview { return PreviewData.timeOff }
        let env: TimeOffEnvelope = try await get("api/mobile/time-off")
        return env.requests
    }

    /// Approvers: everyone's time-off requests with the requester's name (raw `/api/time-off`).
    func allTimeOff() async throws -> [TimeOffRequest] {
        isPreview ? PreviewData.teamTimeOff : try await get("api/time-off")
    }

    // MARK: - Timesheet admin (approvers): missing punches + Off In Lieu

    /// Pending missing-punch corrections across the company.
    func pendingCorrections() async throws -> [AttendanceCorrection] {
        if isPreview { return PreviewData.corrections }
        var comps = URLComponents(url: base.appendingPathComponent("api/attendance/corrections"),
                                  resolvingAgainstBaseURL: false)!
        comps.queryItems = [URLQueryItem(name: "scope", value: "all"), URLQueryItem(name: "status", value: "PENDING")]
        return try await get(url: comps.url!)
    }

    /// POST /api/attendance/corrections/{id} {action: approve|reject, comment?}.
    func decideCorrection(id: String, approve: Bool, comment: String?) async throws {
        var body: [String: Any] = ["action": approve ? "approve" : "reject"]
        if let comment, !comment.isEmpty { body["comment"] = comment }
        try await post("api/attendance/corrections/\(id)", body: body,
                       failure: "Could not \(approve ? "approve" : "reject") the missing punch.")
    }

    /// Weekend / public-holiday hours logged in the last 30 days (all statuses).
    func offInLieuEntries() async throws -> [OffInLieuEntry] {
        isPreview ? PreviewData.offInLieu : try await get("api/timesheet/admin")
    }

    /// POST /api/timesheet/admin {entryId, action: APPROVE|REJECT, comment?}.
    func decideOffInLieu(entryId: String, approve: Bool, comment: String?) async throws {
        var body: [String: Any] = ["entryId": entryId, "action": approve ? "APPROVE" : "REJECT"]
        if let comment, !comment.isEmpty { body["comment"] = comment }
        try await post("api/timesheet/admin", body: body,
                       failure: "Could not \(approve ? "approve" : "reject") the Off In Lieu entry.")
    }

    private func post(_ path: String, body: [String: Any], failure: String) async throws {
        if isPreview { return }
        var req = URLRequest(url: base.appendingPathComponent(path))
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, resp) = try await safe(req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        if code == 401 { throw APIError.unauthorized }
        guard (200..<300).contains(code) else {
            let msg = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["error"] as? String
            throw NSError(domain: "HRMS", code: code, userInfo: [NSLocalizedDescriptionKey: msg ?? failure])
        }
    }

    func approvals() async throws -> ApprovalsResponse { isPreview ? PreviewData.approvals : try await get("api/mobile/approvals") }

    /// Curated SG public holidays (public endpoint). `date` is plain `yyyy-MM-dd`.
    func publicHolidays(year: Int) async throws -> [PublicHoliday] {
        if isPreview { return PreviewData.holidays(year) }
        // A query string passed to appendingPathComponent gets its "?" percent-encoded,
        // which turns this into a 404, so build the query URL properly.
        var comps = URLComponents(url: base.appendingPathComponent("api/public-holidays"),
                                  resolvingAgainstBaseURL: false)!
        comps.queryItems = [URLQueryItem(name: "year", value: String(year))]
        let resp: PublicHolidaysResponse = try await get(url: comps.url!)
        return resp.holidays
    }

    /// Staff-relevant notifications (raw array). Newest first.
    func notifications() async throws -> [AppNotification] {
        if isPreview { return PreviewData.notifications }
        let all: [AppNotification] = try await get("api/notifications")
        return all.filter(\.isShownInApp)
    }

    /// Mark a single notification read (owner only). POST /api/notifications/{id}/read.
    func markNotificationRead(id: String) async throws {
        if isPreview { return }
        var req = URLRequest(url: base.appendingPathComponent("api/notifications/\(id)/read"))
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        let (_, resp) = try await safe(req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        if code == 401 || code == 403 { throw APIError.unauthorized }
        guard (200..<300).contains(code) else { throw APIError.http(code) }
    }

    // MARK: - Approve / reject pending requests (existing web routes)

    enum ApprovalKind: String {
        case leave = "api/leave"
        case claim = "api/expenses"
        case timeOff = "api/time-off"
        case payback = "api/leave/payback"
    }

    /// Approve / reject the request a notice is about (Notifications, 23 Nov 2026).
    func decide(_ action: NoticeAction, approve: Bool, reason: String? = nil) async throws {
        switch action.decision {
        case .request(let kind): try await decide(kind, id: action.requestId, approve: approve, reason: reason)
        case .correction: try await decideCorrection(id: action.requestId, approve: approve, comment: reason)
        case nil: throw NSError(domain: "HRMS", code: 0, userInfo: [NSLocalizedDescriptionKey: "Open the request to decide it."])
        }
    }

    /// POST /api/{leave|expenses}/{id}/{approve|reject} — MANAGER/HR/ADMIN only.
    func decide(_ kind: ApprovalKind, id: String, approve: Bool, reason: String? = nil) async throws {
        if isPreview { return }
        let action = approve ? "approve" : "reject"
        var req = URLRequest(url: base.appendingPathComponent("\(kind.rawValue)/\(id)/\(action)"))
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        var body: [String: Any] = [:]
        if !approve, let reason, !reason.isEmpty { body["reason"] = reason }
        if approve, kind == .timeOff, let reason, !reason.isEmpty { body["approvalComment"] = reason }
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, resp) = try await safe(req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        if code == 401 { throw APIError.unauthorized }
        guard (200..<300).contains(code) else {
            let msg = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["error"] as? String
            throw NSError(domain: "HRMS", code: code,
                          userInfo: [NSLocalizedDescriptionKey: msg ?? "Could not \(action) the request."])
        }
    }

    // MARK: - Apply for leave (POST /api/leave)

    /// Throws `LeaveSubmitError` on a rejected request — the server's leave-rule codes
    /// (`AL_EXCEEDS_BALANCE`, `INTERN_MC_NOT_PAID`, `NPL_CAP_EXCEEDED`) arrive typed.
    /// A 201 may say the request was filed as No Pay Leave (`convertedToNpl`: an intern's MC, or any
    /// leave while on probation, then with `onProbation` and a `notice`): see `LeaveSubmitResult`.
    @discardableResult
    func applyLeave(leaveTypeId: String, startDate: String, endDate: String,
                    dayType: String, reason: String,
                    documentUrl: String? = nil, documentFileName: String? = nil) async throws -> LeaveSubmitResult {
        if isPreview {
            if let err = PreviewData.applyLeaveError(leaveTypeId: leaveTypeId) { throw err }
            return PreviewData.applyLeaveResult(leaveTypeId: leaveTypeId)
        }
        var req = URLRequest(url: base.appendingPathComponent("api/leave"))
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        var body: [String: Any] = [
            "leaveTypeId": leaveTypeId, "startDate": startDate, "endDate": endDate,
            "dayType": dayType, "reason": reason,
        ]
        if let documentUrl { body["documentUrl"] = documentUrl }
        if let documentFileName { body["documentFileName"] = documentFileName }
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, resp) = try await safe(req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else {
            throw LeaveSubmitError.parse(status: code, data: data)
        }
        return LeaveSubmitResult.parse(data)
    }

    // MARK: - Probation and CCP (web 16 Dec 2026: /api/employees/{id}/probation)

    /// One person's probation and CCP (the person themselves or an admin). `employeeId` is the
    /// database id the Team list uses. An older server has no such route (`APIError.notFound`).
    func probationRecord(employeeId: String) async throws -> ProbationRecord {
        if isPreview { return PreviewData.probationRecord(id: employeeId) }
        return try await get(url: base.appendingPathComponent("api/employees/\(employeeId)/probation"),
                             forbidden: .forbidden("Only an admin can see another person's probation."))
    }

    /// POST {action: "pass" | "fail"}: admins (role ADMIN) only. Fail terminates the account.
    /// A refusal (403, or 400 when there is nothing to decide) throws the server's `error` text.
    func decideProbation(employeeId: String, pass: Bool) async throws -> ProbationRecord {
        if isPreview { return PreviewData.probationRecord(id: employeeId, decided: pass) }
        return try await writeProbation(employeeId: employeeId, method: "POST",
                                        body: ["action": pass ? "pass" : "fail"],
                                        failure: "Could not \(pass ? "pass" : "fail") the probation.")
    }

    /// PATCH {ccp}: tick or untick the Career Conversion Programme. Admins only.
    func setCcp(employeeId: String, on: Bool) async throws -> ProbationRecord {
        if isPreview { return PreviewData.probationRecord(id: employeeId, ccp: on) }
        return try await writeProbation(employeeId: employeeId, method: "PATCH", body: ["ccp": on],
                                        failure: "Could not update CCP.")
    }

    private func writeProbation(employeeId: String, method: String, body: [String: Any],
                                failure: String) async throws -> ProbationRecord {
        var req = URLRequest(url: base.appendingPathComponent("api/employees/\(employeeId)/probation"))
        req.httpMethod = method
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, resp) = try await safe(req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        if code == 401 { throw APIError.unauthorized }
        guard (200..<300).contains(code) else {
            let msg = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["error"] as? String
            throw NSError(domain: "HRMS", code: code, userInfo: [NSLocalizedDescriptionKey: msg ?? failure])
        }
        do { return try decoder.decode(ProbationRecord.self, from: data) }
        catch { throw APIError.decoding }
    }

    // MARK: - Trainer contacts (every signed-in user)

    /// GET /api/mobile/trainers/contacts?q= — read-only contact list (name, email, phone,
    /// courses, skills). Demo / App Review accounts get an empty list.
    func trainerContacts(query: String = "") async throws -> TrainerContactsResponse {
        if isPreview { return PreviewData.trainerContacts }
        var comps = URLComponents(url: base.appendingPathComponent("api/mobile/trainers/contacts"),
                                  resolvingAgainstBaseURL: false)!
        let q = query.trimmingCharacters(in: .whitespaces)
        comps.queryItems = q.isEmpty ? nil : [URLQueryItem(name: "q", value: q)]
        return try await get(url: comps.url!)
    }

    // MARK: - Trainer directory (Trainer Admins; 403 for everyone else)

    func trainers(_ filter: TrainerFilter) async throws -> TrainersResponse {
        if isPreview { return PreviewData.trainers(filter) }
        var comps = URLComponents(url: base.appendingPathComponent("api/mobile/trainers"),
                                  resolvingAgainstBaseURL: false)!
        let items = filter.queryItems
        comps.queryItems = items.isEmpty ? nil : items
        return try await get(url: comps.url!, forbidden: .forbidden("Only Trainer Admins can open the Trainer directory."))
    }

    func trainer(id: String) async throws -> TrainerDetail {
        if isPreview { return PreviewData.trainerDetail(id: id) }
        let resp: TrainerDetailResponse = try await get(
            url: base.appendingPathComponent("api/mobile/trainers/\(id)"),
            forbidden: .forbidden("Only Trainer Admins can view trainer profiles."))
        return resp.trainer
    }

    // MARK: - Time off (hourly): request + cancel (existing /api/time-off routes)

    /// POST /api/time-off. Times are "HH:mm" 24-hour; `reasonDetail` is
    /// required by the server when reason == OTHERS.
    func submitTimeOff(date: String, startTime: String, endTime: String,
                       reason: String, reasonDetail: String? = nil) async throws {
        if isPreview { return }
        var req = URLRequest(url: base.appendingPathComponent("api/time-off"))
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        var body: [String: Any] = [
            "date": date, "startTime": startTime, "endTime": endTime, "reason": reason,
        ]
        if let reasonDetail, !reasonDetail.isEmpty { body["reasonDetail"] = reasonDetail }
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, resp) = try await safe(req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        if code == 401 { throw APIError.unauthorized }
        guard (200..<300).contains(code) else {
            let msg = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["error"] as? String
            throw NSError(domain: "HRMS", code: code,
                          userInfo: [NSLocalizedDescriptionKey: msg ?? "Could not submit your time-off request."])
        }
    }

    /// POST /api/time-off/{id}/cancel — owner's PENDING requests only.
    func cancelTimeOff(id: String) async throws {
        if isPreview { return }
        var req = URLRequest(url: base.appendingPathComponent("api/time-off/\(id)/cancel"))
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, resp) = try await safe(req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        if code == 401 { throw APIError.unauthorized }
        guard (200..<300).contains(code) else {
            let msg = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["error"] as? String
            throw NSError(domain: "HRMS", code: code,
                          userInfo: [NSLocalizedDescriptionKey: msg ?? "Could not cancel the request."])
        }
    }

    // MARK: - Submit weekly timesheet (POST /api/timesheet)

    /// POST /api/timesheet {weekStart, entries:[{date, hours}]} — weekend /
    /// public-holiday hours for Off-In-Lieu credit.
    func submitTimesheet(weekStart: String, entries: [TimesheetEntry]) async throws {
        if isPreview { return }
        var req = URLRequest(url: base.appendingPathComponent("api/timesheet"))
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let body: [String: Any] = [
            "weekStart": weekStart,
            "entries": entries.map { ["date": $0.date, "hours": $0.hours] },
        ]
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, resp) = try await safe(req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        if code == 401 { throw APIError.unauthorized }
        guard (200..<300).contains(code) else {
            let msg = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["error"] as? String
            throw NSError(domain: "HRMS", code: code,
                          userInfo: [NSLocalizedDescriptionKey: msg ?? "Could not submit your timesheet."])
        }
    }

    // MARK: - Clock in / out (POST /api/mobile/attendance/clock-{in,out})

    enum ClockAction: String { case clockIn = "clock-in", clockOut = "clock-out" }

    func clock(_ action: ClockAction) async throws {
        if isPreview { return }
        var req = URLRequest(url: base.appendingPathComponent("api/mobile/attendance/\(action.rawValue)"))
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, resp) = try await safe(req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        if code == 401 || code == 403 { throw APIError.unauthorized }
        guard (200..<300).contains(code) else {
            let msg = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["error"] as? String
            throw NSError(domain: "HRMS", code: code,
                          userInfo: [NSLocalizedDescriptionKey: msg ?? "Could not record the punch."])
        }
    }

    // MARK: - Upload a supporting document (POST /api/upload, multipart)

    /// Uploads a photo (e.g. a medical certificate) to the web app's existing
    /// upload endpoint and returns the `{url, fileName}` pair that
    /// `POST /api/leave` accepts as `documentUrl`/`documentFileName`.
    func uploadDocument(imageData: Data, fileName: String) async throws -> (url: String, fileName: String) {
        if isPreview { return ("/api/uploads/preview.jpg", fileName) }
        let boundary = "hrms-\(UUID().uuidString)"
        var req = URLRequest(url: base.appendingPathComponent("api/upload"))
        req.httpMethod = "POST"
        req.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        req.timeoutInterval = 90

        var body = Data()
        body.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"\(fileName)\"\r\nContent-Type: image/jpeg\r\n\r\n".utf8))
        body.append(imageData)
        body.append(Data("\r\n--\(boundary)--\r\n".utf8))
        req.httpBody = body

        let (data, resp) = try await safe(req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        if code == 401 || code == 403 { throw APIError.unauthorized }
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        guard (200..<300).contains(code), let url = json?["url"] as? String else {
            let msg = json?["error"] as? String
            throw NSError(domain: "HRMS", code: code,
                          userInfo: [NSLocalizedDescriptionKey: msg ?? "Could not upload the photo."])
        }
        return (url, (json?["fileName"] as? String) ?? fileName)
    }

    // MARK: - Submit a claim with receipt photo (POST /api/mobile/claims, multipart)

    func submitClaim(claimType: String, categoryId: String?, description: String,
                     amount: Double, expenseDate: String,
                     imageData: Data, fileName: String) async throws {
        if isPreview { return }
        let boundary = "hrms-\(UUID().uuidString)"
        var req = URLRequest(url: base.appendingPathComponent("api/mobile/claims"))
        req.httpMethod = "POST"
        req.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        req.timeoutInterval = 90

        var body = Data()
        func field(_ name: String, _ value: String) {
            body.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(name)\"\r\n\r\n\(value)\r\n".utf8))
        }
        field("claimType", claimType)
        if let categoryId { field("categoryId", categoryId) }
        field("description", description)
        field("amount", String(format: "%.2f", amount))
        field("expenseDate", expenseDate)
        body.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"receipt\"; filename=\"\(fileName)\"\r\nContent-Type: image/jpeg\r\n\r\n".utf8))
        body.append(imageData)
        body.append(Data("\r\n--\(boundary)--\r\n".utf8))
        req.httpBody = body

        let (data, resp) = try await safe(req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        if code == 401 || code == 403 { throw APIError.unauthorized }
        guard (200..<300).contains(code) else {
            let msg = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["error"] as? String
            throw NSError(domain: "HRMS", code: code,
                          userInfo: [NSLocalizedDescriptionKey: msg ?? "Could not submit your claim."])
        }
    }

    // MARK: - Profile: self-edit + change password

    /// PATCH /api/employees/{id} with a `personalInfo` block. `id` is the
    /// internal employee id (== the session's employeeId claim), which the
    /// server's self-edit check requires. Only the provided keys are updated.
    func updateProfile(employeeId: String, personalInfo: [String: Any]) async throws {
        if isPreview { return }
        var req = URLRequest(url: base.appendingPathComponent("api/employees/\(employeeId)"))
        req.httpMethod = "PATCH"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: ["personalInfo": personalInfo])
        let (data, resp) = try await safe(req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        if code == 401 { throw APIError.unauthorized }
        guard (200..<300).contains(code) else {
            let msg = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["error"] as? String
            throw NSError(domain: "HRMS", code: code,
                          userInfo: [NSLocalizedDescriptionKey: msg ?? "Could not save your profile."])
        }
    }

    /// PATCH /api/profile/password {currentPassword, newPassword}. newPassword ≥ 6 chars.
    func changePassword(current: String, new: String) async throws {
        if isPreview { return }
        var req = URLRequest(url: base.appendingPathComponent("api/profile/password"))
        req.httpMethod = "PATCH"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: ["currentPassword": current, "newPassword": new])
        let (data, resp) = try await safe(req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        if code == 401 { throw APIError.unauthorized }
        guard (200..<300).contains(code) else {
            let msg = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["error"] as? String
            throw NSError(domain: "HRMS", code: code,
                          userInfo: [NSLocalizedDescriptionKey: msg ?? "Could not update your password."])
        }
    }

    // MARK: - Push notifications (APNs device token)

    /// POST /api/mobile/push-token {token, platform: "ios", environment}.
    func registerPushToken(_ token: String, environment: String) async throws {
        try await pushToken(method: "POST", body: ["token": token, "platform": "ios", "environment": environment])
    }

    /// DELETE /api/mobile/push-token {token} — on sign-out, best effort.
    func unregisterPushToken(_ token: String) async throws {
        try await pushToken(method: "DELETE", body: ["token": token])
    }

    private func pushToken(method: String, body: [String: Any]) async throws {
        if isPreview { return }
        var req = URLRequest(url: base.appendingPathComponent("api/mobile/push-token"))
        req.httpMethod = method
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (_, resp) = try await safe(req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        if code == 401 { throw APIError.unauthorized }
        guard (200..<300).contains(code) else { throw APIError.http(code) }
    }

    // MARK: - Authenticated PDF download (existing payslip PDF route)

    func downloadPDF(path: String) async throws -> Data {
        var req = URLRequest(url: base.appendingPathComponent(path))
        req.setValue("application/pdf", forHTTPHeaderField: "Accept")
        let (data, resp) = try await safe(req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else { throw APIError.http(code) }
        return data
    }

    // MARK: - Plumbing

    private func get<T: Decodable>(_ path: String) async throws -> T {
        try await get(url: base.appendingPathComponent(path))
    }

    /// `forbidden`: when given, a 403 means "signed in but not allowed" (e.g. not a
    /// Trainer Admin) rather than an expired session.
    private func get<T: Decodable>(url: URL, forbidden: APIError? = nil) async throws -> T {
        var req = URLRequest(url: url)
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, resp) = try await safe(req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        if code == 403, let forbidden { throw forbidden }
        if code == 404, forbidden != nil { throw APIError.notFound }
        if code == 401 || code == 403 { throw APIError.unauthorized }
        guard (200..<300).contains(code) else { throw APIError.http(code) }
        do {
            return try decoder.decode(T.self, from: data)
        } catch {
            throw APIError.decoding
        }
    }

    /// Every HRMS call: tells the server which app version is calling (force update), and turns a
    /// 426 (this app is older than the store's) into the blocking Update required screen.
    private func safe(_ req: URLRequest) async throws -> (Data, URLResponse) {
        var req = req
        req.setValue("ios", forHTTPHeaderField: "X-App-Platform")
        req.setValue(UpdateGate.appVersion, forHTTPHeaderField: "X-App-Version")
        req.setValue(UpdateGate.appBuild, forHTTPHeaderField: "X-App-Build")
        let result: (Data, URLResponse)
        do { result = try await session.data(for: req) }
        catch { throw APIError.network }
        if (result.1 as? HTTPURLResponse)?.statusCode == 426 {
            let body = try? JSONSerialization.jsonObject(with: result.0) as? [String: Any]
            let url = (body?["storeUrl"] as? String).flatMap(URL.init(string:))
            await MainActor.run { UpdateGate.shared.require(url) }
            throw APIError.http(426)
        }
        return result
    }
}
