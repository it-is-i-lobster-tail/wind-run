//
//  SettingsDemo.swift
//  Wind Run
//

#if DEBUG
import Foundation

/// Opens Settings on one of its pages, for simulator screenshots, which can't tap. Launch with
/// `-settingsDemo PAGE`, where PAGE is top, or a `SettingsPage` raw value: personalization, health,
/// appearance, data, starting-point, faq, legal, privacy, terms, developer, sensors or bike-sensor. Privacy and terms open
/// over Legal, starting-point over Your Data, and sensors (Check Sensors) and bike-sensor over Health & Motion, as a tap
/// would. Debug builds only.
enum SettingsDemo {
    static var page: String? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-settingsDemo") else { return nil }
        return arguments.indices.contains(index + 1) ? arguments[index + 1] : "top"
    }

    /// Text typed into Settings search as it opens, for screenshots: `-settingsSearch his`.
    static var search: String? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-settingsSearch"), arguments.indices.contains(index + 1) else { return nil }
        return arguments[index + 1]
    }

    /// The pages pushed in Settings as it opens.
    static var path: [SettingsPage] {
        guard let page = page.flatMap(SettingsPage.init(rawValue:)) else { return [] }
        switch page {
        case .privacyPolicy, .termsAndConditions: return [.legal, page]
        case .sensorCheck, .bikeSensor: return [.healthAndMotion, page]
        case .startingPoint: return [.yourData, page]
        default: return [page]
        }
    }
}
/// Opens FAQ answers as the page appears, for screenshots of them. Launch with `-faqOpen WHICH`, where WHICH
/// is all, or the questions' numbers from 1 in page order, comma separated: `-settingsDemo faq -faqOpen 13,14`.
/// Debug builds only.
enum FAQDemo {
    /// The first answer opened, which the page scrolls to as it appears. Nil when none, when all open, or
    /// when it's the first question, which already shows at the top.
    static var firstOpened: FAQ.Entry? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-faqOpen"), arguments.indices.contains(index + 1),
              arguments[index + 1] != "all",
              let entry = FAQ.entries.first(where: opens), entry != FAQ.entries.first else { return nil }
        return entry
    }

    static func opens(_ entry: FAQ.Entry) -> Bool {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-faqOpen"), arguments.indices.contains(index + 1) else { return false }
        let which = arguments[index + 1]
        if which == "all" { return true }
        guard let number = FAQ.entries.firstIndex(of: entry).map({ $0 + 1 }) else { return false }
        return which.split(separator: ",").compactMap { Int($0) }.contains(number)
    }
}
#endif
