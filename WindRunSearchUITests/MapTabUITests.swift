import XCTest

@MainActor
final class MapTabUITests: XCTestCase {
    /// Without a location the map frames the workouts' starts. Framing the pins instead froze the app: each
    /// new zoom level grouped the pins differently, which framed the map differently again.
    func testMapSettlesWithoutLocation() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.resetAuthorizationStatus(for: .location)
        app.launchArguments = ["-historyDemo", "-ageCheck", "adult", "-answeredPrompts", "(setup,whatsNew)"]
        app.launch()
        let deny = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.buttons["Don’t Allow"]
        if deny.waitForExistence(timeout: 10) { deny.tap() }
        // A tap waits for the app to respond before any wait starts counting, so time them together.
        let started = Date.now
        app.buttons["Center on my location"].tap()
        app.buttons["History"].firstMatch.tap()
        XCTAssertTrue(app.textFields["Place, date or distance"].waitForExistence(timeout: 10))
        XCTAssertLessThan(Date.now.timeIntervalSince(started), 20)
    }
}
