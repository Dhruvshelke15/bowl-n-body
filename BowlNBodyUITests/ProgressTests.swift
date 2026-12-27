import XCTest

@MainActor
final class ProgressTests: XCTestCase {
    // 1.4 kg a week, ending at 64
    static let fastLoss = (0...28).reversed().map { 64 + 0.2 * Double($0) }

    private func open(_ form: Form) {
        form.finishNormally()
        form.expect("Your daily targets")
    }

    private func logWeight(_ kg: String, _ form: Form) {
        form.scrollTo("Log weight").tap()
        form.type(kg, into: "Weight, kg")
        form.tap("Save")
    }

    func testAcceptedSuggestionChangesTargetsAndSurvivesEdits() {
        let form = Form()
        open(form)
        let before = form.label("calories")
        form.reopen(weights: Self.fastLoss)
        form.openTab("Targets")
        form.expect("Your daily targets")
        // Weigh ins alone change nothing
        XCTAssertEqual(form.label("calories"), before)
        form.openTab("Progress")
        form.expect("You are losing weight fast")
        form.snap("progress", in: self)
        form.tap("Add 150 calories a day")
        XCTAssertTrue(form.app.staticTexts["You are losing weight fast"].waitForNonExistence(timeout: 10))
        form.openTab("Targets")
        form.expect("Your daily targets")
        let after = form.label("calories")
        XCTAssertNotEqual(after, before)

        // Going through the form without new numbers keeps the change
        form.tap("Edit answers")
        for _ in 0..<5 where form.app.buttons["Next"].waitForExistence(timeout: 3) { form.next() }
        form.finish()
        form.expect("Your daily targets")
        XCTAssertEqual(form.label("calories"), after)
    }

    func testNotNowHidesTheSuggestion() {
        let form = Form()
        open(form)
        form.reopen(weights: Array(repeating: 64, count: 30))
        form.openTab("Progress")
        form.expect("Your average has been steady for 3 weeks")
        // Already at the lowest safe number, so there is no cut to tap
        XCTAssertFalse(form.app.buttons["Take off 100 calories a day"].exists)
        form.tap("Not now")
        XCTAssertTrue(form.app.staticTexts["Your average has been steady for 3 weeks"].waitForNonExistence(timeout: 5))
    }

    func testTooLightStopsTheTargets() {
        let form = Form()
        open(form)
        form.reopen(weights: Array(repeating: 46, count: 7))
        form.expect("Losing weight is not a safe goal here")
        form.expectNoTargets()
    }

    func testLoggingWeightMovesTheAverage() {
        let form = Form()
        open(form)
        form.openTab("Progress")
        form.expect("Your progress")
        let first = form.label("average")
        logWeight("5", form)
        form.expect("Check your weight.")
        form.tap("Cancel")
        // A likely typing mistake is questioned first
        logWeight("46", form)
        form.expect("This is far from your average. Is it right?")
        form.app.terminate()
        form.app.launch()
        form.openTab("Progress")
        form.expect("Your progress")
        XCTAssertEqual(form.label("average"), first)
        logWeight("63", form)
        XCTAssertTrue(form.app.buttons["Save"].waitForNonExistence(timeout: 5))
        XCTAssertNotEqual(form.label("average"), first)
    }

    func testChecklistIsSavedForTheDay() {
        let form = Form()
        open(form)
        form.openTab("Today")
        form.scrollTo("Hit your protein").tap()
        form.snap("today-checklist", in: self)
        XCTAssertTrue(form.app.buttons["check-protein"].isSelected)
        form.app.terminate()
        form.app.launch()
        form.openTab("Today")
        form.scrollTo("Hit your protein")
        XCTAssertTrue(form.app.buttons["check-protein"].isSelected)
        form.app.terminate()
        form.app.launchEnvironment["UITEST_DAYS_LATER"] = "1"
        form.app.launch()
        form.openTab("Today")
        form.scrollTo("Hit your protein")
        XCTAssertFalse(form.app.buttons["check-protein"].isSelected)
    }

    func testAddAndDeletePhoto() {
        let form = Form()
        open(form)
        form.openTab("Progress")
        form.scrollTo("Choose a photo").tap()
        let sample = form.app.images.matching(NSPredicate(format: "label BEGINSWITH 'Photo'")).firstMatch
        XCTAssertTrue(sample.waitForExistence(timeout: 30))
        // The picker runs outside the app, so its photos only take taps by position
        sample.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        let added = form.app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Photo from'")).firstMatch
        XCTAssertTrue(added.waitForExistence(timeout: 20))
        form.snap("progress-photo", in: self)
        added.tap()
        form.tap("Delete photo")
        form.expect("Delete this photo?")
        // The page button with the same name is behind the dialog
        form.app.buttons.matching(identifier: "Delete photo").allElementsBoundByIndex.first { $0.isHittable }?.tap()
        XCTAssertTrue(form.app.buttons["Choose a photo"].waitForExistence(timeout: 10))
        XCTAssertFalse(added.exists)
    }
}
