import XCTest

@MainActor
final class ResultTests: XCTestCase {
    func testMetricRunShowsAllMacros() {
        let form = Form()
        form.finishNormally()
        form.expect("Your daily targets")
        for id in ["calories", "protein", "carbs", "fiber"] {
            XCTAssertTrue(form.app.descendants(matching: .any)[id].exists, id)
        }
        form.snap("result", in: self)
        form.tap("Details and sources")
        XCTAssertTrue(form.app.descendants(matching: .any)["fat"].waitForExistence(timeout: 10))
        form.snap("details", in: self)
    }

    func testPoundsAndFeetMatchMetric() {
        let form = Form()
        form.start()
        form.born(year: 1996)
        form.tap("Female")
        form.tap("ft and in")
        form.type("5", into: "Height, feet")
        form.type("3", into: "Height, inches")
        form.tap("lb")
        form.type("141", into: "Weight now, lb")
        form.tap("Lose weight")
        form.type("128", into: "Goal weight, lb")
        form.snap("body", in: self)
        form.next()
        form.activityAndFood()
        form.expect("Your daily targets")
        // 58.06 kg goal at 1.4 g per kg
        XCTAssertTrue(form.app.descendants(matching: .any)["protein"].label.contains("81 g"))
    }

    func testEditKeepsAnswersAndDoctorYes() {
        let form = Form()
        form.finishNormally(yes: ["kidney_disease"])
        form.tap("My doctor agreed to a diet change")
        form.expect("Your daily targets")
        let before = form.app.descendants(matching: .any)["calories"].label
        form.tap("Edit answers")
        for page in ["edit-welcome", "edit-health", "edit-birth", "edit-body", "edit-activity"] {
            form.snap(page, in: self)
            form.next()
        }
        form.snap("edit-food", in: self)
        form.finish()
        form.expect("Your daily targets")
        XCTAssertEqual(form.app.descendants(matching: .any)["calories"].label, before)

        // A new condition needs a new yes
        form.tap("Edit answers")
        form.next()
        form.app.buttons["heart_disease-yes"].tap()
        for _ in 1...4 { form.next() }
        form.finish()
        form.expect("Check with your doctor first")
    }

    func testBadInputStaysOnThePage() {
        let form = Form()
        form.app.launch()
        form.next()
        form.next()
        XCTAssertTrue(form.app.staticTexts["Answer every question to go on."].waitForExistence(timeout: 5))
        form.snap("health-problem", in: self)
        form.app.terminate()
        form.start()
        form.born(year: 1996)
        form.body(kg: "64", goal: "Lose weight", goalKg: "70")
        XCTAssertTrue(form.app.staticTexts["To lose weight, the goal must be under your weight now."].exists)
    }
}
