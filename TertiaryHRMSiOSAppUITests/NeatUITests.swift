import XCTest

/// UI checks for the neat-UI screens, run on the `-uiPreview` sample data (no network, no login).
/// Set `TEST_RUNNER_SCREENSHOT_DIR=/some/dir` on `xcodebuild test` to also save PNGs there.
final class NeatUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    private func launch(_ args: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-uiPreview"] + args
        // `TEST_RUNNER_UITEST_APPEARANCE=dark|light` runs the same checks in that appearance.
        if let look = ProcessInfo.processInfo.environment["UITEST_APPEARANCE"], !look.isEmpty,
           !args.contains("-hrms_appearance") {
            app.launchArguments += ["-hrms_appearance", look]
        }
        app.launch()
        return app
    }

    /// A tab: the bottom bar on iPhone; on iPad the tabs sit at the top and are not a tab bar.
    private func tab(_ app: XCUIApplication, _ name: String) -> XCUIElement {
        guard UIDevice.current.userInterfaceIdiom == .pad else { return app.tabBars.buttons[name] }
        // Cards can carry the same label ("Leave"), so only the top strip counts as a tab.
        _ = app.buttons["More"].firstMatch.waitForExistence(timeout: 10)
        return app.buttons.matching(identifier: name).allElementsBoundByIndex.first { $0.frame.minY < 90 }
            ?? app.buttons["no-tab-\(name)"]
    }

    private func snap(_ app: XCUIApplication, _ name: String) {
        let shot = XCUIScreen.main.screenshot()
        let a = XCTAttachment(screenshot: shot); a.name = name; a.lifetime = .keepAlways; add(a)
        if let dir = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"], !dir.isEmpty {
            try? shot.pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
        }
    }

    /// An approver approves or rejects a request on the notice itself; Approvals lists paybacks (23 Nov 2026).
    func testRequestNoticesCarryApproveAndReject() {
        let app = launch(["-uiPreviewOpen", "notifications"])
        let approve = app.buttons["notice.approve.n0"]
        XCTAssertTrue(approve.waitForExistence(timeout: 10), "payback notice has Approve")
        XCTAssertTrue(app.buttons["notice.reject.n0"].exists)
        XCTAssertTrue(app.buttons["notice.approve.n00"].exists, "leave notice has Approve")
        XCTAssertFalse(app.buttons["notice.approve.n1"].exists, "an info notice has no buttons")
        snap(app, "notices-approve-reject")
        app.buttons["notice.reject.n0"].tap()
        XCTAssertTrue(app.alerts["Reject request"].waitForExistence(timeout: 5))
        app.alerts.buttons["Cancel"].tap()

    }

    func testApprovalsListPaybacks() {
        let app = launch(["-uiPreviewOpen", "approvals"])
        XCTAssertTrue(app.buttons["Sarah Lim"].firstMatch.waitForExistence(timeout: 10))
        app.swipeUp()
        let row = app.buttons["Mei Ling Goh"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5), "payback row in Approvals")
        row.tap()
        XCTAssertTrue(app.buttons["Approve"].waitForExistence(timeout: 5))
        snap(app, "approvals-payback")
    }

    func testTrainerSearchSuggestionsBecomeTokens() {
        let app = launch(["-uiPreviewOpen", "trainers"])
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText("py")
        let suggestion = app.staticTexts.matching(NSPredicate(format: "label == 'Python'")).firstMatch
        XCTAssertTrue(suggestion.waitForExistence(timeout: 5), "skill suggestion with a count")
        snap(app, "ui-trainers-suggestions")
        suggestion.tap()
        XCTAssertTrue(app.staticTexts["ALFRED ANG CHEW HOE (DR)"].waitForExistence(timeout: 5))
        snap(app, "ui-trainers-token")
        // Accreditation filter lives in one menu, reachable while searching.
        if app.keyboards.buttons["Search"].exists { app.keyboards.buttons["Search"].tap() }
        app.buttons["Filters"].firstMatch.tap()
        XCTAssertTrue(app.buttons["IBF Fit"].waitForExistence(timeout: 5))
        snap(app, "ui-trainers-filter-menu")
    }

    /// Trainer Admin view (More → View As, web view mode "trainer"): tabs Home / Trainers / Calendar /
    /// More, Home = the trainer tiles only, More without Applications; switching back returns to Home.
    /// Sign-in defaults (22 Nov 2026): a company email gets Google, any other email a one-time code;
    /// password is the last, small link.
    func testLoginDefaultsByEmail() {
        let staff = launch(["-uiPreviewLogin", "email"])
        XCTAssertTrue(staff.buttons["login.google"].waitForExistence(timeout: 10))
        XCTAssertTrue(staff.buttons["login.codeInstead"].exists)
        XCTAssertFalse(staff.buttons["login.sendCode"].exists)
        XCTAssertGreaterThan(staff.buttons["login.usePassword"].frame.minY, staff.buttons["login.codeInstead"].frame.minY,
                             "password is the last option")
        snap(staff, "login-staff")
        staff.terminate()

        let intern = launch(["-uiPreviewLogin", "intern"])
        XCTAssertTrue(intern.buttons["login.sendCode"].waitForExistence(timeout: 10))
        XCTAssertFalse(intern.buttons["login.google"].exists)
        snap(intern, "login-intern")
    }

    /// Only admins have the Team tab; staff and interns get SOP there, shown natively (22 Nov 2026).
    func testSopTabReplacesTeamForStaff() {
        let app = launch(["-uiPreviewStaff"])
        XCTAssertTrue(tab(app, "SOP").waitForExistence(timeout: 10))
        XCTAssertFalse(tab(app, "Team").exists, "staff do not see the full team")
        tab(app, "SOP").tap()
        // Every area starts collapsed (23 Nov 2026); tap one to open it.
        let area = app.buttons["sop.area.Human Resources"]
        XCTAssertTrue(area.waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["sop.row.apply-leave"].exists, "areas start collapsed")
        snap(app, "sop-list-collapsed")
        area.tap()
        let row = app.buttons["sop.row.apply-leave"]
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        snap(app, "sop-list")
        row.tap()
        XCTAssertTrue(app.staticTexts["sop.detail.title"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Steps"].exists)
        snap(app, "sop-detail")
        app.terminate()

        // Admins: Home / Calendar / Team / SOP / More, no Leave tab (25 Nov 2026).
        let admin = launch([])
        XCTAssertTrue(tab(admin, "Team").waitForExistence(timeout: 10))
        XCTAssertTrue(tab(admin, "SOP").exists, "admins get SOP after Team")
        XCTAssertFalse(tab(admin, "Leave").exists, "no Leave tab for admins")
        XCTAssertLessThan(tab(admin, "Team").frame.minX, tab(admin, "SOP").frame.minX)
        tab(admin, "SOP").tap()
        XCTAssertTrue(admin.buttons["sop.area.Human Resources"].waitForExistence(timeout: 10))
        snap(admin, "admin-tabs-sop")
        admin.terminate()

        // Accountants get Expenses there instead (22 Nov 2026).
        let acc = launch(["-uiPreviewViewAs", "accountant"])
        XCTAssertTrue(tab(acc, "Expenses").waitForExistence(timeout: 10))
        XCTAssertFalse(tab(acc, "SOP").exists)
        XCTAssertFalse(tab(acc, "Team").exists)
        XCTAssertTrue(tab(acc, "Income").exists, "accountants: Income in Calendar's place")
        XCTAssertFalse(tab(acc, "Calendar").exists)
        tab(acc, "Expenses").tap()
        XCTAssertTrue(acc.descendants(matching: .any)["finance.debit.total"].waitForExistence(timeout: 10))
    }

    /// Accountant Home: every Finance row opens its detail (Alfred, 22 Nov 2026).
    func testAccountantFinanceRowsOpenDetails() {
        let app = launch(["-uiPreviewViewAs", "accountant"])
        let income = app.buttons["home.finance.income"]
        XCTAssertTrue(income.waitForExistence(timeout: 10))
        income.tap()
        XCTAssertTrue(app.descendants(matching: .any)["finance.credit.total"].waitForExistence(timeout: 10))
        let first = app.buttons["finance.txn.CREDIT-0"]
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        snap(app, "finance-income")
        first.tap()
        XCTAssertTrue(app.staticTexts["Bank statement text"].waitForExistence(timeout: 5))
        app.swipeDown(velocity: .fast)
        app.navigationBars.buttons.element(boundBy: 0).tap()

        app.buttons["home.finance.expenses"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["finance.debit.total"].waitForExistence(timeout: 10))
        app.navigationBars.buttons.element(boundBy: 0).tap()

        app.buttons["home.finance.statements"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["finance.statements.total"].waitForExistence(timeout: 10))
        snap(app, "finance-statements")
        app.navigationBars.buttons.element(boundBy: 0).tap()

        app.buttons["home.finance.reconciliation"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["reconciliation.headline"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["reconciliation.item.i1"].exists, "opens on the lines to review")
        XCTAssertFalse(app.buttons["reconciliation.item.i6"].exists, "matched lines are not in To review")
        snap(app, "finance-reconciliation")
    }

    /// CPF EZPay submissions (26 Nov 2026): admins and accountants get the list (Payslips, More →
    /// Finance) and a payslip's "CPF statement"; staff and interns see neither.
    func testCpfSubmissionsForAdminsAndAccountantsOnly() {
        var app = launch(["-uiPreviewOpen", "payslips"])
        let entry = app.buttons["payslips.cpfSubmissions"]
        XCTAssertTrue(entry.waitForExistence(timeout: 10))
        entry.tap()
        XCTAssertTrue(app.buttons["cpf.row.cpf5"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["cpf.row.cpfx"].exists, "a file without a period is listed by name")
        XCTAssertTrue(app.staticTexts["May 2026"].exists)
        snap(app, "cpf-submissions")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        let may = app.buttons["payslip.row.p1"]
        XCTAssertTrue(may.waitForExistence(timeout: 5))
        may.tap()
        XCTAssertTrue(app.descendants(matching: .any)["payslip.cpfStatement"].waitForExistence(timeout: 5))
        app.terminate()

        app = launch(["-uiPreviewViewAs", "accountant", "-uiPreviewOpen", "more"])
        XCTAssertTrue(app.buttons["more.row.cpfsubmissions"].waitForExistence(timeout: 10))
        app.terminate()

        for role in ["-uiPreviewStaff", "-uiPreviewIntern"] {
            app = launch([role, "-uiPreviewOpen", "more"])
            XCTAssertTrue(app.buttons["more.row.profile"].waitForExistence(timeout: 10))
            XCTAssertFalse(app.buttons["more.row.cpfsubmissions"].exists, "\(role): no CPF Submissions")
            // Everyone sees their own payslips, interns included (Alfred, 26 Nov 2026).
            let payslips = app.buttons["more.row.payslips"]
            for _ in 0..<4 where !payslips.exists { app.swipeUp() }
            XCTAssertTrue(payslips.exists, "\(role): Payslips in More → Finance")
            app.terminate()
        }
        app = launch(["-uiPreviewStaff", "-uiPreviewOpen", "payslips"])
        let p1 = app.buttons["payslip.row.p1"]
        XCTAssertTrue(p1.waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["payslips.cpfSubmissions"].exists)
        p1.tap()
        XCTAssertTrue(app.navigationBars["Payslip"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.descendants(matching: .any)["payslip.cpfStatement"].exists, "staff: no CPF statement link")
    }

    /// Payslip figures (26 Nov 2026): gross, payback added back, unpaid leave, CPF (staff: employee,
    /// employer, total; interns: none), take-home, on the list rows and the payslip screen.
    func testPayslipShowsPayBreakdown() {
        var app = launch(["-uiPreviewStaff", "-uiPreviewOpen", "payslips"])
        let may = app.buttons["payslip.row.p1"]
        XCTAssertTrue(may.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Payback added back (1 day worked)"].exists)
        XCTAssertTrue(app.staticTexts["No Pay Leave (2 days)"].exists)
        XCTAssertTrue(app.staticTexts["CPF (Employer)"].exists)
        snap(app, "payslips-staff")
        may.tap()
        XCTAssertTrue(app.descendants(matching: .any)["payslip.breakdown"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Take-home pay"].exists)
        XCTAssertTrue(app.staticTexts["Total CPF"].exists)
        snap(app, "payslip-staff-detail")
        app.terminate()

        app = launch(["-uiPreviewIntern", "-uiPreviewOpen", "payslips"])
        XCTAssertTrue(app.buttons["payslip.row.i1"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["MC / No Pay Leave (1.5 days)"].exists)
        XCTAssertTrue(app.staticTexts["CPF: None (interns have no CPF)"].exists)
        XCTAssertFalse(app.staticTexts["CPF (Employee)"].exists)
        snap(app, "payslips-intern")
    }

    /// Trainer Admin Home: the switcher sits under the name, and the search finds trainers and skills.
    func testTrainerHomeSearch() {
        let app = launch(["-uiPreviewViewAs", "trainer"])
        let field = app.textFields["home.trainerSearch.field"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        XCTAssertLessThan(app.buttons["home.viewAs"].frame.minY, field.frame.minY, "switcher above the search, under the name")
        field.tap()
        field.typeText("python")
        XCTAssertTrue(app.descendants(matching: .any)["home.trainerSearch.results"].waitForExistence(timeout: 10))
        snap(app, "trainer-home-search")
    }

    func testTrainerAdminViewAs() {
        let app = launch(["-uiPreviewViewAs", "trainer"])
        XCTAssertTrue(app.staticTexts["home.trainerAdmin.title"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.buttons["home.kpi.aclp"].value as? String, "74")
        XCTAssertTrue(app.buttons["home.kpi.trainers"].exists)
        XCTAssertTrue(app.buttons["home.kpi.nonaclp"].exists)
        XCTAssertTrue(app.buttons["home.trainerAdmin.directory"].exists)
        XCTAssertFalse(app.buttons["home.kpi.pending"].exists, "no admin tiles")
        XCTAssertFalse(app.staticTexts["Quick actions"].exists, "no quick actions")
        XCTAssertTrue(tab(app, "Trainers").exists)
        XCTAssertTrue(tab(app, "SOP").exists, "Trainer Admin view: SOP after Trainers (25 Nov 2026)")
        XCTAssertFalse(tab(app, "Leave").exists)
        XCTAssertFalse(tab(app, "Team").exists)
        snap(app, "trainer-view-home")

        tab(app, "Trainers").tap()
        XCTAssertTrue(app.buttons["trainers.kpi.all"].waitForExistence(timeout: 10))
        snap(app, "trainer-view-directory")

        tab(app, "More").tap()
        let viewAs = app.buttons["more.viewAs"]
        XCTAssertTrue(viewAs.waitForExistence(timeout: 10))
        XCTAssertEqual(viewAs.value as? String, "Trainer Admin")
        XCTAssertTrue(app.buttons["more.row.trainers"].exists, "Trainer Admin view: People → Trainers")
        XCTAssertTrue(app.descendants(matching: .any)["more.row.sop"].exists)
        XCTAssertFalse(app.staticTexts["PROCESSES"].exists)
        XCTAssertFalse(app.buttons["more.row.approvals"].exists)
        snap(app, "trainer-view-more")

        viewAs.tap()
        app.buttons["viewAs.mine"].tap()
        XCTAssertTrue(tab(app, "Team").waitForExistence(timeout: 5))
        XCTAssertTrue(tab(app, "SOP").exists)
        XCTAssertFalse(tab(app, "Leave").exists, "no Leave tab for admins")
        XCTAssertFalse(tab(app, "Trainers").exists)
        XCTAssertTrue(tab(app, "Home").isSelected, "back to Home")
        XCTAssertTrue(app.buttons["home.kpi.pending"].waitForExistence(timeout: 10))

        tab(app, "More").tap()
        XCTAssertTrue(app.buttons["more.row.trainers"].waitForExistence(timeout: 5), "People → Trainers")
        XCTAssertFalse(app.buttons["more.row.clock"].exists, "admins do not clock in (1.20)")
        app.buttons["more.viewAs"].tap()
        app.buttons["viewAs.trainer"].tap()
        XCTAssertTrue(tab(app, "Trainers").waitForExistence(timeout: 5))
        XCTAssertTrue(tab(app, "Trainers").isSelected, "lands on the directory")
    }

    /// My Profile → Appearance: the three choices exist and picking one selects it.
    func testAppearanceCardSwitchesBetweenLightDarkAndSystem() {
        let app = launch(["-uiPreviewScreen", "profile", "-hrms_appearance", "system"])
        let dark = app.buttons["Dark"]
        for _ in 0..<4 where !dark.isHittable { app.swipeUp() }
        XCTAssertTrue(dark.waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Light"].exists)
        XCTAssertTrue(app.buttons["System"].isSelected)
        dark.tap()
        XCTAssertTrue(dark.isSelected)
        snap(app, "ui-appearance-dark")
        app.buttons["Light"].tap()
        XCTAssertTrue(app.buttons["Light"].isSelected)
        snap(app, "ui-appearance-light")
        app.buttons["System"].tap()
        XCTAssertTrue(app.buttons["System"].isSelected)
    }

    /// Calendar (approvers): "Leave shown for" lists active people grouped Staff / Interns with
    /// their leave counts; picking one shows only their leave, the x goes back to everyone.
    func testCalendarPersonFilter() {
        let app = launch(["-uiPreviewOpen", "calendar"])
        let control = app.buttons["calendar.person"]
        XCTAssertTrue(control.waitForExistence(timeout: 10))
        XCTAssertEqual(control.value as? String, "Everyone")
        control.tap()
        let pick = app.buttons["Femina Jasmin (2)"]
        XCTAssertTrue(pick.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Jyoti Chopra"].exists, "an active person without leave is listed")
        XCTAssertFalse(app.buttons["Cheryl Lim (1)"].exists, "a person who has left is not listed")
        XCTAssertTrue(app.staticTexts["Interns"].exists, "the list is grouped Staff / Interns")
        snap(app, "calendar-person-menu")
        pick.tap()
        XCTAssertTrue(app.buttons["calendar.person.clear"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["calendar.person"].value as? String, "Femina Jasmin")
        snap(app, "calendar-person-picked")
        app.buttons["calendar.person.clear"].tap()
        XCTAssertEqual(app.buttons["calendar.person"].value as? String, "Everyone")
    }

    /// Calendar (build 34): category legend; picking a person shows their month totals and
    /// shades their off days (Evan Pang works Mon–Thu and has an Off Day on 11 Nov).
    func testCalendarColoursTimeOffAndMonthTotals() {
        let app = launch(["-uiPreviewOpen", "calendar"])
        XCTAssertTrue(app.buttons["calendar.person"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.otherElements["calendar.monthTotals"].exists, "no totals for Everyone")
        snap(app, "calendar-colours-everyone")
        app.buttons["calendar.person"].tap()
        let evan = app.buttons["Evan Pang (2)"]
        XCTAssertTrue(evan.waitForExistence(timeout: 5), "time off counts in the person list")
        evan.tap()
        XCTAssertTrue(app.otherElements["calendar.monthTotals"].waitForExistence(timeout: 5))
        // Build 58: Payback replaces the Time Off total (time off still counts in the person list).
        XCTAssertFalse(app.otherElements["calendar.total.TIME_OFF"].exists, "no Time Off total since build 58")
        snap(app, "calendar-colours-person")
    }

    /// Home: Trainer Admin tiles; My Profile: the Work Schedule card.
    func testHomeTrainerTilesAndProfileWorkSchedule() {
        // Admin Home: what is waiting by type, no trainer tiles (those are in the Trainer Admin view).
        let app = launch([])
        let leave = app.buttons["home.pending.leave"]
        XCTAssertTrue(leave.waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["home.kpi.trainers"].exists, "no trainer tiles on the admin Home")
        XCTAssertTrue(app.staticTexts["home.name"].exists)
        XCTAssertEqual(leave.value as? String, "1 waiting")
        XCTAssertEqual(app.buttons["home.pending.timeoff"].value as? String, "2 waiting")
        XCTAssertEqual(app.buttons["home.pending.payback"].value as? String, "1 waiting")
        XCTAssertFalse(app.buttons["home.pending.punches"].exists, "no missed punches on Home (23 Nov 2026)")
        let refresh = app.buttons["home.pending.refresh"]
        XCTAssertTrue(refresh.exists, "Refresh on Waiting for approval")
        refresh.tap()
        XCTAssertTrue(app.buttons["home.pending.payback"].waitForExistence(timeout: 5), "section stays after a refresh")
        XCTAssertEqual(app.buttons["home.kpi.pending"].value as? String, "6", "tile = sum of the card")
        snap(app, "home-admin-pending")
        let profile = launch(["-uiPreviewOpen", "profile"])
        XCTAssertTrue(profile.staticTexts["Work Schedule"].waitForExistence(timeout: 10))
        XCTAssertTrue(profile.staticTexts["Mon, Tue, Wed, Thu, Fri"].exists)
        snap(profile, "profile-work-schedule")
    }

    /// Trainer Admin opens on ACLP trainers, A–Z; the ACLP / Non-ACLP / All control and the
    /// three KPI tiles (trainers only, no applicants) set the same choice.
    func testTrainerAclpFilterAndKpiTiles() {
        let app = launch(["-uiPreviewOpen", "trainers"])
        let total = app.buttons["trainers.kpi.all"]
        XCTAssertTrue(total.waitForExistence(timeout: 10))
        XCTAssertEqual(total.value as? String, "4")
        XCTAssertEqual(app.buttons["trainers.kpi.aclp"].value as? String, "3")
        XCTAssertEqual(app.buttons["trainers.kpi.non"].value as? String, "1")
        let control = app.segmentedControls["trainers.aclp"]
        XCTAssertTrue(control.buttons["ACLP 3"].isSelected, "opens on ACLP")
        XCTAssertTrue(app.buttons["trainers.kpi.aclp"].isSelected)
        XCTAssertTrue(app.staticTexts["TAN MEI LING"].exists)
        XCTAssertFalse(app.staticTexts["RAJESH KUMAR S/O MURUGAN"].exists)
        // A–Z by name.
        XCTAssertLessThan(app.staticTexts["ALFRED ANG CHEW HOE (DR)"].frame.minY, app.staticTexts["NURUL HUDA BINTE ISMAIL"].frame.minY)
        XCTAssertLessThan(app.staticTexts["NURUL HUDA BINTE ISMAIL"].frame.minY, app.staticTexts["TAN MEI LING"].frame.minY)
        snap(app, "trainers-aclp")

        control.buttons["Non-ACLP 1"].tap()
        XCTAssertTrue(app.staticTexts["RAJESH KUMAR S/O MURUGAN"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["TAN MEI LING"].exists)
        XCTAssertTrue(app.buttons["trainers.kpi.non"].isSelected)
        snap(app, "trainers-non-aclp")

        total.tap()
        XCTAssertTrue(control.buttons["All 4"].isSelected)
        XCTAssertTrue(app.staticTexts["TAN MEI LING"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["RAJESH KUMAR S/O MURUGAN"].exists)
        snap(app, "trainers-all")
        app.buttons["trainers.kpi.aclp"].tap()
        XCTAssertTrue(control.buttons["ACLP 3"].isSelected)
        XCTAssertFalse(app.staticTexts["RAJESH KUMAR S/O MURUGAN"].exists)
    }

    /// Team (approvers): staff and interns are two lists; Home shows the three KPI tiles.
    func testTeamStaffInternListsAndHomeTiles() {
        let app = launch(["-uiPreviewTab", "3"])
        let control = app.segmentedControls["team.group"]
        XCTAssertTrue(control.waitForExistence(timeout: 10))
        XCTAssertTrue(control.buttons["Staff 6"].isSelected)
        XCTAssertFalse(app.staticTexts["Amanda Halim"].exists)
        snap(app, "team-staff")
        control.buttons["Interns 3"].tap()
        XCTAssertTrue(app.staticTexts["Amanda Halim"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["Jasmine Lee"].exists)
        snap(app, "team-interns")

        tab(app, "Home").tap()
        let staff = app.buttons["home.kpi.staff"]
        XCTAssertTrue(staff.waitForExistence(timeout: 10))
        // Active people only, the same list as Team (no Analytics headcount since 1.20).
        XCTAssertEqual(staff.value as? String, "6")
        XCTAssertEqual(app.buttons["home.kpi.interns"].value as? String, "3")
        // Leave + MC + time off + claims + paybacks (preview feeds), as the "Waiting" card.
        XCTAssertEqual(app.buttons["home.kpi.pending"].value as? String, "6")
        snap(app, "home-kpi")
        app.buttons["home.kpi.interns"].tap()
        XCTAssertTrue(app.segmentedControls["team.group"].buttons["Interns 3"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.segmentedControls["team.group"].buttons["Interns 3"].isSelected)
    }

    /// Team → a person (25 Nov 2026): Leave / MC / No Pay Leave tiles show taken and balance;
    /// clock-in history only for interns (staff do not clock in).
    /// Team → a person: "Month for pay" with a month filter and six cards (Alfred, 26 Nov / 2 Dec 2026).
    func testRecordsMonthForPay() {
        let app = launch(["-uiPreviewTab", "3"])
        let staff = app.staticTexts["Jasmine Lee"]
        XCTAssertTrue(staff.waitForExistence(timeout: 10))
        staff.tap()
        let month = app.staticTexts["records.payMonth.month"]
        XCTAssertTrue(month.waitForExistence(timeout: 10))
        let first = month.label
        XCTAssertTrue(app.otherElements["records.payMonth.Annual Leave"].waitForExistence(timeout: 5)
                      || app.staticTexts["Annual Leave"].exists)
        XCTAssertTrue(app.staticTexts["No Pay Leave"].exists)
        XCTAssertTrue(app.staticTexts["No Pay MC"].exists)
        XCTAssertTrue(app.staticTexts["Payback"].exists)
        // The Probation and CCP card sits above (16 Dec 2026), so the grid's last row is drawn once
        // it scrolls into view.
        if !app.staticTexts["Time Off"].exists { app.swipeUp() }
        XCTAssertTrue(app.staticTexts["Time Off"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Clock In/Out"].exists)
        XCTAssertTrue(app.staticTexts["20 days"].exists)
        XCTAssertTrue(app.staticTexts["7 × 8 mo of internship ÷ 12 = 4 days earned − 2 days used"].exists,
                      "the annual leave card shows how its balance is worked out")
        snap(app, "records-pay-month")
        app.buttons["records.payMonth.previous"].tap()
        XCTAssertNotEqual(app.staticTexts["records.payMonth.month"].label, first)
    }

    /// Probation and CCP (16 Dec 2026). Team: tags on staff rows. Team → person: the card with the
    /// status, Pass / Fail (Fail asks first) and the CCP tick; none for an intern.
    func testProbationAndCcpOnTeamAndRecords() {
        let app = launch(["-uiPreviewTab", "3"])
        let tag = app.staticTexts["team.probation.E0041"]
        XCTAssertTrue(tag.waitForExistence(timeout: 10), "On probation tag on Marcus Wong")
        XCTAssertEqual(tag.label, "On probation")
        XCTAssertEqual(app.staticTexts["team.ccp.E0041"].label, "CCP")
        XCTAssertEqual(app.staticTexts["team.probationEnded.E0048"].label, "Probation ended")
        XCTAssertFalse(app.staticTexts["team.probation.E0014"].exists, "passed: no tag")
        snap(app, "team-probation-tags")

        app.staticTexts["Marcus Wong"].tap()
        let status = app.staticTexts["records.probation.status"]
        XCTAssertTrue(status.waitForExistence(timeout: 10))
        XCTAssertEqual(status.label, "On probation")
        XCTAssertTrue(app.staticTexts["7 Oct 2026"].firstMatch.exists)
        let fail = app.buttons["records.probation.fail"]
        XCTAssertTrue(fail.exists)
        XCTAssertTrue(app.buttons["records.probation.pass"].exists)
        let toggle = app.switches["records.ccp.toggle"]
        XCTAssertTrue(toggle.exists)
        XCTAssertEqual(toggle.value as? String, "1")
        snap(app, "records-probation")

        // Fail asks first, and says what it does.
        fail.tap()
        let alert = app.alerts["Fail probation?"]
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        XCTAssertTrue(alert.staticTexts["This terminates Marcus Wong's account. They can no longer sign in."].exists)
        snap(app, "records-probation-fail-confirm")
        alert.buttons["Cancel"].tap()
        XCTAssertEqual(status.label, "On probation", "Cancel changes nothing")

        // Pass: the card is redrawn from the response, and there is nothing left to decide.
        app.buttons["records.probation.pass"].tap()
        let passed = NSPredicate(format: "label == 'Probation passed'")
        expectation(for: passed, evaluatedWith: status)
        waitForExpectations(timeout: 5)
        XCTAssertFalse(app.buttons["records.probation.pass"].exists)
        XCTAssertFalse(app.buttons["records.probation.fail"].exists)
        snap(app, "records-probation-passed")

        // An intern has no probation and no CCP: no card.
        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.segmentedControls["team.group"].buttons["Interns 3"].tap()
        let intern = app.staticTexts["Amanda Halim"]
        XCTAssertTrue(intern.waitForExistence(timeout: 5))
        intern.tap()
        XCTAssertTrue(app.buttons["records.balance.AL"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["Probation and CCP"].exists)
        XCTAssertFalse(app.switches["records.ccp.toggle"].exists)
    }

    /// My Profile shows Probation and CCP for staff on probation; a director has neither. Apply for
    /// leave warns before submitting and shows the server's notice afterwards.
    func testProbationOnProfileAndApplyLeave() {
        let staff = launch(["-uiPreviewStaff", "-uiPreviewOpen", "profile"])
        let status = staff.staticTexts["profile.probation.status"]
        XCTAssertTrue(status.waitForExistence(timeout: 10))
        XCTAssertEqual(status.label, "On probation")
        XCTAssertTrue(staff.staticTexts["profile.probation.detail"].label.contains("22 days left"))
        staff.swipeUp()
        XCTAssertEqual(staff.staticTexts["profile.ccp.status"].label, "CCP")
        XCTAssertTrue(staff.staticTexts["6 Oct 2027"].exists)
        snap(staff, "profile-probation-ccp")
        staff.terminate()

        let admin = launch(["-uiPreviewOpen", "profile"])
        XCTAssertTrue(admin.staticTexts["Work Schedule"].waitForExistence(timeout: 10))
        XCTAssertFalse(admin.staticTexts["profile.probation.status"].exists, "directors have no probation")
        XCTAssertFalse(admin.staticTexts["profile.ccp.status"].exists)
        admin.terminate()

        let form = launch(["-uiPreviewStaff", "-uiPreviewOpen", "applyleave"])
        let notice = form.staticTexts["applyLeave.probationNotice"]
        XCTAssertTrue(notice.waitForExistence(timeout: 10))
        XCTAssertEqual(notice.label, "You are on probation, so there is no paid leave or paid MC yet. This request will be filed as No Pay Leave.")
        snap(form, "apply-leave-probation")
        let submit = form.buttons["Submit as No Pay Leave"]
        if !submit.isHittable { form.swipeUp() }
        submit.tap()
        let done = form.alerts["Request submitted"]
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        XCTAssertTrue(done.staticTexts["You are on probation, so there is no paid leave or paid MC yet. This request is filed as No Pay Leave."].exists)
        snap(form, "apply-leave-probation-filed")
        form.terminate()

        // Not on probation: no notice.
        let plain = launch(["-uiPreviewOpen", "applyleave"])
        XCTAssertTrue(plain.buttons["Submit request"].waitForExistence(timeout: 10))
        XCTAssertFalse(plain.staticTexts["applyLeave.probationNotice"].exists)
    }

    func testRecordsShowBalancesAndClockOnlyForInterns() {
        let app = launch(["-uiPreviewTab", "3"])
        let staff = app.staticTexts["Jasmine Lee"]
        XCTAssertTrue(staff.waitForExistence(timeout: 10))
        staff.tap()
        let al = app.buttons["records.balance.AL"]
        XCTAssertTrue(al.waitForExistence(timeout: 10))
        XCTAssertTrue(al.label.contains("5 taken"), al.label)
        XCTAssertTrue(al.label.contains("7/12 balance"), al.label)
        XCTAssertTrue(app.buttons["records.balance.MC"].exists)
        XCTAssertTrue(app.buttons["records.balance.NPL"].exists)
        XCTAssertFalse(app.staticTexts["Clock-in history"].exists)
        snap(app, "records-staff")
        // Payback and expense claim history (25 Nov 2026), below leave history.
        app.swipeUp(); app.swipeUp()
        XCTAssertTrue(app.staticTexts["Payback history"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Expense claim history"].exists)
        snap(app, "records-staff-claims")

        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.segmentedControls["team.group"].buttons["Interns 3"].tap()
        let intern = app.staticTexts["Amanda Halim"]
        XCTAssertTrue(intern.waitForExistence(timeout: 5))
        intern.tap()
        XCTAssertTrue(app.buttons["records.balance.AL"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Clock-in history"].waitForExistence(timeout: 5))
        snap(app, "records-intern")
    }

    /// Each role has its own Home (1.20): interns clock in from Home; staff see AL / MC left with
    /// Apply for leave / MC; admins see the workforce tiles and never a clock or apply buttons.
    func testHomeFollowsRole() {
        let intern = launch(["-uiPreviewIntern"])
        XCTAssertTrue(intern.buttons["home.clock.punch"].waitForExistence(timeout: 10))
        XCTAssertTrue(intern.buttons["home.apply.MC"].exists)
        XCTAssertFalse(intern.buttons["home.kpi.staff"].exists)
        snap(intern, "home-intern")
        // Quick actions sit under My Employment and Job Responsibilities (26 Dec 2026): scroll to them.
        let timesheet = intern.buttons["home.action.mytimesheet"]
        for _ in 0..<6 where !timesheet.exists { intern.swipeUp(velocity: .slow) }
        XCTAssertTrue(timesheet.exists)
        intern.terminate()

        let staff = launch(["-uiPreviewStaff"])
        XCTAssertTrue(staff.buttons["home.apply.AL"].waitForExistence(timeout: 10))
        XCTAssertEqual(staff.descendants(matching: .any)["home.balance.mc"].value as? String, "14 days")
        XCTAssertFalse(staff.buttons["home.clock.punch"].exists)
        XCTAssertFalse(staff.buttons["home.action.clock"].exists)
        snap(staff, "home-staff")
        // My Employment, then Job Responsibilities, before Quick actions (26 Dec 2026).
        let duty = staff.staticTexts["Answer learner questions before and after class"]
        for _ in 0..<4 where !duty.exists || !duty.isHittable { staff.swipeUp(velocity: .slow) }
        XCTAssertTrue(duty.isHittable)
        let card = staff.descendants(matching: .any)["employment.card"]
        XCTAssertTrue(card.exists)
        XCTAssertTrue(staff.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'E0007'")).firstMatch.exists)
        XCTAssertLessThan(card.frame.minY, duty.frame.minY)
        XCTAssertLessThan(duty.frame.minY, staff.staticTexts["Quick actions"].frame.minY)
        snap(staff, "home-staff-employment")
        for _ in 0..<5 where !staff.buttons["home.profile"].isHittable { staff.swipeDown() }
        staff.buttons["home.profile"].tap()
        XCTAssertTrue(staff.navigationBars.buttons.firstMatch.waitForExistence(timeout: 5))
        staff.terminate()

        let admin = launch([])
        XCTAssertTrue(admin.buttons["home.kpi.staff"].waitForExistence(timeout: 10))
        XCTAssertTrue(admin.buttons["home.action.approvals"].exists)
        XCTAssertFalse(admin.buttons["home.clock.punch"].exists)
        XCTAssertFalse(admin.buttons["home.apply.MC"].exists)
        XCTAssertFalse(admin.buttons["home.analytics"].exists)
        XCTAssertFalse(admin.descendants(matching: .any)["employment.card"].exists, "not on the admin Home")
        snap(admin, "home-admin")
    }

    /// View As (approvers, 1.20): preview the Staff, Intern and Accountant Homes, then back to Admin.
    func testApproverViewAsPreviewsRoles() {
        let app = launch([])
        let menu = app.buttons["home.viewAs"]
        XCTAssertTrue(menu.waitForExistence(timeout: 10))
        XCTAssertEqual(menu.value as? String, "Admin")
        XCTAssertFalse(app.staticTexts["My balances"].exists, "no balances on the admin Home")

        menu.tap(); app.buttons["viewAs.staff"].tap()
        XCTAssertTrue(app.buttons["home.apply.MC"].waitForExistence(timeout: 10))
        tab(app, "Leave").tap()
        XCTAssertTrue(app.buttons["Apply for Leave"].waitForExistence(timeout: 10), "staff apply for leave")
        tab(app, "Home").tap()
        XCTAssertFalse(app.buttons["home.kpi.pending"].exists)
        XCTAssertFalse(app.buttons["home.clock.punch"].exists)
        XCTAssertTrue(app.staticTexts["home.viewAs.note"].exists)
        snap(app, "viewas-staff")

        app.buttons["home.viewAs"].tap(); app.buttons["viewAs.intern"].tap()
        let punch = app.buttons["home.clock.punch"]
        XCTAssertTrue(punch.waitForExistence(timeout: 10))
        XCTAssertFalse(punch.isEnabled, "no real punch while previewing")
        snap(app, "viewas-intern")
        // Quick actions sit under My Employment and Job Responsibilities (26 Dec 2026): scroll to them.
        let timesheet = app.buttons["home.action.mytimesheet"]
        for _ in 0..<6 where !timesheet.exists { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(timesheet.exists)
        for _ in 0..<6 where !app.buttons["home.viewAs"].isHittable { app.swipeDown(velocity: .slow) }

        app.buttons["home.viewAs"].tap(); app.buttons["viewAs.accountant"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["home.finance.income"].waitForExistence(timeout: 10))
        // Accountant Home: finance only (bank statements, reconciliation), no quick actions.
        let recon = app.descendants(matching: .any)["home.finance.reconciliation"]
        for _ in 0..<6 where !recon.exists { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(recon.exists)
        XCTAssertTrue(app.descendants(matching: .any)["home.finance.statements"].exists)
        XCTAssertFalse(app.staticTexts["Quick actions"].exists, "no quick actions for accountants")
        snap(app, "viewas-accountant")

        XCTAssertFalse(app.buttons["home.apply.MC"].exists, "accountants have no leave or MC")
        XCTAssertFalse(tab(app, "Leave").exists, "no Leave tab for accountants")
        tab(app, "More").tap()
        XCTAssertTrue(app.buttons["more.row.clock"].waitForExistence(timeout: 5), "accountant view clocks in")
        XCTAssertTrue(app.buttons["more.row.mytimesheet"].exists)
        XCTAssertTrue(app.descendants(matching: .any)["more.row.reconciliation"].exists, "accounting links")
        XCTAssertFalse(app.buttons["more.row.timeoff"].exists)
        XCTAssertFalse(app.buttons["more.row.claims"].exists, "web: no Expense Claims in the accountant view")
        XCTAssertFalse(app.buttons["more.row.approvals"].exists)
        app.buttons["more.viewAs"].tap(); app.buttons["viewAs.mine"].tap()
        // Switching View As lands on Home; go back to More.
        XCTAssertTrue(app.buttons["home.kpi.pending"].waitForExistence(timeout: 10))
        tab(app, "More").tap()
        XCTAssertTrue(app.buttons["more.row.approvals"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["more.row.staff"].exists)
        XCTAssertTrue(app.descendants(matching: .any)["more.row.settings"].exists)
        XCTAssertFalse(app.buttons["more.row.clock"].exists)
        XCTAssertFalse(app.buttons["more.apply.MC"].exists, "admins do not apply for MC")
        // Admins have no Leave tab (25 Nov 2026); More → Leave Management is leave management,
        // with no Apply button or own balances.
        XCTAssertFalse(tab(app, "Leave").exists, "no Leave tab for admins")
        app.buttons["more.row.leavemgmt"].tap()
        XCTAssertTrue(app.segmentedControls.firstMatch.waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["Apply for Leave"].exists)
        snap(app, "admin-leave-management")
    }

    /// Home → My Profile → Edit profile shows the form (1.20: it was a blank sheet).
    func testEditProfileSheetShowsTheForm() {
        let app = launch(["-uiPreviewStaff"])
        let profile = app.buttons["home.profile"]
        XCTAssertTrue(profile.waitForExistence(timeout: 10))
        profile.tap()
        let edit = app.buttons["Edit profile"]
        XCTAssertTrue(edit.waitForExistence(timeout: 10))
        edit.tap()
        XCTAssertTrue(app.navigationBars["Edit profile"].waitForExistence(timeout: 5), "edit form, not a blank sheet")
        snap(app, "edit-profile")
    }

    /// Force update: an outdated app is blocked by a screen whose only way on is the App Store.
    func testUpdateRequiredBlocksTheApp() {
        let app = launch(["-uiPreviewUpdateRequired"])
        XCTAssertTrue(app.staticTexts["update.title"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["update.button"].exists)
        snap(app, "update-required")
    }

    func testTrainerRowContactMenu() {
        let app = launch(["-uiPreviewOpen", "trainers"])
        let contact = app.buttons["Contact TAN MEI LING"]
        XCTAssertTrue(contact.waitForExistence(timeout: 10))
        contact.tap()
        XCTAssertTrue(app.buttons["WhatsApp"].waitForExistence(timeout: 5))
        snap(app, "ui-trainers-contact-menu")
    }

    func testApprovalRowOpensReasonSheet() {
        let app = launch(["-uiPreviewOpen", "approvals"])
        let row = app.buttons["Sarah Lim"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        row.tap()
        XCTAssertTrue(app.staticTexts["Family trip"].waitForExistence(timeout: 5), "full reason in the sheet")
        XCTAssertTrue(app.buttons["Approve"].exists)
        snap(app, "ui-approvals-sheet")
    }

    func testTimesheetCollapsesSections() {
        let app = launch(["-uiPreviewOpen", "timesheet"])
        let header = app.buttons["Missing punches"].firstMatch
        XCTAssertTrue(header.waitForExistence(timeout: 10))
        header.tap()
        XCTAssertFalse(app.staticTexts["Missing clock-out"].waitForExistence(timeout: 1))
        snap(app, "ui-timesheet-collapsed")
    }
}
