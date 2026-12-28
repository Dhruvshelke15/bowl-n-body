import XCTest

// One class per look, so Xcode can run them side by side

@MainActor
final class LightAccessibilityTests: XCTestCase {
    func testForm() throws { try auditForm("light") }
}

@MainActor
final class LightPlanAccessibilityTests: XCTestCase {
    func testPlan() throws { try auditPlan("light") }
}

@MainActor
final class LightGroceryAccessibilityTests: XCTestCase {
    func testGrocery() throws { try auditGrocery("light") }
}

@MainActor
final class LightProgressAccessibilityTests: XCTestCase {
    func testProgress() throws { try auditProgress("light") }
}

@MainActor
final class DarkAccessibilityTests: XCTestCase {
    func testForm() throws { try auditForm("dark") }
}

@MainActor
final class DarkPlanAccessibilityTests: XCTestCase {
    func testPlan() throws { try auditPlan("dark") }
}

@MainActor
final class DarkGroceryAccessibilityTests: XCTestCase {
    func testGrocery() throws { try auditGrocery("dark") }
}

@MainActor
final class DarkProgressAccessibilityTests: XCTestCase {
    func testProgress() throws { try auditProgress("dark") }
}

@MainActor
final class LargeTextAccessibilityTests: XCTestCase {
    func testForm() throws { try auditForm("large") }
}

@MainActor
final class LargeTextPlanAccessibilityTests: XCTestCase {
    func testPlan() throws { try auditPlan("large") }
}

@MainActor
final class LargeTextGroceryAccessibilityTests: XCTestCase {
    func testGrocery() throws { try auditGrocery("large") }
}

@MainActor
final class LargeTextProgressAccessibilityTests: XCTestCase {
    func testProgress() throws { try auditProgress("large") }
}

@MainActor
private struct Auditor {
    let form = Form()
    let look: String
    let test: XCTestCase

    init(_ look: String, _ test: XCTestCase) {
        self.look = look
        self.test = test
        if look == "dark" { form.app.launchEnvironment["UITEST_DARK"] = "1" }
        if look == "large" {
            form.app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"]
        }
    }

    // Text under the see through bars is skipped, then checked again after scrolling
    func check(_ page: String) throws {
        try run(page, .all)
        if form.app.tabBars.firstMatch.isHittable {
            form.app.swipeUp(velocity: .slow)
            Thread.sleep(forTimeInterval: 1.5)
            // Contrast only. Other checks resize the text, which moves the page while colors are measured
            try run("\(page)-scrolled", .contrast)
            form.app.swipeDown()
        }
    }

    // For a chat sheet. Colors are measured alone, because the other checks move the page
    func checkStill(_ page: String) throws {
        try run(page, .all.subtracting(.contrast))
        try run("\(page)-colors", .contrast)
    }

    private func run(_ page: String, _ types: XCUIAccessibilityAuditType) throws {
        form.snap("\(look)-\(page)", in: test)
        let bar = form.app.tabBars.firstMatch
        let barTop = bar.exists && bar.isHittable ? bar.frame.minY : nil
        // iOS caps the text size of toolbar buttons itself
        let toolbar = ["Edit answers", "Help", "Done", "Cancel", "Today", "Plan", "Grocery", "Progress", "Targets", "Back", "Settings", "Assistant"]
        func audit(_ handler: @escaping (XCUIAccessibilityAuditIssue) throws -> Bool) throws {
            do {
                try form.app.performAccessibilityAudit(for: types, handler)
            } catch let error as NSError where error.domain == "com.apple.xcode.xctest.accessibilityAudit" && error.code == -56 {
                // The audit tool can hang at some scroll positions. Move a little and try once more
                form.app.scrollViews.firstMatch.swipeDown(velocity: .slow)
                Thread.sleep(forTimeInterval: 1.5)
                try form.app.performAccessibilityAudit(for: types, handler)
            }
        }
        try audit { issue in
            let label = issue.element?.label ?? "none"
            if issue.auditType == .dynamicType, toolbar.contains(label) { return true }
            if let barTop {
                guard let frame = issue.element?.frame else { return issue.auditType != .contrast }
                // Scrolled text also fades just below the top bar
                if frame.minY < (types == .contrast ? 145 : 120) || frame.maxY > barTop - 45 { return true }
            }
            // Under the top bar of a sheet, or behind the box at the bottom of the chat
            let send = form.app.buttons["Send"]
            let bottom = send.exists ? send.frame.minY - 12 : form.app.frame.maxY
            if types == .contrast, let frame = issue.element?.frame, issue.element?.label != "Send",
               frame.minY < 145 || frame.maxY > bottom { return true }
            print("AUDIT \(look) \(page): \(issue.compactDescription) | \(label) | \(issue.element?.frame ?? .zero)")
            return false
        }
    }
}

extension XCTestCase {
    @MainActor
    fileprivate func auditForm(_ look: String) throws {
        continueAfterFailure = true
        let audit = Auditor(look, self)
        let form = audit.form
        form.app.launch()
        try audit.check("welcome")
        form.next()
        try audit.check("health")
        form.app.terminate()
        form.start(yes: ["kidney_disease"])
        form.born(year: 1996)
        try audit.check("body")
        form.body(kg: "64", goal: "Lose weight", goalKg: "58")
        try audit.check("activity")
        form.app.buttons["Lightly active, Exercise 1 to 3 days a week"].tap()
        form.next()
        try audit.check("food")
        form.app.buttons["Vegetarian, No meat, fish or eggs"].tap()
        form.finish()
        form.expect("Check with your doctor first")
        try audit.check("gate")
    }

    @MainActor
    fileprivate func auditPlan(_ look: String) throws {
        continueAfterFailure = true
        let audit = Auditor(look, self)
        let form = audit.form
        form.finishNormally()
        form.expect("Your daily targets")
        try audit.check("result")
        form.tap("Help")
        form.expect("Stop and see a doctor if you notice")
        try audit.check("help")
        form.tap("Done")
        form.tap("Settings")
        form.expect("Your data")
        try audit.check("settings")
        form.tap("How this works and sources")
        form.expect("Calories your body uses")
        try audit.check("sources")
        form.app.buttons["BackButton"].firstMatch.tap()
        form.tap("Done")
        form.openTab("Plan")
        form.expect("Your week")
        try audit.check("plan")
        form.openTab("Today")
        XCTAssertTrue(form.app.buttons["open-0-dinner"].waitForExistence(timeout: 10))
        try audit.check("today")
        form.app.buttons["swap-0-dinner"].tap()
        XCTAssertTrue(form.any("option").waitForExistence(timeout: 10))
        try audit.check("swap")
        form.tap("Cancel")
        form.tap("Ask the assistant")
        form.expect("Meet the assistant")
        try audit.check("assistant-notice")
        form.scrollTo("Agree and start").tap()
        form.tap("Swap today's dinner")
        XCTAssertTrue(form.any("offer-new").waitForExistence(timeout: 20))
        try audit.checkStill("assistant")
        form.tap("Done")
        form.app.buttons["open-0-dinner"].tap()
        form.expect("Ingredients")
        try audit.check("recipe")
    }

    @MainActor
    fileprivate func auditGrocery(_ look: String) throws {
        continueAfterFailure = true
        let audit = Auditor(look, self)
        let form = audit.form
        form.finishNormally()
        form.expect("Your daily targets")
        form.openTab("Grocery")
        form.expect("Grocery list")
        try audit.check("grocery")
        form.app.buttons["edit-oil"].tap()
        form.expect("Cooking oil")
        try audit.check("price")
    }

    @MainActor
    fileprivate func auditProgress(_ look: String) throws {
        continueAfterFailure = true
        let audit = Auditor(look, self)
        let form = audit.form
        form.finishNormally()
        form.expect("Your daily targets")
        form.reopen(weights: ProgressTests.fastLoss)
        form.openTab("Progress")
        form.expect("You are losing weight fast")
        try audit.check("progress")
        form.tap("Not now")
        form.app.swipeUp()
        form.snap("\(look)-progress-chart", in: self)
        form.scrollTo("Log weight").tap()
        form.expect("Log your weight")
        try audit.check("log")
        form.tap("Cancel")
        form.scrollTo("All weights").tap()
        XCTAssertTrue(form.app.navigationBars.buttons.firstMatch.waitForExistence(timeout: 5))
        try audit.check("weights")
    }
}
