import XCTest

@MainActor
final class GroceryTests: XCTestCase {
    private func open(_ form: Form) {
        form.finishNormally()
        form.expect("Your daily targets")
        form.openTab("Grocery")
        form.expect("Grocery list")
    }

    private func clearAndType(_ text: String, into label: String, _ form: Form) {
        let field = form.app.textFields[label]
        // The right edge puts the cursor at the end
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 8) + text)
    }

    func testEditedPriceChangesTheTotal() {
        let form = Form()
        open(form)
        form.snap("grocery", in: self)
        let store = form.label("total-store"), used = form.label("total-used")
        form.app.buttons["edit-oil"].tap()
        clearAndType("0", into: "Price for one pack, USD", form)
        form.tap("Save")
        XCTAssertTrue(form.app.staticTexts["Check the price."].exists)
        clearAndType("40", into: "Price for one pack, USD", form)
        form.snap("grocery-edit", in: self)
        form.tap("Save")
        XCTAssertTrue(form.app.buttons["Save"].waitForNonExistence(timeout: 5))
        XCTAssertNotEqual(form.label("total-store"), store)
        XCTAssertNotEqual(form.label("total-used"), used)

        // The new price is still there after a restart, and can be undone
        let edited = form.label("total-store")
        form.app.terminate()
        form.app.launch()
        form.openTab("Grocery")
        form.expect("Grocery list")
        XCTAssertEqual(form.label("total-store"), edited)
        form.app.buttons["edit-oil"].tap()
        form.tap("Use the original price")
        XCTAssertTrue(form.app.buttons["Save"].waitForNonExistence(timeout: 5))
        XCTAssertEqual(form.label("total-store"), store)
    }

    func testBuyingAndCarryingOver() {
        let form = Form()
        open(form)
        let store = form.label("total-store"), left = form.label("total-left")
        form.app.buttons["buy-oil"].tap()
        XCTAssertTrue(form.app.buttons["buy-oil"].isSelected)
        XCTAssertEqual(form.label("total-store"), store)
        XCTAssertNotEqual(form.label("total-left"), left)

        // Next week the rest of the bottle is at home, so there is no oil to buy
        form.app.terminate()
        form.app.launchEnvironment["UITEST_DAYS_LATER"] = "7"
        form.app.launch()
        form.openTab("Grocery")
        form.expect("Grocery list")
        XCTAssertTrue(form.app.buttons["edit-oil"].waitForExistence(timeout: 20))
        XCTAssertFalse(form.app.buttons["buy-oil"].exists)
        form.expect("Already at home")
    }

    func testFoodAtHomeIsNotBought() {
        let form = Form()
        open(form)
        XCTAssertTrue(form.app.buttons["buy-oil"].exists)
        form.app.buttons["edit-oil"].tap()
        form.type("900", into: "Already at home, grams")
        form.tap("Save")
        XCTAssertTrue(form.app.buttons["Save"].waitForNonExistence(timeout: 5))
        XCTAssertFalse(form.app.buttons["buy-oil"].exists)
        form.expect("Already at home")
    }
}
