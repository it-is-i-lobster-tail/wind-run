//
//  Setting.swift
//  Wind Run
//
//  Every iPhone setting, written once: its name, what it does, its icon and the page it's on, so Settings
//  search can find it. Laid out like PowerJack's. A new setting on a Settings page should get a case here too.
//

import Foundation

enum Setting: String, CaseIterable {
    case units, bodyWeight, appleIntelligenceSearch, voiceCallouts, buzzOn, buzzPattern
    case saveToHealth, heartRate, steps, autoPause, bikeSensor, sensorCheck
    case appearance, colorBlind
    case iCloudSync, exportRuns, importStrava, importedWorkouts, startingPoint, weather, clearCache
    case privacyPolicy, termsAndConditions, offlineMapData
    case traceLogging, searchFeedback

    private var info: (title: String, detail: String, systemImage: String, page: SettingsPage) {
        switch self {
        case .units:
            ("Units", "Distance, pace, height and weight all follow this.", "ruler", .personalization)
        case .bodyWeight:
            ("Weight", "Used to work out the calories each workout burns. A newer weight in Apple Health replaces it.", "scalemass", .personalization)
        case .appleIntelligenceSearch:
            ("Use Apple Intelligence for Search", "On supported devices, searching your workout history can use the on-device model.", "sparkles", .personalization)
        case .voiceCallouts:
            ("Voice Call-outs", "Hear your time or distance and pace as you run, ride or hike.", "speaker.wave.2", .personalization)
        case .buzzOn:
            ("Haptics", "Buzzes on iPhone, Apple Watch or both when a workout starts, pauses or is saved, a step changes, a goal is reached, it's time to ease off, or distance or heart rate stops.", "iphone.radiowaves.left.and.right", .personalization)
        case .buzzPattern:
            ("Haptic Pattern", "How the buzz feels, with a sample to try.", "waveform", .personalization)

        case .saveToHealth:
            ("Save Workouts to Health", "Adds each run or ride you finish to the Health app, with its route and calories, so it counts toward your Move ring.", "heart", .healthAndMotion)
        case .heartRate:
            ("Heart Rate", "Shows your heart rate while you run, from AirPods, a Bluetooth strap or Apple Watch, and keeps it with the run.", "waveform.path.ecg", .healthAndMotion)
        case .steps:
            ("Steps and Cadence", "Counts your steps and shows your cadence.", "shoeprints.fill", .healthAndMotion)
        case .autoPause:
            ("Auto-Pause", "Stops the clock when you stand still and starts it when you run again.", "pause.circle", .healthAndMotion)
        case .bikeSensor:
            ("Bike Sensor", "Connects a Bluetooth speed or cadence sensor, for your speed and distance on rides, and sets your wheel size.", "bicycle", .healthAndMotion)
        case .sensorCheck:
            ("Check Sensors", "No heart rate, GPS or steps on a run? See what's set up, and test them for a minute.", "stethoscope", .healthAndMotion)

        case .appearance:
            ("Appearance", "System follows your iPhone's Light or Dark setting. Apple Watch is always dark.", "circle.lefthalf.filled", .appearance)
        case .colorBlind:
            ("Color Blind", "Uses color-blind-friendly colors for run charts and comparison maps.", "eye", .appearance)

        case .iCloudSync:
            ("iCloud Sync", "Keeps your runs, routes, plans and settings in your private iCloud, so a new iPhone picks up right where you left off. Turning it off asks whether to delete that copy.", "icloud", .yourData)
        case .importStrava:
            ("Import Data", "Bring in your workout history from another app.", "square.and.arrow.down", .yourData)
        case .importedWorkouts:
            ("View Imported Data", "Find workouts you’ve brought in from Strava.", "tray", .yourData)
        case .exportRuns:
            ("Export Runs", "Saves your runs to Files as CSV, without locations or personal details, for looking at in a spreadsheet.", "square.and.arrow.up", .yourData)
        case .startingPoint:
            ("Starting Point", "Choose what your exports hide, so they can't lead anyone to your home.", "mappin.and.ellipse", .yourData)
        case .weather:
            ("Weather for Runs", "Asks Apple Weather for the temperature, sky, wind and humidity on each run. Only a rounded spot near the start and the time are sent, never your route.", "cloud.sun", .yourData)
        case .clearCache:
            ("Clear Cache", "Removes what Wind Run worked out to make search and run pages quick. Your runs and settings aren't touched.", "externaldrive.badge.xmark", .yourData)

        case .privacyPolicy:
            ("Privacy Policy", "How Wind Run keeps your runs private.", "hand.raised", .legal)
        case .termsAndConditions:
            ("Terms and Conditions", "The terms for using Wind Run.", "doc.text", .legal)
        case .offlineMapData:
            ("Offline Map Data", "Credits for the offline place names history search uses.", "map", .legal)

        case .traceLogging:
            ("Trace Logging", "Records every action in the app, for debugging. Leave it off unless you're reporting a problem.", "ladybug", .developerTool)
        case .searchFeedback:
            ("Label Empty Searches", "For beta testers: mark history searches that found nothing.", "tag", .developerTool)
        }
    }

    var title: String { info.title }
    /// What it does, in a line. Shown under the setting's name where a row has room, and searched.
    var detail: String { info.detail }
    var systemImage: String { info.systemImage }
    /// The page the setting is on.
    var page: SettingsPage { info.page }

    /// Everyday words people search with that aren't in the title, such as "km" for Units.
    /// They count like title words, but are never shown.
    var searchWords: String {
        switch self {
        case .units: "km kms kilometers kilometres miles mi metric imperial"
        case .bodyWeight: "kg kgs kilograms lb lbs pounds body calories"
        case .appleIntelligenceSearch: "ai model history"
        case .voiceCallouts: "callout callouts audio speak spoken talk announce splits pace speed"
        case .buzzOn, .buzzPattern: "haptics buzz vibrate vibration tap"
        case .saveToHealth: "apple health fitness activity rings"
        case .heartRate: "hr bpm pulse airpods strap chest"
        case .steps: "spm pedometer motion fitness"
        case .autoPause: "autopause automatic stop"
        case .bikeSensor: "bluetooth cycling ride rpm wheel tire tyre circumference xoss csc"
        case .sensorCheck: "test gps troubleshoot problem missing"
        case .appearance: "dark light mode theme"
        case .colorBlind: "colour colorblind colourblind charts accessibility"
        case .iCloudSync: "backup cloud"
        case .importStrava: "strava zip csv garmin import activities duplicates"
        case .importedWorkouts: "strava imported history search"
        case .exportRuns: "csv spreadsheet download history workout"
        case .startingPoint: "home privacy pins hide start finish"
        case .weather: "weatherkit temperature rain"
        case .clearCache: "storage space"
        case .privacyPolicy: "legal"
        case .termsAndConditions: "legal"
        case .offlineMapData: "openstreetmap credits licenses"
        case .traceLogging: "debug logs bug report"
        case .searchFeedback: "beta tester feedback"
        }
    }

    /// The page a search result opens: the setting's own page when it has one, otherwise the page it's on.
    var destination: SettingsPage {
        switch self {
        case .bikeSensor: .bikeSensor
        case .sensorCheck: .sensorCheck
        case .startingPoint: .startingPoint
        case .privacyPolicy: .privacyPolicy
        case .termsAndConditions: .termsAndConditions
        default: page
        }
    }
}

extension SettingsPage {
    /// The page this one is opened from, or nil for a group on the top Settings page.
    var parent: SettingsPage? {
        switch self {
        case .personalization, .healthAndMotion, .appearance, .yourData, .faq, .legal, .developerTool: nil
        case .bikeSensor, .sensorCheck: .healthAndMotion
        case .startingPoint: .yourData
        case .privacyPolicy, .termsAndConditions: .legal
        }
    }

    /// The pages from the top of Settings down to this one, like "Health & Motion › Check Sensors".
    var path: String {
        [parent?.path, name].compactMap(\.self).joined(separator: " › ")
    }
}
