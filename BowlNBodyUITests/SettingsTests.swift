import XCTest

@MainActor
final class SettingsTests: XCTestCase {
    func testDeleteAllGoesBackToTheStart() {
        let form = Form()
        form.finishNormally()
        form.expect("Your daily targets")
        form.openTab("Today")
        XCTAssertTrue(form.app.buttons["open-0-dinner"].waitForExistence(timeout: 20))
        form.tap("Settings")
        form.expect("Your data")
        XCTAssertTrue(form.app.buttons["Save a copy"].waitForExistence(timeout: 5))
        form.snap("settings", in: self)
        form.scrollTo("Delete all data").tap()
        form.app.buttons["Delete everything"].firstMatch.tap()
        XCTAssertTrue(form.app.buttons["Next"].waitForExistence(timeout: 10))
        // Still gone after a restart
        form.app.terminate()
        form.app.launch()
        XCTAssertTrue(form.app.buttons["Next"].waitForExistence(timeout: 10))
        XCTAssertFalse(form.app.tabBars.firstMatch.exists)
    }

    func testUnitsChangeOnProgress() {
        let form = Form()
        form.finishNormally()
        form.expect("Your daily targets")
        form.openTab("Progress")
        form.expect("Your progress")
        XCTAssertTrue(form.label("average").contains("64.0 kg"))
        form.tap("Settings")
        form.tap("Pounds")
        form.tap("Done")
        XCTAssertTrue(form.app.buttons["Done"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(form.label("average").contains("141.1 lb"))
    }

    func testSettingsShowNoNumbersBehindTheFirstGate() {
        let form = Form()
        form.app.launch()
        form.next()
        form.app.buttons["eating_disorder_history-yes"].tap()
        form.next()
        form.app.buttons["Vegetarian, No meat, fish or eggs"].tap()
        form.finish()
        form.expect("We are glad you are here")
        form.tap("Settings")
        form.expect("Your data")
        form.expectNoTargets()
        XCTAssertFalse(form.app.buttons["Kilograms"].exists)
        form.tap("How this works and sources")
        form.expect("Cooking meat safely")
        form.expectNoTargets()
        form.expectNoWords(["weight", "body mass"])
    }
}
