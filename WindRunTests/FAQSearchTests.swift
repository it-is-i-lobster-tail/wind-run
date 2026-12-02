//
//  FAQSearchTests.swift
//  Wind Run Tests
//

import Foundation
import Testing
@testable import WindRun

/// The Settings and FAQ search: how words are matched and ranked, and that every setting can be found.
struct FAQSearchTests {
    private let documents = [
        FAQSearch.Document(question: "Pace", title: ["pace", "callout"], answer: ["coach", "split"]),
        FAQSearch.Document(question: "Coach", title: ["coach", "plan"], answer: ["pace"]),
        FAQSearch.Document(question: "Cadence", title: ["step", "cadence"], answer: ["pace"]),
    ]

    private func rank(_ text: String, typos: Bool = false) -> [String] {
        let words = text.split(separator: " ").map { FAQSearch.Word(forms: [String($0)]) }
        return FAQSearch.rank(words, in: documents, allowingTypos: typos)
    }

    @Test("A half-typed last word finds the words it starts, from 2 letters")
    func lastWordIsCompleted() {
        #expect(rank("coa") == ["Coach"])
        #expect(rank("ca") == ["Pace", "Cadence"])
        #expect(rank("c").isEmpty)
    }

    @Test("Earlier words need 3 letters to count as the start of a word")
    func earlierWordsNeedThreeLetters() {
        #expect(rank("ca pace").isEmpty)
        #expect(rank("cad pace") == ["Cadence"])
    }

    @Test("A word only in an answer drops out when another question has it in the question itself")
    func onlyCloseMatchesAreShown() {
        #expect(rank("coach") == ["Coach"])
        #expect(rank("pace") == ["Pace"])
        #expect(rank("split") == ["Pace"])
    }

    @Test("Whole words rank above partial ones")
    func wholeWordsRankFirst() {
        let documents = [
            FAQSearch.Document(question: "Runner", title: ["runner"], answer: []),
            FAQSearch.Document(question: "Run", title: ["run"], answer: []),
        ]
        #expect(FAQSearch.rank([FAQSearch.Word(forms: ["run"])], in: documents, allowingTypos: false) == ["Run", "Runner"])
    }

    @Test("A typo counts only when allowed and only in words of 5 or more letters")
    func typosAreAFallback() {
        #expect(rank("cadense").isEmpty)
        #expect(rank("cadense", typos: true) == ["Cadence"])
        #expect(rank("coachh", typos: true) == ["Coach"])
        #expect(rank("pcae", typos: true).isEmpty)
    }

    @Test("The real FAQ finds questions from a few letters and from a typo")
    func realFAQ() async {
        let partial = await FAQSearch.shared.questions(for: "auto")
        #expect(partial.first == "What does auto-pause do?")
        let typo = await FAQSearch.shared.questions(for: "calroies")
        #expect(typo.first == "How are calories worked out?")
        let history = await FAQSearch.shared.questions(for: "export")
        #expect(history.contains("Can I export my runs?"))
    }

    private func settings(_ text: String) async -> [Setting] {
        await FAQSearch.shared.settings(for: text).compactMap(Setting.init(rawValue:))
    }

    @Test("Every setting is found by its own name, and by words on its page or in what it does")
    func settingsSearch() async {
        for setting in Setting.allCases {
            let found = await settings(setting.title)
            #expect(found.contains(setting), "\(setting.title): \(found)")
        }
        #expect(await settings("dark").first == .appearance)
        #expect(await settings("unit").first == .units)
        #expect(await settings("icloud").first == .iCloudSync)
        #expect(await settings("cadense").first == .steps)
        #expect(await settings("zzzz").isEmpty)
    }

    @Test("Everyday words find settings whose names don't use them")
    func settingsSearchWords() async {
        #expect(await settings("km").first == .units)
        #expect(await settings("pounds").first == .bodyWeight)
        #expect(await settings("csv").first == .exportRuns)
        let buzz = await settings("vibrate")
        #expect(buzz.contains(.buzzOn) && buzz.contains(.buzzPattern))
    }

    @Test("Each setting's page path starts at the top of Settings")
    func pagePaths() {
        #expect(SettingsPage.sensorCheck.path == "Health & Motion › Check Sensors")
        #expect(SettingsPage.yourData.path == "Your Data")
        #expect(Setting.startingPoint.destination == .startingPoint)
        #expect(Setting.colorBlind.destination == .appearance)
    }

    @Test("Search results keep the order the search found them in")
    func entriesKeepOrder() {
        let questions = ["What does auto-pause do?", "What is Wind Run?", "Not a question"]
        #expect(FAQ.entries(for: questions).map(\.question) == Array(questions.prefix(2)))
    }
}

extension FAQSearchTests {
    @Test("One word no question has finds nothing, rather than a guess")
    func oneUnknownWordFindsNothing() async {
        #expect(await FAQSearch.shared.questions(for: "zzqx").isEmpty)
    }
}
