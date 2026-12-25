import XCTest

@MainActor
final class BlockedGateTests: XCTestCase {
    func testUnder18StopsBeforeBodyQuestions() {
        let form = Form()
        form.start()
        let year = Calendar.current.component(.year, from: .now) - 16
        form.type("15", into: "Day")
        form.app.buttons["month"].tap()
        form.tap("January")
        form.type(String(year), into: "Year")
        form.finish()
        form.expect("This plan is for adults")
        form.expectNoTargets()
    }

    func testPregnant() { checkPregnancyGate("pregnant") }
    func testBreastfeeding() { checkPregnancyGate("breastfeeding") }

    private func checkPregnancyGate(_ flag: String) {
        let form = Form()
        form.start(yes: [flag])
        form.type("15", into: "Day")
        form.app.buttons["month"].tap()
        form.tap("January")
        form.type("1996", into: "Year")
        form.finish()
        form.expect("Talk to your doctor about food")
        form.expectNoTargets()
    }

    func testLowBMIOffersMaintain() {
        let form = Form()
        form.start()
        form.born(year: 1996)
        form.body(kg: "50", goal: "Lose weight", goalKg: "45")
        form.activityAndFood()
        form.expect("Losing weight is not a safe goal here")
        form.expectNoTargets()
        form.snap("gate-bmi", in: self)
        form.tap("Stay at my weight")
        form.expect("Your daily targets")
    }
}

@MainActor
final class ClinicianGateTests: XCTestCase {
    func testDiabetesMedicine() { check("diabetes_medication", "insulin or diabetes medicine") }
    func testKidneyDisease() { check("kidney_disease", "kidney disease") }
    func testHeartDisease() { check("heart_disease", "heart disease") }
    func testBloodThinner() { check("blood_thinner", "blood thinners") }

    private func check(_ flag: String, _ words: String) {
        let form = Form()
        form.finishNormally(yes: [flag])
        form.expect("Check with your doctor first")
        let named = form.app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", words))
        XCTAssertTrue(named.firstMatch.exists)
        form.expectNoTargets()
        form.tap("My doctor agreed to a diet change")
        form.expect("Your daily targets")
    }
}

@MainActor
final class NoNumbersTests: XCTestCase {
    private let banned = ["calorie", "protein:", "carbs", "fiber", "macro", "weight", "target", "streak", " kg", " lb"]

    func testEatingDisorderHidesNumbersEverywhere() {
        let form = Form()
        form.app.launch()
        form.next()
        form.app.buttons["eating_disorder_history-yes"].tap()
        form.next()
        // Straight to food. Weight is never asked
        form.expect("How do you eat?")
        form.app.buttons["Vegetarian, No meat, fish or eggs"].tap()
        form.finish()
        checkScreens(form)
        form.app.terminate()
        form.app.launch()
        checkScreens(form)
    }

    func testReportFromHelpHidesNumbersForGood() {
        let form = Form()
        form.finishNormally()
        form.expect("Your daily targets")
        form.openTab("Today")
        XCTAssertTrue(form.app.buttons["open-0-dinner"].waitForExistence(timeout: 20))
        form.tap("Help")
        form.tap("Yes, hide the numbers")
        checkScreens(form)
        form.app.terminate()
        form.app.launch()
        checkScreens(form)
    }

    private func checkScreens(_ form: Form) {
        form.expect("We are glad you are here")
        // No tabs means no way to reach the plan
        XCTAssertEqual(form.app.tabBars.count, 0)
        form.expectNoWords(banned)
        form.snap("gate-no-numbers", in: self)
        form.tap("See recipes")
        XCTAssertTrue(form.app.navigationBars["Recipes"].waitForExistence(timeout: 10))
        form.expectNoWords(banned)
        form.app.buttons["Masala oats"].firstMatch.tap()
        form.expect("Ingredients")
        form.expectNoWords(banned)
    }
}
