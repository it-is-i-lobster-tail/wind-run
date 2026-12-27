import XCTest

/// Takes the raw iPhone screenshots for Settings › FAQ, with the frame of the control each answer circles.
/// See scripts/faq/shots/README.md. It skips itself unless FAQ_SHOTS_DIR is set (pass it to xcodebuild as
/// TEST_RUNNER_FAQ_SHOTS_DIR), so CI never runs it. FAQ_SHOTS, a comma separated list of names, takes only those.
/// For each shot it writes `<name>.png` and `<name>.json` with the circled frame and the screen size, in points.
/// A shot it can't reach writes `<name>.fail.txt` with the screen's accessibility tree instead.
@MainActor
final class FAQShotsUITests: XCTestCase {
    private struct ShotError: Error, CustomStringConvertible {
        let description: String
    }

    private struct Shot {
        let name: String
        var arguments: [String] = []
        var setup = true
        /// Gets to the screen and returns the frames to circle.
        let take: (XCUIApplication) throws -> [CGRect]
    }

    private static let terms = [
        "-termsAcceptedVersion", "2026-11-17",
        "-termsAcceptedDate", "<date>2026-11-17T12:00:00Z</date>",
    ]

    func testTakeShots() throws {
        let environment = ProcessInfo.processInfo.environment
        guard let directory = environment["FAQ_SHOTS_DIR"], !directory.isEmpty else {
            throw XCTSkip("Set TEST_RUNNER_FAQ_SHOTS_DIR to take the FAQ screenshots.")
        }
        try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        let only = environment["FAQ_SHOTS"].map { Set($0.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }) }
        var failed: [String] = []
        for shot in Self.shots where only == nil || only!.isEmpty || only!.contains(shot.name) {
            let app = XCUIApplication()
            app.launchArguments = (shot.setup ? ["-answeredPrompts", "(setup)"] : []) + Self.terms + shot.arguments
            app.launch()
            do {
                let rects = try shot.take(app)
                sleep(1)
                try save(shot.name, rects: rects, app: app, in: directory)
            } catch {
                failed.append("\(shot.name): \(error)")
                try? app.debugDescription.write(toFile: "\(directory)/\(shot.name).fail.txt", atomically: true, encoding: .utf8)
                try? XCUIScreen.main.screenshot().pngRepresentation
                    .write(to: URL(fileURLWithPath: "\(directory)/\(shot.name).fail.png"))
            }
            app.terminate()
        }
        if !failed.isEmpty {
            XCTFail("Shots not taken:\n" + failed.joined(separator: "\n"))
        }
    }

    private func save(_ name: String, rects: [CGRect], app: XCUIApplication, in directory: String) throws {
        let png = XCUIScreen.main.screenshot().pngRepresentation
        try png.write(to: URL(fileURLWithPath: "\(directory)/\(name).png"))
        let screen = app.windows.firstMatch.frame.size
        func list(_ rect: CGRect) -> [Double] {
            // A row that scrolls sideways off the screen is circled where it shows.
            let rect = rect.intersection(CGRect(origin: .zero, size: screen))
            return [rect.minX, rect.minY, rect.width, rect.height].map { (Double($0) * 10).rounded() / 10 }
        }
        let rect: Any = rects.count == 1 ? list(rects[0]) : rects.map(list)
        let json: [String: Any] = ["name": name, "rect": rect, "screen": [screen.width, screen.height]]
        let data = try JSONSerialization.data(withJSONObject: json, options: [.prettyPrinted, .sortedKeys])
        try data.write(to: URL(fileURLWithPath: "\(directory)/\(name).json"))
    }

    // MARK: Finding things

    @discardableResult
    private static func wait(_ element: XCUIElement, _ what: String, timeout: TimeInterval = 15) throws -> XCUIElement {
        guard element.waitForExistence(timeout: timeout) else { throw ShotError(description: "No \(what)") }
        return element
    }

    private static func button(_ app: XCUIApplication, _ label: String, timeout: TimeInterval = 15) throws -> XCUIElement {
        try wait(app.buttons[label].firstMatch, "button “\(label)”", timeout: timeout)
    }

    private static func element(_ query: XCUIElementQuery, beginning prefix: String, timeout: TimeInterval = 15) throws -> XCUIElement {
        try wait(query.matching(NSPredicate(format: "label BEGINSWITH %@", prefix)).firstMatch, "“\(prefix)…”", timeout: timeout)
    }

    private static func any(_ app: XCUIApplication, _ label: String, timeout: TimeInterval = 15) throws -> XCUIElement {
        try wait(app.descendants(matching: .any)[label].firstMatch, "“\(label)”", timeout: timeout)
    }

    /// Scrolls the screen up until `element` is on screen, above the tab bar.
    private static func scroll(to element: XCUIElement, in app: XCUIApplication, what: String, limit: CGFloat = 780) throws {
        for _ in 0..<15 {
            if element.exists, element.isHittable, element.frame.maxY < limit, element.frame.minY > 100 { return }
            let window = app.windows.firstMatch
            window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7))
                .press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4)))
        }
        throw ShotError(description: "Couldn't scroll to \(what)")
    }

    private static func union(_ elements: [XCUIElement]) -> CGRect {
        elements.map(\.frame).reduce(CGRect.null) { $0.union($1) }
    }

    /// A list row's full width around `element`, such as a text field's row.
    private static func row(_ element: XCUIElement, height: CGFloat = 52) -> CGRect {
        CGRect(x: 16, y: element.frame.midY - height / 2, width: 370, height: height)
    }

    private static func tab(_ app: XCUIApplication, _ name: String) throws {
        try wait(app.tabBars.buttons[name].firstMatch, "tab \(name)").tap()
        sleep(2)
    }

    private static func settle(_ seconds: UInt32 = 2) { sleep(seconds) }

    // MARK: The shots

    private static let seed = ["-seedSampleRuns"]
    private static let plan = ["-seedSampleRuns", "-seedCoachPlan"]

    private static func setting(_ name: String, page: String, _ find: @escaping (XCUIApplication) throws -> [CGRect]) -> Shot {
        Shot(name: name, arguments: ["-settingsDemo", page]) { app in
            settle()
            return try find(app)
        }
    }

    private static func settingSwitch(_ name: String, page: String, _ prefix: String) -> Shot {
        setting(name, page: page) { app in
            let toggle = try element(app.switches, beginning: prefix)
            try scroll(to: toggle, in: app, what: prefix)
            return [toggle.frame]
        }
    }

    private static func settingButton(_ name: String, page: String, _ prefix: String) -> Shot {
        setting(name, page: page) { app in
            let row = try element(app.buttons, beginning: prefix)
            try scroll(to: row, in: app, what: prefix)
            return [row.frame]
        }
    }

    private static func activeRun(_ app: XCUIApplication) throws {
        try wait(app.buttons["Pause"].firstMatch, "run screen", timeout: 20)
        settle(4)
    }

    private static func runDetail(_ app: XCUIApplication) throws {
        try wait(app.buttons["More actions"].firstMatch, "run page", timeout: 20)
        settle(3)
    }

    private static func openSearch(_ app: XCUIApplication) throws -> XCUIElement {
        try tab(app, "Map")
        try element(app.buttons, beginning: "History").tap()
        let field = try wait(app.textFields["historySearchField"].firstMatch, "search field")
        settle()
        return field
    }

    private static func coachRun(_ app: XCUIApplication) throws {
        try tab(app, "Coach")
        try element(app.buttons, beginning: "Sat,").tap()
        settle()
    }

    private static let shots: [Shot] = [
        // Active run
        Shot(name: "active-menu", arguments: seed + ["-activeRunDemo"]) { app in
            try activeRun(app)
            let more = try button(app, "More")
            let frame = more.frame
            more.tap()
            settle()
            return [frame]
        },
        Shot(name: "active-notice", arguments: seed + ["-activeRunDemo", "-runNoticeDemo"]) { app in
            let done = try button(app, "Done", timeout: 20)
            done.tap()
            settle(3)
            let notice = app.descendants(matching: .any).matching(NSPredicate(
                format: "label CONTAINS 'heart rate' OR label CONTAINS 'Location is off' OR label CONTAINS 'GPS is weak' OR label CONTAINS 'Motion & Fitness'"
            )).firstMatch
            try wait(notice, "notice row", timeout: 10)
            return [notice.frame]
        },
        Shot(name: "active-paused", arguments: seed + ["-activeRunDemo", "-activeRunPaused"]) { app in
            let discard = try button(app, "Discard", timeout: 20)
            settle(3)
            return [union([discard, try button(app, "Resume"), try button(app, "Finish"),
                           app.staticTexts["Discard"].firstMatch, app.staticTexts["Finish"].firstMatch])]
        },
        Shot(name: "active-steps", arguments: ["-workoutsDemo", "saved-ready"]) { app in
            try element(app.buttons, beginning: "Start").tap()
            try activeRun(app)
            let steps = app.descendants(matching: .any).matching(NSPredicate(
                format: "label CONTAINS[c] 'step' AND NOT (label BEGINSWITH 'Cadence')"
            )).firstMatch
            try wait(steps, "workout steps", timeout: 5)
            return [steps.frame]
        },
        Shot(name: "return-pill", arguments: seed + ["-activeRunDemo", "-activeRunMinimized"]) { app in
            let pill = try button(app, "Return to Run", timeout: 20)
            settle(3)
            return [pill.frame]
        },

        // Workout builder
        Shot(name: "builder-icon", arguments: ["-workoutsDemo", "new"]) { app in
            let icon = try button(app, "Choose workout icon")
            settle()
            return [icon.frame]
        },
        Shot(name: "builder-pace", arguments: ["-workoutsDemo", "new"]) { app in
            let pace = try button(app, "Add Target Pace")
            settle()
            return [pace.frame]
        },
        Shot(name: "builder-type", arguments: ["-workoutsDemo", "new"]) { app in
            let type = try button(app, "Workout Type")
            settle()
            return [type.frame]
        },
        Shot(name: "builder-waypoint", arguments: ["-workoutsDemo", "edit-main"]) { app in
            // Intervals that end at waypoints: each leg gets a Set location on map row.
            try button(app, "Intervals").tap()
            settle()
            // The second Waypoint choice is how each interval ends; the first is the main part's kind.
            let ends = app.buttons.matching(NSPredicate(format: "label == 'Waypoint'")).element(boundBy: 1)
            try wait(ends, "interval ends picker", timeout: 5).tap()
            settle()
            let set = app.buttons.matching(NSPredicate(format: "label BEGINSWITH[c] 'Set location on map'")).firstMatch
            try scroll(to: set, in: app, what: "Set location on map")
            return [set.frame]
        },

        // Coach
        Shot(name: "coach-change-workout", arguments: plan) { app in
            try coachRun(app)
            let shorter = app.buttons.matching(NSPredicate(format: "label CONTAINS 'shorter' OR label BEGINSWITH 'Change workout'")).firstMatch
            try wait(shorter, "Make this run shorter")
            try scroll(to: shorter, in: app, what: "Make this run shorter")
            return [shorter.frame]
        },
        Shot(name: "coach-move-long-run", arguments: plan) { app in
            try tab(app, "Coach")
            let move = try button(app, "Move this week's long run")
            return [move.frame]
        },
        Shot(name: "coach-plan-settings", arguments: plan) { app in
            try tab(app, "Coach")
            return [try button(app, "Plan settings").frame]
        },
        Shot(name: "coach-report-injury", arguments: plan) { app in
            try tab(app, "Coach")
            return [try button(app, "Report injury").frame]
        },
        Shot(name: "plan-settings-stop", arguments: plan) { app in
            try tab(app, "Coach")
            try button(app, "Plan settings").tap()
            settle()
            let stop = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Stop this plan'")).firstMatch
            try scroll(to: stop, in: app, what: "Stop this plan", limit: 860)
            settle()
            return [stop.frame]
        },
        Shot(name: "coach-start", arguments: seed + ["-coachDemo", "start"]) { app in
            try tab(app, "Coach")
            let further = try element(app.buttons, beginning: "Go further")
            let faster = try element(app.buttons, beginning: "Go faster")
            return [union([further, faster])]
        },

        // Displays
        Shot(name: "displays-list", arguments: ["-seedDisplays", "-workoutsDemo", "displays"]) { app in
            let hills = try element(app.buttons, beginning: "Hills")
            settle()
            hills.swipeLeft()
            settle()
            let delete = try button(app, "Delete", timeout: 5)
            let makeDefault = try element(app.buttons, beginning: "Make Default", timeout: 5)
            return [union([delete, makeDefault])]
        },
        Shot(name: "edit-display-device", arguments: ["-seedDisplays", "-workoutsDemo", "edit-display"]) { app in
            let phone = try button(app, "iPhone")
            settle()
            return [union([phone, try button(app, "Watch"), try button(app, "Lock Screen")])]
        },
        Shot(name: "edit-display-spot", arguments: ["-seedDisplays", "-workoutsDemo", "edit-display"]) { app in
            let spot = try element(app.buttons, beginning: "Distance,")
            settle()
            return [spot.frame]
        },

        // First open
        Shot(name: "first-open-setup", setup: false) { app in
            let next = try button(app, "Continue", timeout: 20)
            settle()
            return [next.frame]
        },

        // Map and search
        Shot(name: "map-history", arguments: seed) { app in
            try tab(app, "Map")
            let history = try element(app.buttons, beginning: "History")
            settle(3)
            return [history.frame]
        },
        Shot(name: "search-filters", arguments: seed) { app in
            let field = try openSearch(app)
            field.tap()
            field.typeText("fastest runs this year\n")
            let chip = try element(app.buttons, beginning: "Remove", timeout: 20)
            settle(2)
            let chips = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Remove'")).allElementsBoundByIndex
            return [union(chips.isEmpty ? [chip] : chips)]
        },
        Shot(name: "search-trends", arguments: seed) { app in
            _ = try openSearch(app)
            let trends = try any(app, "Workout trends and comparisons")
            let row = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Workout trends and comparisons'")).firstMatch
            return [row.exists ? row.frame : trends.frame]
        },

        // Run tab
        Shot(name: "run-chips", arguments: seed + ["-readyChipsDemo"]) { app in
            let gps = try element(app.buttons, beginning: "GPS")
            settle(2)
            return [union([gps, try element(app.buttons, beginning: "Heart rate"), try button(app, "Steps")])]
        },
        Shot(name: "run-start", arguments: seed) { app in
            let start = try button(app, "Start Run")
            settle()
            return [start.frame]
        },
        Shot(name: "run-trends", arguments: seed) { app in
            let trends = try button(app, "Trends")
            settle()
            return [trends.frame]
        },

        // Run detail
        Shot(name: "run-detail-chart", arguments: seed + ["-runDetailDemo"]) { app in
            try runDetail(app)
            let expand = try button(app, "Open pace over time chart full screen")
            try scroll(to: expand, in: app, what: "chart")
            settle()
            return [expand.frame]
        },
        Shot(name: "run-detail-compare", arguments: seed + ["-runDetailDemo"]) { app in
            try runDetail(app)
            try button(app, "More actions").tap()
            let compare = try element(app.buttons, beginning: "Compare", timeout: 5)
            settle()
            return [compare.frame]
        },
        Shot(name: "run-detail-more", arguments: seed + ["-runDetailDemo"]) { app in
            try runDetail(app)
            return [try button(app, "More actions").frame]
        },
        Shot(name: "run-detail-recording", arguments: seed + ["-runDetailDemo", "recording"]) { app in
            try runDetail(app)
            let details = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Recording details'")).firstMatch
            try wait(details, "Recording details")
            settle()
            return [details.frame]
        },
        Shot(name: "run-detail-route", arguments: seed + ["-runDetailDemo"]) { app in
            try runDetail(app)
            let key = app.descendants(matching: .any).matching(NSPredicate(
                format: "label BEGINSWITH 'Colored by' OR label BEGINSWITH 'Route color' OR identifier == 'routeColorKey'"
            )).firstMatch
            if key.exists, key.frame.width < 360 { return [key.frame] }
            return [try button(app, "Route map").frame]
        },
        Shot(name: "run-detail-sensors", arguments: seed + ["-runDetailDemo", "sensors"]) { app in
            try runDetail(app)
            let header = try wait(app.staticTexts["Sensors"].firstMatch, "Sensors")
            let check = try button(app, "Check Sensors Now")
            settle()
            return [union([header, check]).insetBy(dx: -4, dy: -4)]
        },
        Shot(name: "run-detail-share", arguments: seed + ["-runDetailDemo"]) { app in
            try runDetail(app)
            return [try button(app, "Share").frame]
        },
        Shot(name: "run-detail-top", arguments: seed + ["-runDetailDemo"]) { app in
            try runDetail(app)
            let tiles = ["Distance", "Avg pace", "Moving time", "Time paused", "Elevation", "Calories", "Steps", "Cadence"]
                .map { app.otherElements[$0].firstMatch }
                .filter(\.exists)
            guard !tiles.isEmpty else { throw ShotError(description: "No stat grid") }
            return [union(tiles)]
        },
        Shot(name: "run-detail-weather", arguments: seed + ["-runDetailDemo"]) { app in
            try runDetail(app)
            return [try button(app, "Weather").frame]
        },

        // Settings
        setting("settings-search", page: "top") { app in
            [try wait(app.searchFields["Search Settings and FAQ"].firstMatch, "search field").frame]
        },
        setting("settings-version", page: "top") { app in
            let version = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Version'")).firstMatch
            try wait(version, "Version")
            try scroll(to: version, in: app, what: "Version")
            settle()
            return [row(version)]
        },
        setting("settings-appearance", page: "appearance") { app in
            [union([try button(app, "System"), try button(app, "Light"), try button(app, "Dark")])]
        },
        settingSwitch("settings-color-blind", page: "appearance", "Color Blind"),
        settingSwitch("settings-apple-intelligence", page: "personalization", "Use Apple Intelligence"),
        settingButton("settings-callouts", page: "personalization", "Voice Call-outs"),
        setting("settings-haptics", page: "personalization") { app in
            let sample = try button(app, "Feel a sample")
            try scroll(to: sample, in: app, what: "Feel a sample")
            settle()
            return [union([try element(app.buttons, beginning: "Buzz on"), try element(app.buttons, beginning: "Pattern"), sample])]
        },
        settingButton("settings-units", page: "personalization", "Units"),
        setting("settings-weight", page: "personalization") { app in
            [row(try element(app.textFields, beginning: "Weight"))]
        },
        settingSwitch("settings-auto-pause", page: "health", "Auto-pause"),
        Shot(name: "settings-bike-sensor", arguments: ["-settingsDemo", "bike-sensor", "-bikeSensorDemo", "none"]) { app in
            let add = try button(app, "Add Sensor")
            settle()
            return [add.frame]
        },
        settingButton("settings-check-sensors", page: "health", "Check Sensors"),
        settingSwitch("settings-health", page: "health", "Save workouts to Health"),
        settingSwitch("settings-heart-rate", page: "health", "Heart rate"),
        settingSwitch("settings-steps", page: "health", "Steps and cadence"),
        settingButton("settings-clear-cache", page: "data", "Clear Cache"),
        settingButton("settings-import-strava", page: "data", "Import Data"),
        settingButton("settings-export", page: "data", "Export Runs"),
        settingSwitch("settings-icloud", page: "data", "iCloud Sync"),
        settingButton("settings-starting-point", page: "data", "Starting Point"),
        settingSwitch("settings-weather", page: "data", "Weather for Runs"),
        settingSwitch("settings-label-searches", page: "developer", "Label empty searches"),
        settingSwitch("settings-trace", page: "developer", "Trace logging"),

        // Workout tab
        Shot(name: "workouts-builtins", arguments: ["-workoutsDemo", "list"]) { app in
            let distance = try element(app.buttons, beginning: "Distance Run")
            settle()
            return [union([distance, try element(app.buttons, beginning: "Timed Run"), try element(app.buttons, beginning: "Free Run")])]
        },
        Shot(name: "workouts-more", arguments: ["-workoutsDemo", "list"]) { app in
            let more = try button(app, "More")
            settle()
            return [more.frame]
        },
        Shot(name: "workouts-new", arguments: ["-workoutsDemo", "list"]) { app in
            let new = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'New Workout'")).firstMatch
            try scroll(to: new, in: app, what: "New Workout")
            settle()
            return [new.frame]
        },
        Shot(name: "workouts-swipe", arguments: ["-workoutsDemo", "list"]) { app in
            let saved = try element(app.buttons, beginning: "Hill repeats")
            settle()
            // Clear of the tab bar, which would take the swipe.
            try scroll(to: saved, in: app, what: "Hill repeats", limit: 700)
            saved.swipeLeft()
            settle()
            return [union([try button(app, "Edit", timeout: 5), try button(app, "Delete", timeout: 5)])]
        },
        Shot(name: "workouts-treadmill", arguments: ["-workoutsDemo", "list"]) { app in
            let treadmill = try element(app.buttons, beginning: "Treadmill")
            settle()
            return [treadmill.frame]
        },
        Shot(name: "workouts-indoor-cycling", arguments: ["-workoutsDemo", "list"]) { app in
            let indoor = try element(app.buttons, beginning: "Indoor Cycling")
            settle()
            return [indoor.frame]
        },
    ]
}
