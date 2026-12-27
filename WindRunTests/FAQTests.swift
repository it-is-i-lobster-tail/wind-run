//
//  FAQTests.swift
//  Wind Run Tests
//

import Foundation
import Testing
import UIKit
@testable import WindRun

/// Settings → FAQ: every question is there once, says something, and the coach's numbers in the answers are
/// the numbers the coach plans with.
struct FAQTests {
    private static var allText: String {
        FAQ.entries.flatMap(\.answer).compactMap { part in
            if case .text(let text) = part { return text }
            return nil
        }
        .joined(separator: "\n")
    }

    @Test func everyQuestionIsAskedOnce() {
        let questions = FAQ.entries.map(\.question)
        #expect(Set(questions).count == questions.count)
        #expect(FAQ.topics.allSatisfy { !$0.entries.isEmpty })
    }

    @Test func everyAnswerSaysSomething() {
        for entry in FAQ.entries {
            #expect(entry.answer.contains { if case .text(let text) = $0 { !text.isEmpty } else { false } }, "\(entry.question)")
        }
    }

    @Test func everyFigureIsShownOnce() {
        let figures = FAQ.entries.flatMap(\.answer).compactMap { part -> FAQ.Figure? in
            if case .figure(let figure) = part { return figure }
            return nil
        }
        #expect(figures.sorted { "\($0)" < "\($1)" } == FAQ.Figure.allCases.sorted { "\($0)" < "\($1)" })
    }

    @Test func sourcesAreSecureLinks() {
        for source in FAQ.entries.flatMap(\.sources) {
            #expect(source.url.scheme == "https", "\(source.title)")
        }
    }

    /// The answers spell out the coach's limits in words, so a change to a limit has to change its answer too.
    @Test func coachNumbersMatchTheEngine() {
        let text = Self.allText
        #expect(BuildLimits.maxGrowth == 0.10 && text.contains("never grows more than 10%"))
        #expect(BuildLimits.minGrowth == 0.05 && text.contains("from 5% to 10%"))
        #expect(BuildLimits.easyWeekShare == 0.75 && text.contains("25% less than your last building week"))
        #expect(BuildLimits.peakMultiple == 1.5 && text.contains("1.5 times the event's distance"))
        #expect(abs(BuildLimits.minimumPeakMeters - 16_093.44) < 0.01 && text.contains("never under 16 km (10 mi)"))
        #expect(BuildLimits.doneShare == 0.90 && text.contains("once you've run 90% of it"))
        #expect(BuildLimits.lowShare == 0.50 && text.contains("under 50% of your target twice in a row"))
        #expect(EasyWeekSchedule.standard == .every(4) && text.contains("Every 4th week is an easy week"))
        #expect(EasyWeekSchedule.spacing == 3 ... 6 && text.contains("every 3 to 6 weeks"))
        #expect(BuildPlanner.recentWeeks == 4 && text.contains("last 4 weeks of runs"))
    }

    @Test func otherNumbersMatchTheApp() {
        let text = Self.allText
        #expect(ExportPrivacy.meterRange == 100 ... 1_000 && text.contains("from 100 m to 1 km"))
        #expect(PaceCalloutSettings.distanceOptions.first == 0.25 && PaceCalloutSettings.distanceOptions.last == 5)
        #expect(PaceCalloutSettings.secondsOptions.first == 30 && PaceCalloutSettings.secondsOptions.last == 1_800)
        #expect(text.contains("from ¼ mi to 5 mi (or 250 m to 5 km)") && text.contains("from 30 sec to 30 min"))
        #expect(DisplayMetric.allCases.count < 30 && DisplayMetric.allCases.count >= 25 && text.contains("nearly 30 things to show"))
    }
}

/// The screen-by-screen questions: every screenshot is in the app, every question is tied to its code, and
/// Settings search finds every question.
struct FAQCoverageTests {
    private static var screenshots: [FAQ.Screenshot] {
        FAQ.entries.flatMap(\.answer).compactMap { part in
            if case .image(let screenshot) = part { return screenshot }
            return nil
        }
    }

    @Test func everyScreenshotIsInTheApp() {
        for screenshot in Self.screenshots {
            #expect(UIImage(named: screenshot.assetName) != nil, "\(screenshot.name)")
            #expect(!screenshot.caption.isEmpty, "\(screenshot.name)")
        }
    }

    /// docs/faq/faq-code.json lists the code each answer explains, for scripts/faq/faq_code.py. A new or renamed
    /// question needs its entry there too.
    @Test func everyQuestionIsTiedToItsCode() throws {
        let manifest = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "docs/faq/faq-code.json")
        let data = try Data(contentsOf: manifest)
        let json = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let entries = try #require(json["entries"] as? [String: [String: Any]])
        for entry in FAQ.entries {
            let code = entries[entry.question]?["code"] as? [String: String]
            #expect(code?.isEmpty == false, "No code listed for “\(entry.question)” in docs/faq/faq-code.json")
        }
        #expect(Set(entries.keys) == Set(FAQ.entries.map(\.question)))
    }

    /// Searching Settings for a question's own words finds it, so every new question can be found.
    @Test func searchFindsEveryQuestion() async {
        for entry in FAQ.entries {
            let found = await FAQSearch.shared.questions(for: entry.question)
            #expect(found.contains(entry.question), "\(entry.question)")
        }
    }

    /// Everyday words people would type find the screen-by-screen answers.
    @Test(arguments: [
        ("treadmill", "How do treadmill runs work?"),
        ("stationary bike", "Can I record a stationary bike or an indoor ride?"),
        ("mute", "What's in the run screen's ••• menu?"),
        ("dark mode", "How do I change to dark mode?"),
        ("color blind", "What does Color Blind do?"),
        ("version", "Which version of Wind Run do I have?"),
        ("waypoint intervals", "How do I set up waypoint intervals?"),
        ("share run", "Can I share a run?"),
        ("kilometers", "How do I change between miles and kilometers?"),
        ("stop plan", "How do I stop a plan?"),
        ("icon", "How do I change a workout's icon?"),
        ("chips", "What do the GPS, heart rate and steps chips mean?"),
        ("discard", "Can I throw a run away instead of saving it?"),
    ])
    func searchFindsScreenAnswers(query: String, question: String) async {
        let found = await FAQSearch.shared.questions(for: query)
        #expect(found.contains(question), "\(query) → \(found)")
    }
}
