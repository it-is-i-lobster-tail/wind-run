import XCTest

@MainActor
final class HistorySearchUITests: XCTestCase {
    private func launch(feedback: Bool = false, holdInterpretation: Bool = false) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-historyDemo", "-searchUITests", "-workoutSearchFeedbackEnabled", feedback ? "YES" : "NO"]
        if feedback { app.launchArguments.append("-workoutSearchRulesOnly") }
        if holdInterpretation { app.launchArguments.append("-holdSearchInterpretation") }
        app.launch()
        return app
    }

    func testCompareFromSimilarRunInSearchSheet() {
        let app = launch()
        let result = app.buttons["workoutSearchResult"].firstMatch
        XCTAssertTrue(result.waitForExistence(timeout: 15))
        result.tap()
        let more = app.buttons.matching(identifier: "More actions").firstMatch
        XCTAssertTrue(more.waitForExistence(timeout: 10))
        more.tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Find Similar'")).firstMatch.tap()
        XCTAssertTrue(result.waitForExistence(timeout: 10))
        result.tap()
        XCTAssertTrue(more.waitForExistence(timeout: 10))
        more.tap()
        app.buttons["Compare"].tap()
        let picker = app.navigationBars["Compare sessions"]
        XCTAssertTrue(picker.waitForExistence(timeout: 10))
        let otherRun = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "4 × 400 m")).element(boundBy: 1)
        XCTAssertTrue(otherRun.waitForExistence(timeout: 5))
        otherRun.tap()
        picker.buttons["Compare"].tap()
        let change = app.buttons["Change sessions"]
        XCTAssertTrue(change.waitForExistence(timeout: 10))
        change.tap()
        XCTAssertTrue(picker.waitForExistence(timeout: 10))
        picker.buttons["Cancel"].tap()
        XCTAssertTrue(change.waitForExistence(timeout: 10))
    }

    func testFreeRunsOpenFromRepeatWorkouts() {
        let app = launch()
        let trends = app.buttons["Workout trends and comparisons"]
        XCTAssertTrue(trends.waitForExistence(timeout: 15))
        trends.tap()
        let freeRuns = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Free runs' AND label CONTAINS '8 sessions'")).firstMatch
        XCTAssertTrue(freeRuns.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Compare free runs"].exists)
        freeRuns.tap()
        XCTAssertTrue(app.navigationBars["Compare sessions"].waitForExistence(timeout: 10))
    }

    func testChangeComparisonWhenTwoHistoryRowsShareAWorkoutID() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-historyDemo", "-searchUITests", "-duplicateComparisonRun"]
        app.launch()
        app.buttons["Workout trends and comparisons"].tap()
        let repeats = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "4 × 400 m")).firstMatch
        XCTAssertTrue(repeats.waitForExistence(timeout: 15))
        XCTAssertTrue(repeats.label.contains("3 sessions"), repeats.label)
        repeats.tap()
        let change = app.buttons["Change sessions"]
        XCTAssertTrue(change.waitForExistence(timeout: 15))
        change.tap()
        app.buttons["Compare"].tap()
        XCTAssertTrue(change.waitForExistence(timeout: 15))
        XCTAssertEqual(app.state, .runningForeground)
    }

    func testAmbiguousCityAndRemovingItsFilter() {
        let app = launch()
        let field = app.textFields["historySearchField"]
        XCTAssertTrue(field.waitForExistence(timeout: 15))
        field.tap()
        field.typeText("runs in Portland")
        let maine = app.buttons.matching(NSPredicate(format: "label BEGINSWITH[c] 'Portland' AND (label CONTAINS[c] 'ME' OR label CONTAINS[c] 'Maine')")).firstMatch
        XCTAssertTrue(maine.waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["No matching workouts"].exists)
        maine.tap()
        let chip = app.buttons.matching(NSPredicate(format: "label BEGINSWITH[c] 'Remove' AND label CONTAINS[c] 'Portland'")).firstMatch
        XCTAssertTrue(chip.exists)
        XCTAssertTrue(app.buttons["workoutSearchResult"].firstMatch.label.contains("Portland, ME"))
        chip.tap()
        XCTAssertFalse(chip.exists)
        XCTAssertTrue(app.buttons["workoutSearchResult"].firstMatch.exists)
    }

    func testColoradoRunWithOnlyMaineAndOregonHistory() {
        let app = launch()
        let field = app.textFields["historySearchField"]
        XCTAssertTrue(field.waitForExistence(timeout: 15))
        field.tap()
        field.typeText("Colorado run")
        let message = app.staticTexts["No matching workouts"]
        XCTAssertTrue(message.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Your recorded workout history has no matches for this search."].exists)
        XCTAssertFalse(app.buttons["No match is right"].exists)
        XCTAssertFalse(app.buttons["workoutSearchResult"].firstMatch.exists)
        app.buttons["clearSearchText"].tap()
        field.typeText("Oregon run")
        XCTAssertTrue(app.buttons["workoutSearchResult"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(message.exists)
    }

    func testOptedInTesterCanLabelBothKindsOfEmptySearch() {
        let app = launch(feedback: true)
        let field = app.textFields["historySearchField"]
        XCTAssertTrue(field.waitForExistence(timeout: 15))
        field.tap()
        field.typeText("Colorado run\n")
        let correct = app.buttons["No match is right"]
        XCTAssertTrue(correct.waitForExistence(timeout: 5))
        correct.tap()
        XCTAssertTrue(app.staticTexts["Feedback saved"].waitForExistence(timeout: 5))
        field.tap()
        app.buttons["clearSearchText"].tap()
        field.typeText("Alaska run\n")
        app.buttons["I expected a workout"].tap()
        let workout = app.buttons["feedbackWorkout"].firstMatch
        XCTAssertTrue(workout.waitForExistence(timeout: 5))
        workout.tap()
        XCTAssertTrue(app.staticTexts["Feedback saved"].waitForExistence(timeout: 5))
    }

    func testEditWhileInterpretationIsPending() {
        let app = launch(holdInterpretation: true)
        let field = app.textFields["historySearchField"]
        XCTAssertTrue(field.waitForExistence(timeout: 15))
        field.tap()
        field.typeText("Colorado run\n")
        XCTAssertTrue(app.descendants(matching: .any)["Interpreting search…"].firstMatch.waitForExistence(timeout: 15))
        XCTAssertFalse(app.staticTexts["No matching workouts"].exists)
        field.tap()
        app.buttons["clearSearchText"].tap()
        field.typeText("last week")
        let lastWeek = app.buttons.matching(NSPredicate(format: "label BEGINSWITH[c] 'Remove' AND label CONTAINS[c] 'last week'")).firstMatch
        XCTAssertTrue(lastWeek.waitForExistence(timeout: 5))
        let stale = app.buttons.matching(NSPredicate(format: "label BEGINSWITH[c] 'Remove' AND label CONTAINS[c] 'interval'")).firstMatch
        XCTAssertFalse(stale.waitForExistence(timeout: 5))
        XCTAssertTrue(lastWeek.exists)
    }
}
