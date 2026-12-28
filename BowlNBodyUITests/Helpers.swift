import XCTest

// Drives the form. Each test gets its own empty store
@MainActor
struct Form {
    let app = XCUIApplication()

    init() {
        app.launchEnvironment["UITEST_STORE"] = UUID().uuidString
    }

    func tap(_ label: String) { app.buttons[label].firstMatch.tap() }
    func next() { tap("Next") }
    func finish() { tap("Finish") }

    func type(_ text: String, into label: String) {
        let field = app.textFields[label]
        field.tap()
        field.typeText(text)
    }

    // Opens the app and answers the health page
    func start(yes: [String] = []) {
        app.launch()
        next()
        let ids = ["eating_disorder_history", "pregnant", "breastfeeding", "diabetes_medication",
                   "kidney_disease", "heart_disease", "blood_thinner"]
        for id in ids { app.buttons["\(id)-\(yes.contains(id) ? "yes" : "no")"].tap() }
        next()
    }

    func born(year: Int) {
        type("15", into: "Day")
        app.buttons["month"].tap()
        tap("January")
        type(String(year), into: "Year")
        next()
    }

    // Female, 160 cm
    func body(kg: String, goal: String, goalKg: String? = nil) {
        tap("Female")
        tap("cm")
        type("160", into: "Height, cm")
        tap("kg")
        type(kg, into: "Weight now, kg")
        tap(goal)
        if let goalKg { type(goalKg, into: "Goal weight, kg") }
        next()
    }

    func activityAndFood() {
        app.buttons["Lightly active, Exercise 1 to 3 days a week"].tap()
        next()
        app.buttons["Vegetarian, No meat, fish or eggs"].tap()
        finish()
    }

    // A tap can get lost when the Mac is busy, so try once more
    func openTab(_ name: String) {
        let tab = app.tabBars.buttons[name]
        tab.tap()
        let opened = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isSelected == true"), object: tab)
        if XCTWaiter().wait(for: [opened], timeout: 5) != .completed { tab.tap() }
    }

    // Starts the app again three weeks later with these weights, the last one for that day
    func reopen(weights: [Double]) {
        app.terminate()
        app.launchEnvironment["UITEST_DAYS_LATER"] = "21"
        app.launchEnvironment["UITEST_WEIGHTS"] = weights.map { String(format: "%.2f", $0) }.joined(separator: ",")
        app.launch()
    }

    @discardableResult
    func scrollTo(_ label: String) -> XCUIElement {
        let button = app.buttons[label].firstMatch
        for _ in 0..<8 where !(button.exists && button.isHittable && button.frame.maxY < app.tabBars.firstMatch.frame.minY) {
            app.swipeUp(velocity: .slow)
        }
        return button
    }

    func any(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }

    func label(_ id: String) -> String { any(id).label }

    func finishNormally(yes: [String] = []) {
        start(yes: yes)
        born(year: 1996)
        body(kg: "64", goal: "Lose weight", goalKg: "58")
        activityAndFood()
    }

    func expect(_ text: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(app.staticTexts[text].waitForExistence(timeout: 10), "Missing: \(text)", file: file, line: line)
    }

    func expectNoTargets(file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertFalse(app.descendants(matching: .any)["calories"].exists, file: file, line: line)
        expectNoWords(["calorie", "protein", "carbs", "fiber"], file: file, line: line)
    }

    func expectNoWords(_ words: [String], file: StaticString = #filePath, line: UInt = #line) {
        let labels = (app.staticTexts.allElementsBoundByIndex + app.buttons.allElementsBoundByIndex).map(\.label)
        for label in labels {
            for word in words where label.localizedCaseInsensitiveContains(word) {
                XCTFail("Found \(word) in: \(label)", file: file, line: line)
            }
        }
    }

    func snap(_ name: String, in test: XCTestCase) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        test.add(shot)
    }
}
