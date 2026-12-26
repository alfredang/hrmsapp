# CLAUDE.md

Guidance for Claude Code when working in this repository.

## Project

**TIA HRMS — native iOS app** (Swift + SwiftUI, MVVM; home-screen name **TIA HRMS** since v1.14, formerly "Tertiary HRMS"). The App Store build of Tertiary
Infotech Academy's HR Management System, **rebuilt fully native — no Capacitor, no WebView**.
Deployment target **iOS 16**, **iPhone and iPad** (iPad since 1.28 build 64, 26 Dec 2026). **Appearance (Alfred, 19 Nov 2026, v1.17; replaces the one-light-theme rule of 10 Nov)**:
Light, Dark or System, chosen only in **My Profile → Appearance** (`Theme/Appearance.swift`: `Appearance`,
`AppearanceStore`, `AppearanceCard`). Default System; `angch@` and `tansc@` start on Light
(`Appearance.lightDefaultEmails`, applied after sign-in when nothing is saved). Saved per device in UserDefaults
(`hrms_appearance`) and applied through `window.overrideUserInterfaceStyle`; never use `.preferredColorScheme`.
Light is the TIA premium-blue look (BRAND.md in `../../tertiary/tia-hrms-brand/`): pale blue-white surface, white
cards, navy text, royal-600 #2F5BE6 primary, gold-400 #F5B83D as a sparing accent. Dark matches the web app's
dark: #030712 page, #111827 cards, #F9FAFB text. The semantic tokens in `Theme.swift` (`ink`, `mist`, `sky`,
`surface`, `card`, `field`, `chipFill`/`chipInk`, `success`/`warning`/`danger`, `backdrop`) are dynamic colours
(`Color(light:dark:)`), so screens need no per-appearance code: always use them, never a raw hex or `.white` text on
the page surface. Brand tokens (`navy950`, `royal600`, `gold`) are fixed: use them for fills and for text on a fixed
fill (white on royal, navy on gold). Check a new screen in both appearances (`-uiPreview -hrms_appearance dark`).
App icon (since 1.28, Alfred, 26 Dec 2026): "TIA" over "HRMS" in white on the deep-blue gradient, the same design as the TIA LMS app (`../tiapeiapp/scripts/make_icon.swift`). Master `~/projects/tertiary/tia-hrms-brand/icon-1024.png`, generator `scripts/make_app_icon.swift`, shared with Android. The people-and-check icon is retired.
**This app is the design reference the Android app mirrors 1:1** — follow Apple HIG and the
`mobile-ios-design` skill for new screens.

## Relationship to the web app (hrms.tertiaryinfotech.com) and Coolify

This native app is a **client of the existing HRMS web backend** — it has no database of its own.

- The web app is a **Next.js 14** application deployed on **Coolify** at
  **`https://hrms.tertiaryinfotech.com`**, backed by a **PostgreSQL** database that also runs on
  the company's Coolify host. (The same Next.js codebase lives in the `tertiary-hrms` repo.)
- **The parent web tool's source is checked out locally at
  `/Users/alfredang/projects/tertiary/tertiary-hrms`** — refer to it directly to confirm how
  anything is done server-side (API route contracts under `src/app/api/**`, RBAC in
  `src/lib/mobile-api.ts` + `src/lib/utils.ts` `hasAdminAccess`, Prisma schema, validation
  schemas). It is the source of truth for the mobile app's endpoints. Note: the Coolify
  PostgreSQL (`DATABASE_URL` in that repo's `.env`) is on a private host and is **not reachable
  from a dev machine** — verify data through the authenticated API or the web admin UI, not a
  direct DB connection.
- The iOS app **pulls all of its data from that Coolify deployment over HTTPS**. It never talks to
  PostgreSQL directly; every read/write goes through the web app's authenticated API, so all
  business rules, RBAC, and validation stay on the server — the single source of truth.
- **Authentication** reuses the web app's **NextAuth (Auth.js)** session. `Services/AuthService.swift`
  performs the standard NextAuth flow against Coolify: `GET /api/auth/csrf` →
  `POST /api/auth/callback/{credentials|otp}` → `GET /api/auth/session`. The resulting session cookie
  is stored in the shared cookie jar and reused for every subsequent API call, exactly as a browser
  would. **Email + password**, **email one-time-code (OTP)**, and **Google** sign-in are supported.
- **Google sign-in** (`Services/GoogleSignInService.swift`) uses Apple's `ASWebAuthenticationSession`
  with an OAuth 2.0 **authorization-code + PKCE** flow — no third-party SDK, so the project stays on
  system frameworks only. It exchanges the code for a Google `id_token` and POSTs it to the
  pre-existing **`POST /api/auth/google-mobile`**, which verifies the token with Google, checks the
  audience against `GOOGLE_CLIENT_ID` / `GOOGLE_IOS_CLIENT_ID` / `GOOGLE_ANDROID_CLIENT_ID`, blocks
  INACTIVE employees, and sets the same NextAuth session cookie. Setup, both sides:
  1. **Google Cloud Console** → *APIs & Services → Credentials → Create credentials → OAuth client
     ID → iOS*, bundle id `com.tertiaryinfotech.hrportal`. An iOS client has **no secret** — the id
     is a public value, and trust comes from the server verifying every token.
  2. In `project.yml`, set `GOOGLE_IOS_CLIENT_ID` to that id and `GOOGLE_IOS_URL_SCHEME` to the same
     id with its dot-separated components **reversed** (`123-abc.apps.googleusercontent.com` →
     `com.googleusercontent.apps.123-abc`), then `xcodegen generate`. Both feed `Info.plist`
     (`GIDClientID` + `CFBundleURLTypes`). Left empty, the app **hides the Google button** entirely.
  3. On the **web app**, paste the same id into *Settings → Credentials → **Mobile Sign-In
     (Google)*** so the backend accepts tokens minted for the iOS client. It is stored in
     `CompanyCredential` and read live — **no redeploy needed**. (A `GOOGLE_IOS_CLIENT_ID` env var
     on Coolify still works as a fallback.)
  **The Android app uses this same OAuth client** (its `build.gradle.kts` default since Android 1.23), so never
  delete or rotate it without updating Android. **Continue with Google shows with no email typed** (build 50,
  23 Nov 2026: `usesGoogleByDefault` = empty or company email). Google's account chooser picks the account. Change
  the login on both platforms in the same turn.
- **Expired company Google token**: the Gmail/Drive refresh token that sends OTP emails expires
  periodically. An admin renews it in one click at **Settings → Credentials → "Sign in with Google
  to renew token"** (`/api/settings/google-oauth/start`) — the OAuth Playground is only a fallback.
- **Data endpoints**: the web app's pages are server-rendered (React Server Components) and don't
  expose JSON, so a small, **additive `/api/mobile/*` namespace was added to the web
  backend** purely to feed this app (`summary`, `profile`, `leave`, `employees`, `expenses`,
  `payslips`, `calendar`, plus writes: `claims` POST for receipt-photo claim submission and
  `attendance` + `attendance/clock-{in,out}` for clock punches). These endpoints only re-expose
  data/flows the web app already owns and do **not** change any existing web page or behaviour.
  The app also calls a few pre-existing endpoints (`/api/timesheet`, `/api/leave` POST for
  applying, `/api/payroll/payslip/{id}/pdf`).
- **Deploy coupling**: because the mobile data endpoints live in the web backend, new mobile data
  needs (new fields/endpoints) require a change in the `tertiary-hrms` repo and a Coolify redeploy
  (its build runs `prisma db push`). Changing the deployed URL/scheme means updating
  `AuthService.baseURL` here.

## Features

**Included** (HR modules — mirrors the web app for an employee):
- **Login frontend** — TIA premium-blue email + password, email-OTP, and **Google sign-in**; session
  persists across launches.
- **Dashboard** — leave balances (AL / MC / OT), expenses YTD, quick actions, and (for
  approvers — role ADMIN/HR/MANAGER, i.e. `summary.isAdmin`) three KPI tiles: Full-time staff, Interns, Pending approvals (→ `ApprovalsView`).
  Carries the notifications **bell with unread badge** (`brandBar(bell:)`).
- **Leave** — balances, full request history, and **apply for leave** with a **live working-days
  preview** (weekends + SG public holidays auto-excluded, computed client-side in
  `Theme/WorkingDays.swift` from the public `GET /api/public-holidays?year=` — plain `yyyy-MM-dd`,
  parsed via `Fmt.ymdDate`; the server still computes the authoritative deduction/proration).
  Medical leave attaches an **MC photo** (camera/library → `POST /api/upload` → attached to the request).
  **Leave rules (v1.14, server-enforced; `Models/LeaveRules.swift`)**: `POST /api/leave` 400s carry a
  `code` decoded into `LeaveSubmitError` — `AL_EXCEEDS_BALANCE` (shows the message + NPL figures and an
  **"Apply as No Pay Leave instead"** button that resubmits the same dates with the `NPL` type id),
  `INTERN_MC_NOT_PAID`, `NPL_CAP_EXCEEDED`. Interns (`roles` exactly `["INTERN"]`) picking MC are
  switched to No Pay Leave up front with reason "Sick leave (MC)" and the MC photo kept (mirrors the
  web form's `internSick`). The Leave tab shows the **No Pay Leave** card from the NPL balance row
  (`proRated` = the cap, a flat 14 days a year since 20 Nov 2026, `available` = remaining).
- **Trainer Admin** (Trainer Admins only, More → Manage; renamed from "Trainer Management" in 1.19 to match the web) — `TrainersView` loads the whole list once
  (`GET /api/mobile/trainers`) and filters on the device with `TrainerDirectory` (mirrors the web
  `filterTrainers` / `topTags`): three KPI tiles and an ACLP / Non-ACLP / All control (opens on ACLP, A–Z by name), `.searchable` with skill / certification suggestions + counts that become
  removable tokens, one Filters menu (ACLP/ACTA/DACE/DDDLP/Finance/IBF Fit, Trainers/Applicants), compact rows
  (name, badges, matching skill first) with a contact menu (call / WhatsApp `wa.me/65XXXXXXXX` for 8-digit SG
  numbers / email / copy — `ContactLinks`). `TrainerProfileView` over `GET /api/mobile/trainers/{id}` (NRIC masked
  `S****567D` with a Show toggle; Call / WhatsApp / Email / Copy buttons; collapsible sections). Shown only when `summary.canManageTrainers`
  (role TRAINER_ADMIN); the server returns 403 otherwise. Models in `Models/TrainerModels.swift`,
  decoded leniently (importer-built JSON).
- **Approvals** (approvers only) — approve/reject pending **leave, time off, expense & No Pay Leave payback** requests in-app
  (`GET /api/mobile/approvals` + `GET /api/time-off` (approvers get everyone's); actions
  `POST /api/leave|time-off|expenses/{id}/approve|reject`). Leave and time off are **one-line tables**
  (`OneLineTable` in `Views/Components/NeatComponents.swift`: frozen name column, the rest scrolls sideways;
  order name, status, type, dates, days, applied, reason) — a tap opens `RecordSheet` with the full reason
  and Approve / Reject. Time Off has a Mine / Team switch for approvers; Leave & MC has People / Requests. Gated by
  `summary.isAdmin`; **enforced server-side** (403 for staff/interns), not just hidden in the UI.
- **Team** — company directory (richer contact fields for supervisory roles); approvers see Staff / Interns as two lists. Approvers tap a
  person for `EmployeeRecordsView` (`GET /api/mobile/employees/{id}/records`, approver-or-self):
  clock-in history (→ full clock in/out list by month), MC history (codes MC/SL) and leave history.
- **Payslips** — list of personal payslips with a native **PDFKit** viewer for the authenticated payslip PDF.
- **Expenses** — personal expense claims with status and approved totals, plus **submit a claim
  with a receipt photo** (camera or library → `POST /api/mobile/claims` multipart → the server
  files the photo in the employee's own Google Drive folder under "Expense Claims" /
  "Medical Claims" and raises the approval). Expense and Medical claim types.
- **Clock In / Out** — `ClockView`: clock in / out with a live elapsed timer and a **monthly daily
  history** (check-in, check-out, hours, month total — `AttendanceHistorySection` over
  `/api/mobile/attendance/history?month=`), one-tap punches stored centrally in `AttendancePunch`.
- **Timesheet = interns only** (`Views/TimesheetViews.swift`, mirrors the web 10 Nov 2026):
  approvers get ONE `TimesheetAdminView` (More → Manage → Timesheet) — pending missing punches
  (`GET /api/attendance/corrections?scope=all&status=PENDING`, approve/reject `POST /api/attendance/corrections/{id}`),
  Off In Lieu entries (`GET/POST /api/timesheet/admin`) and every intern's days + hours for a month
  (`/api/mobile/attendance/summary?month=`), tap an intern → `InternAttendanceDetailView`. The separate
  "Intern Attendance" screen is gone. Interns see `MyTimesheetView`; accountants who must clock in
  (`auth.mustClockIn`) see `MyTimesheetView` **and** Off In Lieu; other staff see **Off In Lieu**
  (`WeeklyTimesheetView`, weekend / PH hours) and no Timesheet.
- **Notifications** — in-app list + nav-bar bell with unread badge. `GET /api/notifications`
  (raw array, already filtered to relevant notices by the server), mark-read `POST /api/notifications/{id}/read`.
  `NotificationStore` keeps the badge in sync.
- **Calendar** — a **month grid of the whole team's approved leave** (`GET /api/mobile/team-calendar`),
  with an Everyone / Only me filter, a "Leave shown for" person filter for approvers and a per-day detail sheet. A colleague's leave **type** is masked
  server-side unless the viewer is the person themselves or an approver — medical leave would otherwise
  disclose health information company-wide. Only APPROVED leave is returned.
- **Profile** — full employee record, with **self-service Edit** (`PATCH /api/employees/{id}`,
  `personalInfo` block; `id` = internal employee id) and **Change Password**
  (`PATCH /api/profile/password`, min-6). Employment/role fields stay admin-only (web).

**Excluded** (by product decision):
- **Accounting module** entirely (bank-statement import, transaction dedupe, reconciliation, income/expense tracking) — finance/back-office only, not part of the mobile employee experience.
- **Admin authoring/management** flows that are heavy form/desktop work (creating employees, generating payroll, editing company settings, credential management, email templates). Approvals counts are surfaced on the dashboard, but bulk admin is done on the web.
- **Woods Square building access** — not part of the mobile employee experience (product decision).

## iPad (1.28 build 64, 26 Dec 2026, WAITING_FOR_REVIEW, replaced build 63)
Universal (`TARGETED_DEVICE_FAMILY "1,2"`); iPad allows all orientations (`UISupportedInterfaceOrientations~ipad`), iPhone stays portrait. Same tabs and roles (iPadOS draws them at the top). Every `ScrollView`'s content ends with `.readableColumn()` (`Theme.readableWidth` 700, no effect on iPhone): add it to new screens. On-screen device names use `Theme.deviceName`. Installed on Alfred's iPad "AA" (UDID 00008122-001C41A922B9801C) with profile "HRMS Dev 2026-12" (`xcodebuild … CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY="Apple Development"` after unlocking `tia-signing.keychain-db`), so development signing works again. An App Store upload of a universal build needs iPad screenshots, and iPad support cannot be withdrawn once released. Store screenshots: `screenshots/ipad/` (2064x2752, set `APP_IPAD_PRO_3GEN_129`, `-uiPreview` data). UI tests reach tabs through `tab(app, name)` (iPad tabs are not a `TabBar`); test simulators "TIA HRMS iPad Pro 13" (windowing off) and "TIA HRMS iPad Air 11".

## 1.26 build 60 (2 Dec 2026, WAITING_FOR_REVIEW, replaced build 59; 1.25 build 58 is live): balance today on Month for pay
- Each leave card on Team → person → Month for pay shows **Balance today** and how it is worked out (`PayMonthSummary.Balances`, lenient decode; web 5d96bbc `balances`), same text as the web card. Hints "Taken this month (paid / deducted)". Test `testPayMonthShowsBalancesAndHowTheyAreWorkedOut`. Android 1.32 (53) mirrors it.

## 1.26 build 59 (2 Dec 2026): Time Off and Clock In/Out on Month for pay
- Team → a person → **Month for pay** has two more cards (Alfred, 2 Dec 2026): **Time Off** (dates with approved time off, hint "N h approved") and **Clock In/Out** (dates clocked in; "Not required to clock in" for staff with none). `PayMonthSummary` `timeOffDays` / `timeOffHours` / `clockDays` / `mustClockIn` (optional: an older server shows four cards), from web b1b4225 (`payMonthDayCounts`). Tests `testPayMonthShowsTimeOffAndClockDays`, UI `testRecordsMonthForPay`. Android 1.31 (52) and the web card mirror it.

## 1.25 build 57 (26 Nov 2026, WAITING_FOR_REVIEW; 1.24 build 56 is live): interns see their payslips
- More → Finance always shows **Payslips**, interns included (Alfred, 26 Nov 2026; web 9992329). UI test `testCpfSubmissionsForAdminsAndAccountantsOnly` checks `more.row.payslips` for staff and interns.

## 1.24 build 56 (26 Nov 2026, live, replaced build 55): CPF Submissions, payslip figures
- **Admins and accountants only** (`auth.showsCpfSubmissions` = `showsAdmin || showsAccountant`, never the Trainer Admin view or a Staff / Intern preview): `CpfSubmissionsView` (More → Finance after Payslips, `more.row.cpfsubmissions`; and a row at the top of Payslips, `payslips.cpfSubmissions`) over `GET /api/mobile/cpf-submissions` (web 26 Nov 2026, 403 for others, 502 when Drive is down). Server order (latest first) is kept. Each PDF opens in `CpfStatementPDFView` via `HRMSAPI.downloadPDF(path: downloadPath)` (same session as payslip PDFs) with a ShareLink.
- **Payslip figures** (same day): `Payslip` decodes `cpfEmployer`, `intern`, `unpaidLeaveDays`, `unpaidLeaveDeduction`, `paybackDays`, `paybackAmount` (missing → 0 / false). `Payslip.breakdown` → `PayslipBreakdownView` on each Payslips row and above the PDF: Gross pay, payback added back (already in gross), No Pay Leave deducted ("MC / No Pay Leave" for interns), staff CPF Employee / Employer / Total, interns "CPF: None (interns have no CPF)", Take-home pay. Same lines and order as the web payslip email (`src/lib/payslip-email.ts`). Money in `Fmt.sgd` (always "S$"). Tests `PayslipBreakdownTests`, UI `testPayslipShowsPayBreakdown`. Interns got a Payslips row in More in 1.25 build 57.
- `Payslip.cpfSubmission` (`CpfSubmissionRef?`, lenient: missing / null / malformed → nil) → "CPF statement" toolbar link on `PayslipPDFView` (`payslip.cpfStatement`). Models in `Models/CpfSubmissionModels.swift`. Tests `CpfSubmissionDecodingTests`, UI `testCpfSubmissionsForAdminsAndAccountantsOnly`. Android should mirror it.

## 1.24 build 55 (25 Nov 2026, replaced by build 56 in App Review; 1.23 build 54 is live): tab bars
- **Admins**: Home / Calendar / Team / SOP / More. **No Leave tab** (Alfred, 25 Nov 2026); leave management (`LeaveSummaryView`) stays on Home "Leave & MC" and More → Leave Management, and a `/leave` push opens it as a sheet. **Trainer Admin view**: Home / Trainers / SOP / More. The extra SOP tab has tag `MainTabView.sopTab` (6); staff and interns keep SOP at tag 3. UI tests `testSopTabReplacesTeamForStaff`, `testTrainerAdminViewAs`, `testApproverViewAsPreviewsRoles`. Android 1.27 (48) mirrors it (`MainTabs.routes`).

## 1.23 build 54 (25 Nov 2026, live): person records
- Team → a person: **Month for pay** (Alfred, 26 Nov 2026) under the header: `PayMonthSection` (month arrows, `AttendanceMonth`) over `GET /api/mobile/employees/{id}/pay-month?month=YYYY-MM` → `PayMonthSummary` (Annual Leave, No Pay Leave, `mcLabel` "No Pay MC" interns / "Paid MC" staff, Payback); hidden if the server has no endpoint. Calendar month totals: **Payback** chip instead of Time Off (`TeamCalendarResponse.paybacks`, paid-back No Pay Leave comes off No Pay Leave). Tests `testPaybacksReplaceTimeOffAndComeOffNoPayLeave`, `testPayMonthDecodesAndLabelsTheMcCard`, UI `testRecordsMonthForPay`.
- Team → a person (`EmployeeRecordsView`): **Leave / MC / No Pay Leave tiles** ("5 taken", "7/12 balance": `RecordsBalance`, `BalanceTile`, `records.balance.<code>`) replace Days clocked / MC days / Leave days. **Clock-in history only when `mustClockIn`** (interns, accountants without an approver role; staff have none, Alfred 25 Nov 2026). **Payback history** (`RecordsPayback`, `PaybackRow`) and **Expense claim history** (shared `ExpenseClaimRow`). Server web 796793a adds `balances`, `intern`, `mustClockIn`, `paybacks`, `claims` to `/api/mobile/employees/{id}/records` (allowance = earned-to-date + carried over, as the Leave tab); an older server keeps the old tiles. Tests `RecordsBalanceTests`, UI `testRecordsShowBalancesAndClockOnlyForInterns`. Android 1.26 (47) mirrors it.

## 1.22 build 53 (23 Nov 2026, WAITING_FOR_REVIEW, replaced 52): SOP areas collapse
- `SopListView`: every area is a collapsible header (`sop.area.<name>`, SOP count, chevron), all collapsed at first; a non-empty search opens every area with a match. Android 1.25 (46) mirrors it.

## 1.22 build 52 (23 Nov 2026, replaced build 49 in review): act on notices; No Pay Leave payback
- **Approve / Reject on the notice** (Alfred: "the notice should not be just info only"): for `auth.showsAdmin`, a request notice (leave, MC, time off, claim, payback, missed punch) shows Reject / Approve (`notice.approve|reject.<id>`). `AppNotification.requestAction` = server `action {kind, requestId}` (web 23 Nov 2026) or derived from the type + `?request=` link; `HRMSAPI.decide(_ action:)` routes it (`ApprovalKind.payback` = `/api/leave/payback/{id}/approve|reject`, corrections via `decideCorrection`). Tapping the notice still opens the screen.
- **Payback in Approvals and Home**: `/api/mobile/approvals` `paybacks` (`PendingPayback`, decoded leniently: an older server gives none) → `PaybackTable` + `RecordSheet`; Home "Waiting for approval" row **Payback** (`home.pending.payback`), counted in `PendingApprovals.total`. **No Missed punches row on Home** (Alfred, 23 Nov 2026: "nobody can understand"); punches stay in More → Timesheet and the Pending approvals tile no longer counts them. A **Refresh** button (`home.pending.refresh`) reloads the counts and the notices; a failed or cancelled refresh keeps the last counts (it used to drop the whole section). Build 52. `/leave/payback` links open Approvals for approvers.
- Why only one notice for two emails: the requester cancelled the other payback 11 s after submitting; the server hides a decided / cancelled request's notice. The web now emails the approvers "Cancelled: No Pay Leave payback …" and recreates any missing notice of a pending payback (`ensurePaybackNotices`).
- Tests: `NoticeActionTests`; UI `testRequestNoticesCarryApproveAndReject`, `testApprovalsListPaybacks`; `-uiPreviewOpen notifications`. Android mirrors it (Approvals "Payback" tab, `NoticeActionTest`).

## 1.22 build 49 (23 Nov 2026, WAITING_FOR_REVIEW)
- **Google always shows its account chooser** (Alfred, 23 Nov 2026): `GoogleSignInService.authorize` sends `prompt=select_account` on every sign-in; `login_hint` (typed company email or `hrms_google_company_email`) only prefills; no `hd` (it hid personal accounts, which part-time staff and interns may use, and opened a type-your-email page). Gate: `~/.claude/skills/tia-frontend-design/scripts/check_google_account_chooser.sh .` must print `clean`.

## 1.21 build 45 (22 Nov 2026)
- **Sign-in defaults** (`LoginView.emailStep`, `AuthViewModel.usesGoogleByDefault`): one first screen; a @tertiaryinfotech.com email → Continue with Google (login hint) + a full-width tinted "Email me a sign-in code" button (build 46), with "Interns and part-time staff: sign in with a code sent to your email." under it; any other email → "Email me a sign-in code". "Sign in with a password" is the last, small grey link. Only email codes exist on the server (no SMS / WhatsApp provider yet). `-uiPreviewLogin email|intern` previews both (it now wins over `-uiPreview`). UI test `testLoginDefaultsByEmail`.

## 1.21 build 44 (22 Nov 2026, replaces build 42 in App Review; 43 was never uploaded)
- **Accountants**: tabs Home / **Income** (`BankTransactionsView(.credit)`) / **Expenses** / More; no calendar (a calendar push opens as a sheet), no More → Calendar.
- **Trainer Admin view**: Home / Trainers / More (no calendar tab or More row).
- **Calendar privacy** (server, web 22 Nov 2026): staff and interns get only their own leave, MC, NPL, time off and the holidays; only admins see everyone. The Everyone / Only me filter shows for admins only; others see "My leave and holidays".

## 1.21 build 43 (22 Nov 2026, replaces build 42 in App Review)
- Tab 3 per role: admins **Team**, accountants **Expenses** (`BankTransactionsView(direction: .debit)`, the month's bank debits), everyone else **SOP**. SOP stays in More for accountants. UI test `testSopTabReplacesTeamForStaff` covers all three.

## 1.21 build 42 (22 Nov 2026, replaces build 41 in App Review)
- **One-tap company Google sign-in**: `ASWebAuthenticationSession` is no longer ephemeral (shares Safari's Google sign-in); (`hd` and the hint-without-chooser were replaced in 1.22 build 49: see above). The private session made people type an email each time and iOS offered the personal Gmail passkey first, which the server refuses. Caption under the button: company account; part-timers and interns use email.

## 1.21 build 41 (22 Nov 2026, replaces build 40 in App Review)
- **Team tab = admins only** (`auth.showsAdmin`); everyone else gets an **SOP** tab (tag 3) with `SopListView` / `SopDetailView` (`Views/SopViews.swift`, `Models/SopModels.swift`) over `GET /api/mobile/sops` (any signed-in employee). More → Documents → SOP opens the same native screen. Opening web /sop in Safari failed (no web session, Google 400). The server 403s `/api/mobile/employees` for non-admins (web 22 Nov 2026). UI test `testSopTabReplacesTeamForStaff`.

## 1.21 build 40 (22 Nov 2026)
- Nav title is **TIA HRMS** (`BrandBarTitle`), not the company name.
- **Finance details**: every accountant Home Finance row opens a screen (`Views/FinanceViews.swift`, `Models/FinanceModels.swift`): Income / Expenses = `BankTransactionsView` over `GET /api/mobile/finance/transactions?direction=&month=`; Bank statements = `BankStatementsView` over `GET /api/mobile/finance/statements`; Bank reconciliation = `ReconciliationView` over the web's `GET /api/accounting/reconciliation` and `/{id}` (Decimal strings, decoded leniently). Read-only; actions stay on the web (footer links). Pending claims opens Approvals for approvers only. UI test `testAccountantFinanceRowsOpenDetails`.
- **Trainer search on Home**: `TrainerHomeSearch` (TrainersView.swift) under the Trainer Admin title (and in the Trainer Admin section of a non-admin Home): popular skills, live matches, "See all" → `TrainersView(aclp: .all, query:, tags:)`. The View As row sits right under the name. UI test `testTrainerHomeSearch`.
- **View As**: full role previews only for `AuthViewModel.viewAsEmails` (angch@, mirrors web `src/lib/view-as-policy.ts`); Trainer Admins keep My view / Trainer Admin. The `-uiPreview` admin signs in as angch@.
- **Team**: rows show full name, department, an employment pill (`Employee.employmentLabel`: Full time / Part time / Contract / Intern) and email (approvers).
- **Server rules the app relies on** (web f87e76d): staff log in only with @tertiaryinfotech.com (Part time staff and interns may use personal email, `src/lib/login-policy.ts`); elevated roles only for the people in `src/lib/role-policy.ts` (Alfred all; Tan Soik Ching ADMIN + TRAINER_ADMIN; Jasmine Sho ACCOUNTANT; Deepa TRAINER_ADMIN), everyone else STAFF or INTERN; `/api/notifications` returns only relevant notices (approval links carry `?request=<id>`, which `PushRoute` strips).

## Home per role (1.20 build 36, 22 Nov 2026)
Each role has its own Home (`DashboardView`), mirroring the web dashboard's `QuickActions` per view:
- **Must clock in** (`auth.mustClockIn`: interns, accountants without an approver role): `HomeClockCard` right under the greeting: today's punch, one-tap Clock in / Clock out (`/api/mobile/attendance` + `clock-in|out`), History → `ClockView`. Elapsed time only within 24 h.
- **Not admins** (staff, interns, accountants): a balance card, "Annual leave left" / "MC left" (summary `alAvailable` / `mcAvailable`; interns show "No pay"), with **Apply for leave** / **Apply for MC** opening `ApplyLeaveView` preset to AL / MC. Then the server's "My leave this year" tiles.
- **My Employment and Job Responsibilities** (1.28 build 63, Alfred, 26 Dec 2026): `Views/EmploymentViews.swift`, after the balances / finance rows and before Quick actions, from `employment` on `/api/mobile/summary`; never on the admin Home. My Profile: Job title, Manager, Job Responsibilities. Quick actions are now below the fold: UI tests must scroll to them.
- **Quick actions**: admins → Approvals, Leave & MC, Timesheet, Calendar. Interns → My timesheet, Request time off, Snap a claim, Calendar. Accountants who clock in → Snap a claim, Expense claims, My timesheet, Off In Lieu. Staff → Request time off, Snap a claim, Off In Lieu, Payslips.
- **Admins and staff never see Clock in / out** (Home or More → Attendance; web sidebar hides it for admins). More → Attendance shows only for interns and `mustClockIn`.
- The Welcome card opens **My Profile** (`home.profile`). The Edit sheet takes the record captured at tap time (`sheet(item:)`); Home and Profile keep their content while refreshing (a blanked Home reset the pushed Profile, and its Edit sheet came up white).
- **Admin Home** (build 37): Overview tiles (active staff, interns, Pending approvals = `PendingApprovals.total`), then **Waiting for approval** (Leave / MC / Time off / Expense claims → Approvals; Missed punches → admin Timesheet) built from `/api/mobile/approvals`, `/api/time-off` and pending corrections. No trainer tiles (Trainer Admin view only), no own balances.
- **Accountant Home** (build 37): clock card, then the Finance card only: pending claims, income / expenses this month with credit / debit counts, **Bank statements** (imports, covered up to) and **Bank reconciliation** (latest run, lines to review, or "Not run") from `financeKpis` (web e46f631, `getFinanceKpis`; fields optional). No quick actions, no Expenses YTD. `ClockView` cannot punch while previewing (`auth.isRolePreview`).
- Welcome card: chevron beside "Welcome back"; the name is one line across the full width (`minimumScaleFactor`).
- **Accountants have no leave, MC or time off** (build 37, web sidebar `noAccountant`): `LeaveRules.isAccountant` (ACCOUNTANT without ADMIN / HR / MANAGER) → `auth.showsAccountant` (also the Accountant preview): no Leave tab (a leave push opens as a sheet), no balance card / Apply / My leave / OT tile on Home, More → Applications without MC, Leave and Time Off.
- **Admins do not apply for leave or MC** (build 37): no balances on the admin Home; the admin Leave tab is `LeaveSummaryView` (everyone's Leave & MC); More → Applications hides MC / Leave for admins.
- **View As for approvers** (build 37): `ViewAs` = mine (Admin) / staff / intern / accountant / trainer. `auth.availableViews`; `auth.isRolePreview`; screens read `auth.showsAdmin` / `showsIntern` / `showsMustClockIn` while forms keep the real `isIntern` / `mustClockIn`. `ViewAsMenu` on Home (`home.viewAs`) and More (`more.viewAs`, menu for approvers, segmented for non-approver Trainer Admins); options `viewAs.<rawValue>`. A preview sends `/api/mobile/summary?view=staff|intern|accountant` (web 54a461f: leave tiles for staff/intern, finance tiles for accountant; an admin's own summary has neither). The Home clock card is disabled while previewing. UI test `testApproverViewAsPreviewsRoles`; preview `-uiPreviewViewAs staff|intern|accountant`.
- Preview roles: `-uiPreview` (admin), `-uiPreviewStaff`, `-uiPreviewIntern`. UI test `testHomeFollowsRole`.
- Roles on the server (22 Nov 2026): `angch@` holds all seven roles; `tansc@` holds ADMIN, ACCOUNTANT, TRAINER_ADMIN. Roles live in `User.roles` (Prisma); set them in the web admin (employee edit) or `PATCH /api/employees/{id}` `{roles}` as an admin.

## More = web sidebar; force update (1.20 build 38, 22 Nov 2026)
- **More** mirrors the web sidebar (`src/components/layout/sidebar.tsx` `isVisible`): My Stuff, People (admin: Staff, Interns; Trainers for TRAINER_ADMIN, else Trainer contacts), Processes, Accounting (admin / accountant: web links + the Drive Bank Statements folder), Finance (Claims, then Payslips; same order as the web's Accounting, Claim Management, Payroll Management, Alfred, 23 Nov 2026), Documents (SOP), System (admin: Settings), Help. Rows are a `Row` list (`more.row.<id>`, apply rows `more.apply.AL|MC`); web rows are SwiftUI `Link`s (XCUI type link, not button). Clock In/Out only for `showsMustClockIn` and never in the admin view (angch@ carries INTERN, which used to show Attendance to admins).
- **Force update**: every HRMSAPI request sends `X-App-Platform: ios`, `X-App-Version`, `X-App-Build` (in `safe()`). `UpdateGate` checks `GET /api/public/app-version` at launch and on foreground; older than `ios.liveVersion` → `UpdateRequiredView` (blocking overlay in `RootView`). A 426 from any call does the same. Server (web 90b2863, `src/lib/mobile-app-version.ts` + middleware): iOS live version = Apple's public lookup (moves only when Apple releases), Android = `ANDROID_LIVE_VERSION` (set after a Play production release is live). Apps without the header (iOS ≤ 1.19) get 426 on `/api/mobile/*` once ≥ 1.20 is live; they show "Request failed (426)". Preview: `-uiPreviewUpdateRequired`; tests `testUpdateGateComparesDottedVersions`, `testUpdateRequiredBlocksTheApp`.

## Accountants clock in; Trainer Admin rename (1.19 build 35, 20 Nov 2026)
- `LeaveRules.mustClockIn(roles:)` mirrors the server's `mustClockIn` (web `src/lib/attendance-policy.ts`): roles exactly `["INTERN"]`, or ACCOUNTANT without ADMIN / HR / MANAGER (case-insensitive here). Exposed as `auth.mustClockIn`; keep the two in step. Unit test `testMustClockInInternsAndAccountantsWithoutApproverRole`.
- More: the clock group is titled **Attendance** (was "Intern") and shows for interns and `mustClockIn` (approvers dropped in 1.20). Applications: interns Timesheet only; `mustClockIn` accountants Timesheet + Off In Lieu; everyone else Off In Lieu.
- `PushRoute.from(link:isAdmin:mustClockIn:)`: "/timesheet" opens `MyTimesheetView` for anyone who must clock in; "/attendance" opens `ClockView` for everyone (missed clock-in reminders). Test `testTimesheetAndAttendanceLinks`. `/api/attendance/missed` `isIntern` already means "must clock in" server-side.
- "Trainer Management" is **Trainer Admin** everywhere (More → Manage link, Home section title). Tile labels unchanged.
- **Trainer Admin view** (web View As "trainer", commit 1a394c4): `ViewAs` (`.mine` / `.trainerAdmin`, UserDefaults `hrms_view_as`) on `AuthViewModel`; `auth.isTrainerView` = chosen AND `canManageTrainers`. Always set the capability through `auth.applyTrainerCapability(_:)` (falls back to My view when lost); sign-out resets to My view. `MainTabView`: Home / Trainers (tag `trainersTab` = 5) / Calendar / More; switching View As selects Trainers or Home; push `.tab(1|3)` opens Leave / Team as a sheet while hidden. `DashboardView.trainerAdminHome` (trainer tiles + Open trainer directory only). `MoreView`: View As segmented control on top for Trainer Admins; in the trainer view only My Stuff, People (Trainer Admin), Help. Preview `-uiPreviewViewAs trainer`; UI test `testTrainerAdminViewAs`, unit test `testViewAsFallsBackWhenTrainerAdminIsLost`.

## Web parity of 20 Nov 2026, second round (1.18 build 34)
All new fields optional and decoded leniently (`try?` in `DashboardSummary` / `TeamCalendarResponse` `init(from:)`). Pure logic in `Models/TeamCalendarModels.swift`, tested in `ParityBuild34Tests`.
- Calendar colours: `CalendarLegendTable(data.categories)` (server legend, falls back to `CalendarCategory.fallback` = web calendar-categories.ts). `TeamLeaveEntry.resolvedCategory` (server `category`, else derived from `leaveType` on an older server; nil = hidden type → neutral amber). `TeamCalendarItem.build` makes chips / cards for leave, `timeOff` and `birthdays` after `TeamCalendarVisible` (Only me, person filter).
- Off-day shading: `OffDayShading.make` (staff: `ownWorkdays`; approver: picked person's `people[].workdays`, or own on Only me; none on Everyone; empty list = Mon–Fri; plus full-day Off Days).
- Month totals: `CalendarMonthSummary.personMonthSummary` is an exact port of the web `src/lib/calendar-summary.ts` (month is 1-based here). Keep the two in step.
- Profile: `EmployeeProfile.workSchedule` → Work Schedule card. Home: `leaveSummary` (staff / interns), `financeKpis` (accountants), `trainerKpis` (Trainer Admins; `TrainersView(aclp:)`).
- No Pay Leave is a flat 14 days a year (`LeaveRules.nplAnnualCapDays`, `nplCapNote`); never prorate it in text.
- UI tests: `testCalendarColoursTimeOffAndMonthTotals`, `testHomeTrainerTilesAndProfileWorkSchedule` (`-uiPreviewOpen profile`).

## Web parity of 20 Nov 2026 (1.18 build 33)
Every field below is optional in the decoder; a control whose data is absent is hidden (the app can reach users before the server). Logic is unit-tested in `ParityBuild33Tests`.
- **Calendar person filter** (replaces All / Staff / Interns): `TeamCalendarResponse.people` (`[{id,name,intern}]`, approvers only) → `TeamCalendarPeople` (HRModels.swift) builds the Staff / Interns groups with leave counts and filters by `employeeId`. No `people` → built from the entries when the viewer is an approver (`canSeeTypes` or a `group` tag), else no filter. The menu is Buttons in Sections (a Picker inside a Menu drops the section headers). Picking a person turns "Only me" off and vice versa.
- ~~**Workforce breakdown**~~ (removed with Analytics in 1.20): `AnalyticsData.breakdown` (`[{intern,gender,ageGroup,ethnicGroup}]`) → `WorkforceBreakdown(people, who:)` (AnalyticsModels.swift): fixed category orders, "Not recorded" last in grey, categorical slots `#5B82F0 #22978B #BF8420 #8E5FD0 #D9627A`, age ramp `#A9BEF7 #7F9DF3 #5B82F0 #3D63D6 #2A47A8`. `AnalyticsDonut` is drawn by hand (SectorMark needs iOS 17). Its Staff / Interns / All control is separate from the screen's filter card and starts on Staff.
- **Trainer tiles + ACLP control**: `TrainerStats(all)` counts the unfiltered list without applicants; `TrainerAclpFilter` (ACLP / Non-ACLP / All, default ACLP) is a parameter of `TrainerDirectory.filter`, which also sorts A–Z by name. A tile calls `clearAll(show)`.
- **Team lists**: `Employee.intern` (approvers only) → `EmployeeGroup`; `TeamView(group:)` so Home can open either list.
- **Home tiles**: Full-time staff / Interns / Pending approvals. Counts from `/api/mobile/employees` (ACTIVE people only, split on `Employee.intern`, the same list as Team), loaded after the summary; pending = `pendingLeaves + pendingClaims` (the summary endpoint has no time-off or punch counts, so it can be lower than the web tile).
- UI tests: `testCalendarPersonFilter`, `testTrainerAclpFilterAndKpiTiles`, `testTeamStaffInternListsAndHomeTiles`. `TEST_RUNNER_UITEST_APPEARANCE=dark|light` runs the UI tests in that appearance.

## Analytics removed (1.20 build 36, 22 Nov 2026)
Alfred: "too confusing". `AnalyticsView`, `AnalyticsModels`, `/api/mobile/analytics` calls and their tests are gone; do not bring them back. The web keeps its Analytics page.
- Calendar: `TeamLeaveEntry.group` ("staff" | "intern" | nil, approvers only) only groups the person filter on a server without `people`. Holidays are never filtered.

## Probation and CCP (1.27 build 61, 16 Dec 2026)
Alfred, 16 Dec 2026 (web 758e5a7): staff have a probation period (default 3 months; never interns or the two directors) and can be ticked as on the Career Conversion Programme (one year). The server sends phase, dates, label and sentence; the app only shows them. Date editing stays on the web.
- Models `Models/ProbationModels.swift` (`Probation`, `Ccp`, `ProbationRecord`, `LeaveSubmitResult`), optional on `EmployeeProfile` and `Employee`, decoded leniently (missing → nil; unknown phase → neutral pill). Views `Views/ProbationViews.swift`.
- My Profile: Probation and CCP cards. Team (admins): "On probation" / "Probation ended" / "CCP" tags. Team → person: `ProbationCcpCard` (`GET/POST/PATCH /api/employees/{id}/probation`); Pass / Fail and the CCP toggle only for role ADMIN (`auth.decidesProbation`, the server's own check; never in a View As preview). **Fail asks first** (it terminates the account); Pass does not, and is undone on the web ("Put back on probation").
- Apply for leave: `probation.restricted` on `/api/mobile/profile` shows the notice and "Submit as No Pay Leave"; `HRMSAPI.applyLeave` returns `LeaveSubmitResult` (`convertedToNpl`, `onProbation`, `notice`).
- Preview: Marcus Wong on probation and CCP, Siti Rahman decision due; `-uiPreviewStaff` is on probation; `-uiPreviewOpen records-probation`. Tests: `ProbationTests` (17), UI `testProbationAndCcpOnTeamAndRecords`, `testProbationOnProfileAndApplyLeave`.
- Test simulator: "TIA HRMS iPhone 17 Pro" (the plain "iPhone 17 Pro" no longer exists on this Mac).

## Signing on this Mac (16 Dec 2026)
The login keychain was replaced on 9-10 Dec 2026; the old signing keys sit in `login.keychain-db.sb-7e823a03-T23nKX-db`, which the login password no longer opens, so every old identity fails with `errSecInternalComponent` even with the Mac unlocked. Cloud signing is refused for the ASC API key. Since 1.27 the app is signed with Apple Distribution certificate F898BZM6LL (made through the API) in `~/Library/Keychains/tia-signing.keychain-db`; its key, p12 and the keychain password are in `~/.config/tertiary/ios-signing/` (mode 600, never print or commit). After a restart: `security unlock-keychain -p "$(cat ~/.config/tertiary/ios-signing/keychain.pass)" ~/Library/Keychains/tia-signing.keychain-db`. Release build: `xcodebuild archive … CODE_SIGNING_ALLOWED=NO`, then `codesign -f -s - --entitlements <application-identifier, team-identifier, aps-environment production, get-task-allow false> --generate-entitlement-der` on the archived app, set `ApplicationProperties:Team` in the archive's Info.plist, then `xcodebuild -exportArchive` with `ExportOptions.plist` (profile "HRMS App Store 2026-12"). Check the exported app's entitlements before uploading. There is no working development identity, so a device install needs a new development certificate the same way.

## Push notifications (since 1.15)
- `Services/PushManager.swift` + `AppDelegate` (`@UIApplicationDelegateAdaptor`): after sign-in it asks for alert/badge/sound, registers with APNs and POSTs the hex token to `/api/mobile/push-token` `{token, platform:"ios", environment: sandbox|production}` (DEBUG = sandbox); sign-out DELETEs it **before** the session cookie is cleared. A tapped push sets `pendingLink` (the payload's web `link`); `MainTabView` maps it through `PushRoute.from(link:isAdmin:isIntern:)` to a tab or a sheet. The in-app Notifications list routes the same way.
- Entitlement `Support/TertiaryHRMSiOSApp.entitlements` uses `$(APS_ENVIRONMENT)` (Debug development / Release production, set per config in `project.yml`). Push is enabled on the App ID; the manual App Store profile **"HRMS App Store API"** was regenerated with push on 11 Nov 2026. If a capability is ever added again, regenerate that profile (ASC API `POST /v1/profiles`, IOS_APP_STORE, cert JU3U329V25) or export fails with "doesn't include the aps-environment entitlement".
- Xcode has no Apple ID signed in on this Mac: archive/export with `-allowProvisioningUpdates -authenticationKeyPath ~/.appstoreconnect/private_keys/AuthKey_$ASC_KEY_ID.p8 -authenticationKeyID $ASC_KEY_ID -authenticationKeyIssuerID $ASC_ISSUER_ID`.
- The APNs auth key for the server is `B8VV93SZCQ` (team GU9WTSTX9M); the server holds it, never this repo.

## iPhone Calendar sync (since 1.15 build 28)
- `Services/CalendarSync.swift`: pure `HRMSCalendarSync.items(...)` (HRMS → `HRMSCalendarItem`, keys `leave:<id>` / `timeoff:<id>` / `holiday:<yyyy-MM-dd>`) and `plan(...)` (create / update / delete, collapses same-marker duplicates) — unit-tested in `CalendarSyncTests`; `CalendarAutoSync` is the EventKit executor + scheduler (sign-in, scenePhase .active, after apply/approve via `kick()`, `EKEventStoreChanged` debounced, 2-min timer). Only events whose notes carry the marker line `HRMS id: …` are touched; the window is −60…+366 days; a failed HRMS fetch never deletes anything. Settings: `Views/CalendarSyncSettingsView.swift` (UserDefaults keys `hrms.calSync.*`). Unticking a calendar or turning sync off removes our copies from it.
- `CalendarSyncEventKitTests` runs the real reconcile on a throwaway local calendar; grant access first: `xcrun simctl privacy <sim> grant calendar com.tertiaryinfotech.hrportal` (skips otherwise).
- Data: `/api/mobile/team-calendar?year=` (isSelf entries, holidays, everyone for admins) + `/api/time-off` (own, APPROVED). No server change needed.

## Build & run

Unit tests (`TertiaryHRMSiOSAppTests/`: leave-rule error decoding + trainer payloads):
`xcodebuild test -project TertiaryHRMSiOSApp.xcodeproj -scheme TertiaryHRMSiOSApp -destination 'platform=iOS Simulator,name=<sim>' CODE_SIGNING_ALLOWED=NO`

The `.xcodeproj` is **generated by XcodeGen and gitignored** — never edit it by hand; edit
`project.yml` and regenerate.

```bash
xcodegen generate          # after editing project.yml or adding/removing files

# Compile-check in the Simulator (no signing)
xcodebuild build -project TertiaryHRMSiOSApp.xcodeproj -scheme TertiaryHRMSiOSApp \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  -derivedDataPath /tmp/hrms_dd CODE_SIGNING_ALLOWED=NO

# Install on a connected iPhone.
# NOTE: this Mac has no Xcode account, so automatic signing fails ("No Accounts").
# Sideload via the ASC API instead: create an IOS_APP_DEVELOPMENT profile
# (bundle com.tertiaryinfotech.hrportal + the local "Apple Development" cert + the device),
# install it to ~/Library/MobileDevice/Provisioning Profiles/, build with MANUAL signing
# (PROVISIONING_PROFILE_SPECIFIER + CODE_SIGN_IDENTITY), and `xcrun devicectl device install app`.
# Use the device's UUID (`-destination 'id=<UUID>'`); `name=` does not resolve here.
xcrun devicectl list devices
```

New Swift files under `TertiaryHRMSiOSApp/` are picked up automatically on the next
`xcodegen generate`. No third-party dependencies — system frameworks only (SwiftUI, Foundation/
URLSession, PDFKit).

A screenshot/preview seed is available via launch arguments (`-uiPreview`, `-uiPreviewLogin
password|otp`, `-uiPreviewTab 0-4`, `-uiPreviewOpen leave|trainers|trainer|applyleave|payslips|…`,
`-uiPreviewLeave al-excess|intern-mc|npl`, `-uiPreviewIntern`) — used only for App Store capture; no fake data ships to real installs
(`AuthViewModel.bootstrap()`).

## Architecture

Single-coordinator MVVM around `AuthViewModel` (`@MainActor`). Networking is two actors:
`AuthService` (NextAuth sign-in) and `HRMSAPI` (typed reads + writes — apply-leave, submit-claim,
clock, approve/reject, upload, notifications, profile update, change password, public holidays —
plus PDF download), both riding the shared cookie store. `RootView` routes loading → `LoginView`
→ `MainTabView` (per role: admins Home / Calendar / Team / SOP / More; staff and interns Home / Leave / Calendar / SOP / More; accountants Home / Income / Expenses / More; Trainer Admin view Home / Trainers / SOP / More). Reusable TIA premium-blue controls live in `Views/Components/`.

**Security model — the app holds NO secrets.** It ships zero API keys/credentials; every call
rides the user's own NextAuth session cookie, and all RBAC/validation stays on the server (the
single source of truth). **Never** put a key (Coolify, DB, admin, etc.) in `Info.plist` or the
bundle — it is extractable from any App Store download. Approval access = role ∈ {ADMIN, HR,
MANAGER} (`hasAdminAccess` in the web repo `src/lib/utils.ts`), enforced server-side; the client
merely hides the UI behind `summary.isAdmin`.

## App Store submission

Bundle id **`com.tertiaryinfotech.hrportal`** → replaces the existing App Store record
**“Tertiary HRMS”** (ASC app `6759821144`; store name set to **TIA HRMS** with v1.14). Submission is driven by the bundled
`app-store-submission` skill (`.claude/skills/`) and `scripts/asc_submit.py`; per-app values live in
the gitignored `.env`. The app requires login, so App Review needs a **demo account** in the review
notes. `Support/PrivacyInfo.xcprivacy` declares Email (App Functionality, not tracking) only.

## Conventions

Follow the bundled `mobile-ios-design` skill: Apple HIG, SF Symbols, large typography, ≥44pt touch
targets. One light premium-blue theme (`.preferredColorScheme(.light)`); colours only from `Theme`.
Keep screens neat: group with `CollapsibleSection`, list admin records as one line (`OneLineTable`) with the
detail in a sheet (`RecordSheet`), put filters in a `Menu` rather than rows of chips. The tab bar stays at five
tabs (HIG maximum), so the house **Feedback** + **About** screens live in More → Help.
Tests: `TertiaryHRMSiOSAppTests` (unit) and `TertiaryHRMSiOSAppUITests` (UI on `-uiPreview` data; set
`TEST_RUNNER_SCREENSHOT_DIR=<dir>` to save screenshots). Extra capture flags: `-uiPreviewFlag team|requests`,
`-uiPreviewQuery <text>`, `-uiPreviewOpen timesheet|mytimesheet|timeoff|feedback|about`.
