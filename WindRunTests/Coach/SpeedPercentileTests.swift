//
//  SpeedPercentileTests.swift
//  WindRunTests
//

import Foundation
import Testing
@testable import WindRun

/// The "how good is that time" comparison: the published tables, the age shift, the words for each place, and the
/// data credits that go with them behind the info button, in the FAQ and in the terms (the owner, 2026-12-01).
@MainActor
struct SpeedPercentileTests {
    @Test func everyTableRunsFastestToSlowest() {
        for distance in SpeedDistance.allCases {
            for sex in [nil, FinisherSex.woman, .man] {
                let table = FinisherPercentiles.table(distance, sex: sex)
                #expect(table.count == FinisherPercentiles.fastestShares.count)
                #expect(zip(table, table.dropFirst()).allSatisfy { $0 < $1 }, "\(distance) \(String(describing: sex))")
            }
        }
    }

    @Test func tableTimesReadBackAsTheirShare() {
        // 34:37 is the everyone 5K median; 25:20 is the fastest 10%.
        #expect(abs(FinisherPercentiles.fasterThan(34 * 60 + 37, distance: .fiveK) - 50) < 0.001)
        #expect(abs(FinisherPercentiles.fasterThan(25 * 60 + 20, distance: .fiveK) - 90) < 0.001)
        // The men's marathon median, 4:14:29.
        #expect(abs(FinisherPercentiles.fasterThan(4 * 3600 + 14 * 60 + 29, distance: .marathon, sex: .man) - 50) < 0.001)
    }

    @Test func fasterTimesBeatMoreFinishers() {
        for distance in SpeedDistance.allCases {
            let median = FinisherPercentiles.table(distance, sex: nil)[5]
            #expect(FinisherPercentiles.fasterThan(median * 0.9, distance: distance) > FinisherPercentiles.fasterThan(median, distance: distance))
        }
    }

    @Test func farOffTheTablesStaysInRange() {
        #expect(FinisherPercentiles.fasterThan(10 * 60, distance: .fiveK) == 99.5)
        #expect(FinisherPercentiles.fasterThan(3 * 3600, distance: .fiveK) == 1)
        #expect(FinisherPercentiles.fasterThan(0, distance: .tenK) == 1)
    }

    @Test func seconds() {
        #expect(FinisherPercentiles.seconds("34:37") == 2_077)
        #expect(FinisherPercentiles.seconds("1:02:08") == 3_728)
    }

    @Test func ageFactorFollowsTheBands() {
        #expect(abs(FinisherPercentiles.ageFactor(.fiveK, sex: .man, age: 34.5) - 0.954) < 1e-9)
        #expect(FinisherPercentiles.ageFactor(.fiveK, sex: .man, age: 10) == 0.821)
        #expect(FinisherPercentiles.ageFactor(.fiveK, sex: .woman, age: 90) == 1.229)
        #expect(abs(FinisherPercentiles.ageFactor(.marathon, sex: nil, age: 39.5) - 0.982) < 1e-9)
        // Halfway between two band middles is halfway between their factors.
        let between = FinisherPercentiles.ageFactor(.halfMarathon, sex: .woman, age: 44.5)
        #expect(abs(between - (0.982 + 1.015) / 2) < 1e-9)
        // Everyone is the mean of women and men.
        #expect(abs(FinisherPercentiles.ageFactor(.tenK, sex: nil, age: 26) - (0.909 + 0.928) / 2) < 1e-9)
    }

    @Test func olderRunnersPlaceHigherForTheSameTime() {
        let time: TimeInterval = 30 * 60
        let young = FinisherPercentiles.fasterThan(time, distance: .fiveK, sex: .man, age: 30)
        let older = FinisherPercentiles.fasterThan(time, distance: .fiveK, sex: .man, age: 70)
        let everyone = FinisherPercentiles.fasterThan(time, distance: .fiveK)
        #expect(older > young)
        #expect(older > everyone)
    }

    @Test func ageBands() {
        #expect(FinisherPercentiles.ageBand(18) == "18 to 19")
        #expect(FinisherPercentiles.ageBand(19) == "18 to 19")
        #expect(FinisherPercentiles.ageBand(20) == "20 to 24")
        #expect(FinisherPercentiles.ageBand(37) == "35 to 39")
        #expect(FinisherPercentiles.ageBand(80) == "80 and over")
    }

    @Test func tiers() {
        #expect(FinisherTier(fasterThan: 1) == .finishingStrong)
        #expect(FinisherTier(fasterThan: 49.9) == .finishingStrong)
        #expect(FinisherTier(fasterThan: 50) == .aheadOfThePack)
        #expect(FinisherTier(fasterThan: 84) == .frontOfTheField)
        #expect(FinisherTier(fasterThan: 95) == .competitive)
        #expect(FinisherTier(fasterThan: 99) == .podiumContender)
        #expect(FinisherTier(fasterThan: 99.5) == .eliteAmateur)
        #expect(Set(FinisherTier.allCases.map(\.label)).count == FinisherTier.allCases.count)
    }

    // MARK: - Credits

    @Test func sourcesAreSecureLinks() {
        #expect(!FinisherDataSources.all.isEmpty)
        #expect(FinisherDataSources.all.allSatisfy { $0.url.scheme == "https" && !$0.detail.isEmpty })
        #expect(Set(FinisherDataSources.all.map(\.id)).count == FinisherDataSources.all.count)
    }

    /// Every source behind the tables is credited in Settings › FAQ, with its link.
    @Test func faqCreditsEverySource() {
        let credited = Set(FAQ.entries.flatMap(\.sources).map(\.url))
        for source in FinisherDataSources.all {
            #expect(credited.contains(source.url), "\(source.name)")
        }
    }

    /// The terms name where the comparison data comes from.
    @Test func termsNameTheSources() throws {
        let section = try #require(LegalDocument.termsAndConditions.sections.first { $0.heading == "Race Comparisons" })
        #expect(section.body.contains("RunRepeat"))
        #expect(section.body.contains("Brian Rock"))
        #expect(section.body.contains("not affiliated"))
    }

    /// The privacy policy says what happens to the birthday and sex the comparison can use.
    @Test func privacyCoversAgeAndSex() throws {
        let policy = LegalDocument.privacyPolicy
        let section = try #require(policy.sections.first { $0.heading == "Age and Sex for Race Comparisons" })
        #expect(section.body.contains("Apple Health"))
        #expect(section.body.contains("kept only on your iPhone"))
        let health = try #require(policy.sections.first { $0.heading == "Apple Health" })
        #expect(health.body.contains("date of birth and sex"))
    }
}
