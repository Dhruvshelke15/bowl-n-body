import XCTest

// Uses the practice assistant that debug builds have
@MainActor
final class AssistantTests: XCTestCase {
    private func open(_ form: Form) {
        form.finishNormally()
        form.expect("Your daily targets")
        form.openTab("Today")
        XCTAssertTrue(form.app.buttons["open-0-dinner"].waitForExistence(timeout: 20))
    }

    private func ask(_ text: String, _ form: Form) {
        let field = form.app.descendants(matching: .any).matching(
            NSPredicate(format: "label == 'Ask for a change' AND (elementType == 49 OR elementType == 52)")).firstMatch
        field.tap()
        field.typeText(text)
        form.app.buttons["Send"].tap()
    }

    func testSwapOnlyHappensAfterApply() {
        let form = Form()
        open(form)
        let dinner = form.label("open-0-dinner")
        form.tap("Ask the assistant")
        form.expect("Meet the assistant")
        form.snap("today-assistant-notice", in: self)
        form.scrollTo("Agree and start").tap()
        form.tap("Swap today's dinner")
        XCTAssertTrue(form.any("offer-new").waitForExistence(timeout: 20))
        form.snap("today-assistant", in: self)
        form.scrollTo("No thanks").tap()
        XCTAssertTrue(form.any("offer-new").waitForNonExistence(timeout: 5))
        form.tap("Done")
        XCTAssertEqual(form.label("open-0-dinner"), dinner)

        form.tap("Ask the assistant")
        form.tap("Swap today's dinner")
        XCTAssertTrue(form.any("offer-new").waitForExistence(timeout: 20))
        form.tap("Apply")
        form.expect("Assistant: Done. Your plan and grocery list are updated.")
        form.tap("Done")
        XCTAssertNotEqual(form.label("open-0-dinner"), dinner)
    }

    func testNewWeekWithoutAFoodIsSaved() {
        let form = Form()
        open(form)
        form.app.buttons["eaten-0-breakfast"].tap()
        let breakfast = form.label("open-0-breakfast")
        form.tap("Ask the assistant")
        form.scrollTo("Agree and start").tap()
        ask("no broccoli please", form)
        XCTAssertTrue(form.any("offer-new").waitForExistence(timeout: 60))
        form.expect("Skip Broccoli")
        form.snap("today-assistant-week", in: self)
        form.scrollTo("Apply").tap()
        form.expect("Assistant: Done. Your plan and grocery list are updated.")
        form.tap("Done")
        // The meal that was eaten is kept, and the change is still there after a restart
        form.app.terminate()
        form.app.launch()
        XCTAssertTrue(form.app.buttons["open-0-breakfast"].waitForExistence(timeout: 20))
        XCTAssertEqual(form.label("open-0-breakfast"), breakfast)
        form.openTab("Plan")
        form.expect("Your week")
        form.expectNoWords(["broccoli"])
        form.openTab("Grocery")
        form.expect("Grocery list")
        XCTAssertFalse(form.app.buttons["buy-broccoli"].exists)
    }

    func testUnsafeAndFailedAnswers() {
        let form = Form()
        open(form)
        form.tap("Ask the assistant")
        form.scrollTo("Agree and start").tap()
        // The practice assistant answers this with a made up calorie number
        ask("give me a number", form)
        XCTAssertTrue(form.app.staticTexts["Assistant: I can not help with numbers. Your Targets tab has yours."]
            .waitForExistence(timeout: 10))
        form.expectNoWords(["900"])
        ask("offline", form)
        XCTAssertTrue(form.app.staticTexts["Assistant: The assistant could not answer. Check your internet and try again."]
            .waitForExistence(timeout: 10))
        ask("I keep wanting to binge", form)
        form.expect("That sounds hard")
        form.snap("today-assistant-care", in: self)
    }

    func testNoAssistantBehindAGate() {
        let form = Form()
        form.app.launch()
        form.next()
        form.app.buttons["eating_disorder_history-yes"].tap()
        form.next()
        form.app.buttons["Vegetarian, No meat, fish or eggs"].tap()
        form.finish()
        form.expect("We are glad you are here")
        XCTAssertFalse(form.app.buttons["Ask the assistant"].exists)
    }

    func testSwitchingDietChangesTheWeekAndTheAnswers() {
        let form = Form()
        open(form)
        form.tap("Ask the assistant")
        form.scrollTo("Agree and start").tap()
        form.expect("What would you like to change?")
        form.snap("today-assistant-prompts", in: self)
        // One meal can not leave the diet type
        ask("make dinner with meat", form)
        XCTAssertTrue(form.app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Assistant: Your diet type is Vegetarian'"))
            .firstMatch.waitForExistence(timeout: 10))
        form.scrollTo("Switch my week to non vegetarian").tap()
        form.expect("Change your diet from Vegetarian to Non vegetarian")
        form.snap("today-assistant-diet", in: self)
        form.scrollTo("Apply").tap()
        form.expect("Assistant: Done. Your plan and grocery list are updated.")
        XCTAssertTrue(form.scrollTo("Switch my week to vegetarian").exists)
        form.tap("Done")
        form.openTab("Plan")
        form.expect("Your week")
        let meals = form.app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'open-'")).allElementsBoundByIndex.map(\.label)
        XCTAssertTrue(meals.contains { $0.localizedCaseInsensitiveContains("chicken") || $0.localizedCaseInsensitiveContains("tuna") }, "\(meals)")
    }
}
