import XCTest

@MainActor
final class FAQSearchUITests: XCTestCase {
    func testSearchFiltersTopicsAndResetsOpenAnswers() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-settingsDemo", "faq", "-answeredPrompts", "(setup)"]
        app.launch()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 15))
        search.tap()
        search.typeText("progression")
        let question = app.buttons["How fast does my weekly distance grow?"]
        XCTAssertTrue(question.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["What is Wind Run?"].exists)
        let figure = app.staticTexts["Weekly increase to aim for 30 km from 20 km"]
        XCTAssertFalse(figure.exists)
        question.tap()
        XCTAssertTrue(figure.waitForExistence(timeout: 5))
        search.tap()
        search.typeText(" climb")
        XCTAssertTrue(question.waitForExistence(timeout: 5))
        XCTAssertFalse(figure.exists)
    }

    func testSettingsSearchFindsSettingsAndFAQ() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-settingsDemo", "top", "-answeredPrompts", "(setup)"]
        app.launch()
        let search = app.searchFields["Search Settings and FAQ"]
        XCTAssertTrue(search.waitForExistence(timeout: 15))
        search.tap()
        search.typeText("export")
        let setting = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Export Runs")).firstMatch
        XCTAssertTrue(setting.waitForExistence(timeout: 5))
        let question = app.buttons["Can I export my runs?"]
        XCTAssertTrue(question.waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["Personalization"].exists)
        question.tap()
        XCTAssertTrue(app.navigationBars["FAQ"].waitForExistence(timeout: 5))
        app.navigationBars["FAQ"].buttons.firstMatch.tap()
        XCTAssertTrue(setting.waitForExistence(timeout: 5))
        setting.tap()
        XCTAssertTrue(app.navigationBars["Your Data"].waitForExistence(timeout: 5))
    }
}
