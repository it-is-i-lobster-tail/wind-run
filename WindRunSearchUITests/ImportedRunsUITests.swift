import XCTest

@MainActor
final class ImportedRunsUITests: XCTestCase {
    /// Runs saved by an early Strava import, opened from the list of imported data and compared. The list and
    /// the run page used to redraw each other without end, and a fix at 0, 0 froze the comparison's map.
    func testImportedRunOpensAndCompares() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-historyDemo", "-importedDemo", "-ageCheck", "adult", "-answeredPrompts", "(setup,whatsNew)"]
        app.launch()
        tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Your Data'")).firstMatch, in: app)
        tap(app.buttons.matching(NSPredicate(format: "label CONTAINS 'View Imported Data'")).firstMatch, in: app)
        tap(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Imported loop'")).firstMatch, in: app)
        let more = app.buttons.matching(identifier: "More actions").firstMatch
        XCTAssertTrue(more.waitForExistence(timeout: 10))
        more.tap()
        app.buttons["Compare"].firstMatch.tap()
        let picker = app.navigationBars["Compare sessions"]
        XCTAssertTrue(picker.waitForExistence(timeout: 10))
        let other = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Imported loop'")).element(boundBy: 1)
        XCTAssertTrue(other.waitForExistence(timeout: 5))
        other.tap()
        let tapped = Date.now
        picker.buttons["Compare"].tap()
        XCTAssertTrue(app.buttons["Change sessions"].waitForExistence(timeout: 10))
        // A tap waits for the app to respond before the wait starts counting, so time both. The freeze took
        // over 30 seconds.
        XCTAssertLessThan(Date.now.timeIntervalSince(tapped), 15)
    }

    private func tap(_ element: XCUIElement, in app: XCUIApplication) {
        XCTAssertTrue(element.waitForExistence(timeout: 10))
        for _ in 0..<6 where !element.isHittable { app.swipeUp() }
        element.tap()
    }
}
