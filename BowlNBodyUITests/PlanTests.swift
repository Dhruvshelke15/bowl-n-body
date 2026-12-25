import XCTest

@MainActor
final class WeekTests: XCTestCase {
    func testEatSwapAndRestart() {
        let form = Form()
        form.finishNormally()
        form.expect("Your daily targets")
        form.openTab("Today")
        XCTAssertTrue(form.app.buttons["open-0-dinner"].waitForExistence(timeout: 20))
        form.snap("today", in: self)

        // Eating breakfast lowers what is left
        let before = form.label("left-calories")
        form.app.buttons["eaten-0-breakfast"].tap()
        let after = form.label("left-calories")
        XCTAssertNotEqual(before, after)
        XCTAssertFalse(form.app.buttons["swap-0-breakfast"].exists)

        // Swapping dinner changes the dish
        let dinner = form.label("open-0-dinner")
        form.app.buttons["swap-0-dinner"].tap()
        XCTAssertTrue(form.app.buttons["option"].firstMatch.waitForExistence(timeout: 20))
        form.snap("swap", in: self)
        form.app.buttons["option"].firstMatch.tap()
        XCTAssertTrue(form.app.buttons["swap-0-dinner"].waitForExistence(timeout: 10))
        let swapped = form.label("open-0-dinner")
        XCTAssertNotEqual(dinner, swapped)

        // Everything is still there after a restart, and Today opens first
        form.app.terminate()
        form.app.launch()
        XCTAssertTrue(form.app.buttons["open-0-dinner"].waitForExistence(timeout: 20))
        XCTAssertEqual(form.label("left-calories"), after)
        XCTAssertEqual(form.label("open-0-dinner"), swapped)
        XCTAssertTrue(form.app.buttons["eaten-0-breakfast"].isSelected)
        form.openTab("Plan")
        form.expect("Your week")
        form.snap("plan", in: self)
        for day in 0..<7 { XCTAssertTrue(form.any("day-\(day)").exists, "day \(day)") }
        form.app.swipeUp()
        form.snap("plan-lower", in: self)
    }

    func testDaysPassAndANewWeekStarts() {
        let form = Form()
        form.finishNormally()
        form.expect("Your daily targets")
        form.openTab("Plan")
        form.expect("Your week")
        let tomorrow = form.label("open-1-lunch"), later = form.label("open-2-lunch")
        XCTAssertEqual(tomorrow, later)

        form.app.terminate()
        form.app.launchEnvironment["UITEST_DAYS_LATER"] = "1"
        form.app.launch()
        XCTAssertTrue(form.app.buttons["open-1-lunch"].waitForExistence(timeout: 20))
        XCTAssertEqual(form.label("open-1-lunch"), tomorrow)
        XCTAssertFalse(form.app.buttons["open-0-lunch"].exists)

        // The week is over, so a new one starts on its own
        form.app.terminate()
        form.app.launchEnvironment["UITEST_DAYS_LATER"] = "7"
        form.app.launch()
        XCTAssertTrue(form.app.buttons["open-0-lunch"].waitForExistence(timeout: 20))
    }
}

@MainActor
final class MealTests: XCTestCase {
    func testEditMakesANewWeekAndKeepsEatenMeals() {
        let form = Form()
        form.finishNormally()
        form.expect("Your daily targets")
        form.openTab("Today")
        XCTAssertTrue(form.app.buttons["open-0-breakfast"].waitForExistence(timeout: 20))
        form.app.buttons["eaten-0-breakfast"].tap()
        let breakfast = form.label("open-0-breakfast")
        form.tap("Edit answers")
        for _ in 1...5 { form.next() }
        form.app.buttons["Vegan, No meat, fish, eggs, dairy or honey"].tap()
        form.finish()
        form.expect("Your daily targets")
        form.openTab("Today")
        XCTAssertTrue(form.app.buttons["open-0-breakfast"].waitForExistence(timeout: 20))
        XCTAssertEqual(form.label("open-0-breakfast"), breakfast)
        XCTAssertTrue(form.app.buttons["eaten-0-breakfast"].isSelected)

        // The rest of the week has no dairy
        form.openTab("Plan")
        form.expect("Your week")
        form.expectNoWords(["paneer", "greek yogurt", "whey", "milk, skim"])
    }

    func testTooFewRecipesExplainsWhy() {
        let form = Form()
        form.start()
        form.born(year: 1996)
        form.body(kg: "64", goal: "Lose weight", goalKg: "58")
        form.app.buttons["Lightly active, Exercise 1 to 3 days a week"].tap()
        form.next()
        form.app.buttons["Jain, No meat, fish, eggs, honey, roots, onion or garlic"].tap()
        for tool in ["Stove", "Microwave", "Fridge"] { form.tap(tool) }
        form.finish()
        form.expect("Your daily targets")
        form.openTab("Plan")
        form.expect("Not enough recipes yet")
        form.snap("too-few", in: self)
    }

    func testRecipeServingsAndTimer() {
        let form = Form()
        form.finishNormally()
        form.expect("Your daily targets")
        form.openTab("Today")
        XCTAssertTrue(form.app.buttons["open-0-lunch"].waitForExistence(timeout: 20))
        form.app.buttons["open-0-lunch"].tap()
        form.expect("Ingredients")
        form.snap("recipe", in: self)
        let first = form.app.staticTexts["ingredient"].firstMatch
        let before = first.label
        form.app.buttons["servings-Increment"].firstMatch.tap()
        XCTAssertNotEqual(first.label, before)

        let start = form.app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Start '")).firstMatch
        XCTAssertTrue(start.exists)
        start.tap()
        let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Allow"]
        if allow.waitForExistence(timeout: 5) { allow.tap() }
        XCTAssertTrue(form.app.buttons["Stop timer"].waitForExistence(timeout: 10))
        form.snap("timer", in: self)
        form.tap("Stop timer")
        XCTAssertTrue(start.waitForExistence(timeout: 5))
    }
}
