//
//  SpeedPlanTests.swift
//  WindRunTests
//

import Foundation
import Testing
@testable import WindRun

/// The Speed coach's engine: distances, times across distances, paces from fitness now (never from the goal), how
/// long a gain usually takes, the session ladders, the 8-week blocks and the handoff to the distance coach
/// (the owner, 2026-11-30).
@MainActor
struct SpeedPlanTests {
    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }()

    static let paces = TrainingPaces(now: 25 * 60, target: 23 * 60 + 20, distance: .fiveK, exponent: 1.07)

    static func effort(_ meters: Double, _ seconds: TimeInterval) -> SpeedEffort {
        SpeedEffort(meters: meters, seconds: seconds, date: .distantPast)
    }

    // MARK: - Distances

    @Test func distancesMatchTheDistanceCoach() {
        for distance in SpeedDistance.allCases {
            #expect(SpeedDistance(goalEvent: distance.goalEvent) == distance)
        }
        #expect(SpeedDistance(goalEvent: .fiftyK) == nil)
        #expect(SpeedDistance(goalEvent: .custom) == nil)
    }

    @Test func coveringADistance() {
        #expect(SpeedDistance.fiveK.isCovered(byLongestRun: 4_900))
        #expect(!SpeedDistance.tenK.isCovered(byLongestRun: 9_000))
        #expect(SpeedDistance.halfMarathon.isCovered(byLongestRun: 16_000))
        #expect(!SpeedDistance.halfMarathon.isCovered(byLongestRun: 15_000))
        #expect(SpeedDistance.marathon.isCovered(byLongestRun: 30_000))
        #expect(!SpeedDistance.marathon.isCovered(byLongestRun: 25_000))
    }

    @Test func trialsAndTapers() {
        #expect(SpeedDistance.tenK.benchmarkMeters == 10_000)
        #expect(SpeedDistance.marathon.benchmarkMeters == 5_000)
        #expect(SpeedDistance.fiveK.testMeters == 5_000)
        #expect(SpeedDistance.halfMarathon.testMeters == 10_000)
        #expect(SpeedDistance.allCases.map(\.taperWeeks) == [1, 1, 2, 3])
    }

    // MARK: - Times and paces

    @Test func riegelPrediction() {
        let tenK = SpeedPace.predict(Self.effort(5_000, 1_200), to: 10_000, exponent: 1.07)
        #expect(abs(tenK - 1_200 * pow(2, 1.07)) < 1e-6)
        #expect(SpeedPace.predict(Self.effort(0, 1_200), to: 10_000, exponent: 1.07) == 0)
        #expect(SpeedPace.exponent(for: .marathon) == 1.12)
        #expect(SpeedPace.exponent(for: .marathon, firstTime: true) == 1.15)
        #expect(SpeedPace.exponent(for: .halfMarathon, firstTime: true) == 1.10)
    }

    @Test func personalExponentNeedsThreeSpreadDistances() {
        let curve = [5_000.0, 10_000, 21_097.5].map { Self.effort($0, 1_200 * pow($0 / 5_000, 1.10)) }
        let fitted = SpeedPace.personalExponent(curve)
        #expect(fitted.map { abs($0 - 1.10) < 1e-6 } == true)
        #expect(SpeedPace.personalExponent(Array(curve.prefix(2))) == nil)
        // Three distances too close together say little about the curve.
        #expect(SpeedPace.personalExponent([Self.effort(5_000, 1_200), Self.effort(6_000, 1_460), Self.effort(8_000, 1_960)]) == nil)
        // A runner who fades hard is still kept inside the range.
        let fading = [5_000.0, 10_000, 21_097.5].map { Self.effort($0, 1_200 * pow($0 / 5_000, 1.35)) }
        #expect(SpeedPace.personalExponent(fading) == SpeedPace.personalExponentRange.upperBound)
    }

    @Test func planningExponentStaysSafe() {
        let quick = [5_000.0, 10_000, 21_097.5].map { Self.effort($0, 1_200 * pow($0 / 5_000, 1.04)) }
        #expect(SpeedPace.planningExponent(for: .marathon, efforts: quick) == 1.12)
        #expect(SpeedPace.planningExponent(for: .fiveK, efforts: quick) == 1.06)
        #expect(SpeedPace.planningExponent(for: .tenK, efforts: []) == 1.07)
    }

    @Test func currentTime() {
        #expect(SpeedPace.currentTime(for: .tenK, efforts: []) == nil)
        #expect(SpeedPace.currentTime(for: .fiveK, efforts: [Self.effort(5_000, 1_500)]) == 1_500)
        // The best prediction wins.
        let both = [Self.effort(5_000, 1_500), Self.effort(10_000, 2_900)]
        #expect(SpeedPace.currentTime(for: .tenK, efforts: both) == 2_900)
        #expect(abs(SpeedPace.improvement(now: 1_500, target: 1_400) - 100.0 / 1_500) < 1e-9)
        #expect(SpeedPace.improvement(now: 0, target: 1_400) == 0)
    }

    @Test func trainingPacesComeFromNow() {
        let paces = Self.paces
        #expect(abs(paces.fiveK - 300) < 1e-9)
        #expect(abs(paces.race - 300) < 1e-9)
        #expect(abs(paces.goal - 280) < 1e-9)
        #expect(paces.vo2max.contains(300))
        #expect(paces.hour > paces.fiveK)
        #expect(paces.threshold.lowerBound > paces.hour && paces.threshold.upperBound < paces.easy.lowerBound)
        #expect(abs(paces.easy.lowerBound - 384) < 1e-9 && abs(paces.easy.upperBound - 420) < 1e-9)
        #expect(paces.shortReps.upperBound < paces.fiveK)
    }

    @Test func goalPaceOnlyWhenItsClose() {
        // 300 to 290 s/km is 3.3% faster, inside a regular runner's first block; 280 is 6.7%, outside it.
        let close = TrainingPaces(now: 1_500, target: 1_450, distance: .fiveK, exponent: 1.07)
        #expect(close.usesGoalPace(level: .regular))
        #expect(!Self.paces.usesGoalPace(level: .regular))
        #expect(Self.paces.usesGoalPace(level: .newer) == false)
    }

    @Test func pacesRiseSlowly() {
        #expect(abs(TrainingPaces.raised(from: 1_500, to: 1_400, daysSinceLastRaise: 14) - 1_500 * 0.98) < 1e-9)
        #expect(abs(TrainingPaces.raised(from: 1_500, to: 1_400, daysSinceLastRaise: 28) - 1_500 * 0.98 * 0.98) < 1e-9)
        #expect(TrainingPaces.raised(from: 1_500, to: 1_490, daysSinceLastRaise: 3) == 1_490)
        #expect(TrainingPaces.raised(from: 1_500, to: 1_600, daysSinceLastRaise: 30) == 1_500)
    }

    // MARK: - How long it takes

    @Test func runnerLevels() {
        #expect(SpeedRunnerLevel.infer(monthsRunning: 6, hardRunsLast12Weeks: 5) == .newer)
        #expect(SpeedRunnerLevel.infer(monthsRunning: 36, hardRunsLast12Weeks: 0) == .newer)
        #expect(SpeedRunnerLevel.infer(monthsRunning: 18, hardRunsLast12Weeks: 2) == .regular)
        #expect(SpeedRunnerLevel.infer(monthsRunning: 30, hardRunsLast12Weeks: 8) == .trained)
    }

    @Test func blockGainsShrink() {
        let level = SpeedRunnerLevel.regular
        #expect(abs(level.blockGain(1) - 0.03) < 1e-9)
        #expect(abs(level.blockGain(2) - 0.015) < 1e-9)
        #expect(abs(level.blockGain(5) - 0.0075) < 1e-9)
        #expect(abs(level.blockGain(1, fast: true) - 0.04) < 1e-9)
    }

    @Test func blocksNeeded() {
        #expect(SpeedRunnerLevel.regular.blocksNeeded(for: 0) == 0)
        #expect(SpeedRunnerLevel.regular.blocksNeeded(for: -0.05) == 0)
        #expect(SpeedRunnerLevel.regular.blocksNeeded(for: 0.03) == 1)
        #expect(SpeedRunnerLevel.regular.blocksNeeded(for: 0.04) == 2)
        #expect(SpeedRunnerLevel.newer.blocksNeeded(for: 0.06, fast: true) == 1)
        #expect(SpeedRunnerLevel.trained.blocksNeeded(for: 0.5) == nil)
        // The fast end never takes longer than the typical one.
        for gain in stride(from: 0.01, through: 0.10, by: 0.01) {
            let typical = SpeedRunnerLevel.regular.blocksNeeded(for: gain) ?? 13
            let fast = SpeedRunnerLevel.regular.blocksNeeded(for: gain, fast: true) ?? 13
            #expect(fast <= typical)
        }
    }

    // MARK: - Sessions

    @Test func vo2maxWorkIsCapped() {
        let kind = SpeedSessionKind.vo2max
        for rung in 0 ..< SpeedLadder.rungCount(kind, distance: .fiveK) {
            let workout = SpeedLadder.workout(kind, rung: rung, distance: .fiveK, paces: Self.paces)
            #expect(workout.workSeconds <= SpeedLadder.maxVO2maxWorkSeconds)
        }
    }

    @Test func laddersHoldAtTheTop() {
        let top = SpeedLadder.workout(.threshold, rung: 99, distance: .tenK, paces: Self.paces)
        #expect(top.rung == SpeedLadder.rungCount(.threshold, distance: .tenK) - 1)
        let bottom = SpeedLadder.workout(.threshold, rung: -3, distance: .tenK, paces: Self.paces)
        #expect(bottom.rung == 0)
        let strides = SpeedLadder.workout(.strides, rung: 0, distance: .fiveK, paces: Self.paces)
        #expect(strides.groups[1].repeats == 4)
        #expect(strides.groups[1].steps[0].seconds == 15)
    }

    @Test func qualitySessionsWarmUpAndCoolDown() {
        for kind in [SpeedSessionKind.hills, .threshold, .tempo, .vo2max, .shortReps, .racePace, .test, .benchmark] {
            let workout = SpeedLadder.workout(kind, rung: 1, distance: .tenK, paces: Self.paces)
            #expect(workout.groups.first?.steps.first?.kind == .warmUp, "\(kind)")
            #expect(workout.groups.last?.steps.last?.kind == .coolDown, "\(kind)")
            #expect(kind.isQuality)
        }
        #expect(!SpeedSessionKind.easy.isQuality && !SpeedSessionKind.long.isQuality && !SpeedSessionKind.strides.isQuality)
    }

    @Test func raceAndGoalPace() {
        let race = SpeedLadder.workout(.racePace, rung: 0, distance: .fiveK, paces: Self.paces)
        #expect(race.groups[1].steps[0].pace?.contains(300) == true)
        let goal = SpeedLadder.workout(.racePace, rung: 0, distance: .fiveK, paces: Self.paces, goalPace: true)
        #expect(goal.groups[1].steps[0].pace?.contains(280) == true)
    }

    @Test func trialsRunTheirDistance() {
        let benchmark = SpeedLadder.workout(.benchmark, rung: 0, distance: .marathon, paces: Self.paces)
        #expect(benchmark.groups[1].steps[0].meters == 5_000)
        let test = SpeedLadder.workout(.test, rung: 0, distance: .halfMarathon, paces: Self.paces)
        #expect(test.groups[1].steps[0].meters == 10_000)
    }

    // MARK: - Blocks

    @Test func noRaceDateIsOneBlock() {
        let weeks = SpeedBlockPlanner.outline(distance: .fiveK, runDays: 4, hasRaceDate: false, totalWeeks: 20, needsBenchmark: false)
        #expect(weeks.count == 8)
        #expect(weeks.map(\.kind) == [.build, .build, .build, .easy, .build, .build, .build, .test])
        #expect(weeks.map(\.number) == Array(1 ... 8))
        #expect(weeks[3].quality.isEmpty)
        #expect(weeks[7].quality == [.test])
        // 5K leads with VO2max, alternating with short reps.
        #expect(weeks[0].quality == [.vo2max])
        #expect(weeks[1].quality == [.shortReps])
        #expect(weeks.allSatisfy { !$0.raceSpecific })
    }

    @Test func benchmarkWeekComesFirst() {
        let weeks = SpeedBlockPlanner.outline(distance: .halfMarathon, runDays: 3, hasRaceDate: false, totalWeeks: 8, needsBenchmark: true)
        #expect(weeks[0].kind == .benchmark)
        #expect(weeks[0].quality == [.benchmark])
    }

    @Test func handoverKeepsTheWeekNumber() {
        let weeks = SpeedBlockPlanner.outline(distance: .tenK, runDays: 3, hasRaceDate: false, totalWeeks: 8, needsBenchmark: false, firstWeekNumber: 3)
        #expect(weeks.first?.number == 3)
        #expect(weeks.last?.number == 10)
    }

    @Test func qualitySlotsByRunDays() {
        #expect(SpeedBlockPlanner.qualitySlots(runDays: 2, block: 1, buildWeekIndex: 0) == 1)
        #expect(SpeedBlockPlanner.qualitySlots(runDays: 2, block: 1, buildWeekIndex: 1) == 0)
        #expect(SpeedBlockPlanner.qualitySlots(runDays: 3, block: 2, buildWeekIndex: 1) == 1)
        #expect(SpeedBlockPlanner.qualitySlots(runDays: 4, block: 1, buildWeekIndex: 0) == 1)
        #expect(SpeedBlockPlanner.qualitySlots(runDays: 5, block: 2, buildWeekIndex: 0) == 2)
        #expect(SpeedBlockPlanner.qualitySlots(runDays: 1, block: 2, buildWeekIndex: 0) == 0)
    }

    @Test func marathonTapersToRaceDay() {
        let weeks = SpeedBlockPlanner.outline(distance: .marathon, runDays: 4, hasRaceDate: true, totalWeeks: 16, needsBenchmark: false)
        #expect(weeks.count == 16)
        #expect(weeks.suffix(3).allSatisfy { $0.kind == .taper })
        #expect(weeks.last?.quality == [.race])
        #expect(weeks[13].quality == [.racePace])
        // Week 9 starts block 2: two sessions, marathon pace first in the race-specific weeks.
        #expect(weeks[8].block == 2 && weeks[8].kind == .build)
        #expect(weeks[8].quality == [.marathonPace, .threshold])
        #expect(weeks.filter { $0.quality.contains(.test) }.count == 1)
    }

    @Test func raceSpecificWeeksPutRacePaceFirst() {
        let weeks = SpeedBlockPlanner.outline(distance: .tenK, runDays: 4, hasRaceDate: true, totalWeeks: 16, needsBenchmark: false)
        // 1 taper week, so race-specific work starts 6 weeks before it: week 10.
        #expect(!weeks[8].raceSpecific)
        #expect(weeks[9].raceSpecific)
        #expect(weeks[9].quality.first == .racePace)
        #expect(weeks.last?.quality == [.race])
    }

    @Test func laddersClimbOnlyWhenUsed() {
        let weeks = SpeedBlockPlanner.outline(distance: .fiveK, runDays: 4, hasRaceDate: false, totalWeeks: 8, needsBenchmark: false)
        let rungs = SpeedBlockPlanner.rungs(weeks)
        // VO2max falls in weeks 1, 3 and 6.
        #expect(rungs[1]?[.vo2max] == 0)
        #expect(rungs[3]?[.vo2max] == 1)
        #expect(rungs[6]?[.vo2max] == 2)
        #expect(rungs[2]?[.shortReps] == 0)
    }

    @Test func weeksToRaceDay() {
        let start = Date(timeIntervalSince1970: 1_796_083_200) // Tuesday 1 December 2026, 00:00 UTC
        let day: (Int) -> Date = { Self.calendar.date(byAdding: .day, value: $0, to: start) ?? start }
        #expect(SpeedBlockPlanner.weeks(from: start, to: start, calendar: Self.calendar) == 1)
        #expect(SpeedBlockPlanner.weeks(from: start, to: day(3), calendar: Self.calendar) == 1)
        #expect(SpeedBlockPlanner.weeks(from: start, to: day(56), calendar: Self.calendar) == 9)
        #expect(SpeedBlockPlanner.weeks(from: start, to: day(-7), calendar: Self.calendar) == 1)
    }

    // MARK: - Handoff

    @Test func suggestsTheDistanceCoach() {
        #expect(SpeedHandoff.suggestsDistanceCoach(weeksIn: 2, plannedLongMeters: 20_000, doneLongMeters: 14_000, stillBuildingDistance: true, declined: false))
        #expect(!SpeedHandoff.suggestsDistanceCoach(weeksIn: 1, plannedLongMeters: 20_000, doneLongMeters: 0, stillBuildingDistance: true, declined: false))
        #expect(!SpeedHandoff.suggestsDistanceCoach(weeksIn: 3, plannedLongMeters: 20_000, doneLongMeters: 17_000, stillBuildingDistance: true, declined: false))
        #expect(!SpeedHandoff.suggestsDistanceCoach(weeksIn: 3, plannedLongMeters: 20_000, doneLongMeters: 5_000, stillBuildingDistance: false, declined: false))
        #expect(!SpeedHandoff.suggestsDistanceCoach(weeksIn: 3, plannedLongMeters: 20_000, doneLongMeters: 5_000, stillBuildingDistance: true, declined: true))
    }
}
