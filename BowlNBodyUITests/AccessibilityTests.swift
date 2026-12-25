import XCTest

// One class per look, so Xcode can run them side by side

@MainActor
final class LightAccessibilityTests: XCTestCase {
    func testLight() throws { try audit("light") }
}

@MainActor
final class DarkAccessibilityTests: XCTestCase {
    func testDark() throws { try audit("dark") }
}

@MainActor
final class LargeTextAccessibilityTests: XCTestCase {
    func testLargeText() throws { try audit("large") }
}

extension XCTestCase {
    @MainActor
    fileprivate func audit(_ look: String) throws {
        continueAfterFailure = true
        let form = Form()
        if look == "dark" { form.app.launchEnvironment["UITEST_DARK"] = "1" }
        if look == "large" {
            form.app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"]
        }
        func check(_ page: String) throws {
            form.snap("\(look)-\(page)", in: self)
            // iOS caps the text size of toolbar buttons itself
            let toolbar = ["Edit answers", "Help", "Done"]
            try form.app.performAccessibilityAudit { issue in
                let label = issue.element?.label ?? "none"
                if issue.auditType == .dynamicType, toolbar.contains(label) { return true }
                print("AUDIT \(look) \(page): \(issue.compactDescription) | \(label)")
                return false
            }
        }
        form.app.launch()
        try check("welcome")
        form.next()
        try check("health")
        form.app.terminate()
        form.finishNormally(yes: ["kidney_disease"])
        form.expect("Check with your doctor first")
        try check("gate")
        form.tap("My doctor agreed to a diet change")
        form.expect("Your daily targets")
        try check("result")
        form.tap("Help")
        form.expect("Stop and see a doctor if you notice")
        try check("help")
    }
}
