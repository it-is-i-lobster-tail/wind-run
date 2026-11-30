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
        let figure = app.staticTexts["Building from 20 km toward a 30 km peak"]
        XCTAssertFalse(figure.exists)
        question.tap()
        XCTAssertTrue(figure.waitForExistence(timeout: 5))
        search.tap()
        search.typeText(" climb")
        XCTAssertTrue(question.waitForExistence(timeout: 5))
        XCTAssertFalse(figure.exists)
    }
}
