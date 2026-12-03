//
//  SpeedHandoffTests.swift
//  WindRunTests
//

import Foundation
import Testing
@testable import WindRun

/// Moving a plan between the coaches keeps its distance, target, dates and week number (the owner, 2026-11-30),
/// and the distance coach can run without an event date.
@MainActor
struct SpeedHandoffTests {
    static let calendar = SpeedGoalTests.calendar
    static let now = SpeedGoalTests.now

    static func day(_ offset: Int) -> Date {
        calendar.date(byAdding: .day, value: offset, to: now) ?? now
    }

    /// A half plan from a runner whose longest run is short of it.
    static func uncoveredHalf(now seconds: TimeInterval? = 1 * 3_600 + 55 * 60) -> BuildPlanState {
        var goal = SpeedGoal(
            distance: .halfMarathon, targetSeconds: 1 * 3_600 + 49 * 60, nowSeconds: seconds, exponent: 1.10, firstTime: true,
            level: .newer, hasRaceDate: false, startsWithBenchmark: seconds == nil, pacesRaisedAt: nil
        )
        goal.startedUncovered = true
        let settings = SpeedPlanSetup.settings(goal: goal, raceDate: nil, currentWeeklyMeters: 25_000, runDays: [.tuesday, .thursday, .sunday], longDay: .sunday, now: now, calendar: calendar)
        return BuildEngine.start(settings, runs: [], now: now, calendar: calendar)
    }

    @Test func suggestsTheDistanceCoachTwoWeeksIn() {
        let state = Self.uncoveredHalf()
        #expect(!SpeedHandoff.suggestsDistanceCoach(state, runs: []))
        // Two weeks on with no long runs run.
        let later = BuildEngine.refresh(state, runs: [], now: Self.day(15), calendar: Self.calendar)
        #expect(later.weeks.filter(\.closed).count >= 2)
        #expect(SpeedHandoff.suggestsDistanceCoach(later, runs: []))
        // Never again once declined.
        #expect(!SpeedHandoff.suggestsDistanceCoach(SpeedHandoff.declineDistanceCoach(later), runs: []))
        // Not for a runner who had covered the distance.
        var covered = later
        covered.settings.speed?.startedUncovered = false
        #expect(!SpeedHandoff.suggestsDistanceCoach(covered, runs: []))
    }

    @Test func switchingKeepsTheWeeks() {
        let state = BuildEngine.refresh(Self.uncoveredHalf(), runs: [], now: Self.day(15), calendar: Self.calendar)
        let switched = SpeedHandoff.switchToDistanceCoach(state, runs: [], now: Self.day(15), calendar: Self.calendar)
        #expect(switched.settings.speed == nil)
        #expect(switched.settings.pendingSpeed?.distance == .halfMarathon)
        #expect(switched.settings.pendingSpeed?.targetSeconds == state.settings.speed?.targetSeconds)
        #expect(switched.planCalendar == state.planCalendar)
        #expect(switched.planCalendar.number(on: Self.day(15), calendar: Self.calendar) == 3)
        #expect(switched.settings.goal.meters == SpeedDistance.halfMarathon.meters)
        #expect(switched.settings.goal.peakWeekMeters == BuildGoal.defaultPeak(forMeters: SpeedDistance.halfMarathon.meters))
        #expect(switched.settings.hasDate == false)
        #expect(switched.weeks.flatMap(\.sessions).filter { $0.status.isPlanned }.allSatisfy { $0.speedKind == nil })
    }

    @Test func handsBackOnceTheDistanceIsCovered() {
        let state = BuildEngine.refresh(Self.uncoveredHalf(), runs: [], now: Self.day(15), calendar: Self.calendar)
        var switched = SpeedHandoff.switchToDistanceCoach(state, runs: [], now: Self.day(15), calendar: Self.calendar)
        let short = [CoachRun(start: Self.day(16), meters: 12_000)]
        #expect(!SpeedHandoff.handBackIfCovered(&switched, runs: short, now: Self.day(16)))
        #expect(switched.settings.speed == nil)
        let long = [CoachRun(start: Self.day(20), meters: 16_200)]
        #expect(SpeedHandoff.handBackIfCovered(&switched, runs: long, now: Self.day(20)))
        #expect(switched.settings.speed?.distance == .halfMarathon)
        #expect(switched.settings.speed?.handedBackAt == Self.day(20))
        #expect(switched.settings.pendingSpeed == nil)
        #expect(switched.planCalendar == state.planCalendar)
        #expect(switched.settings.goal.peakWeekMeters == max(BuildLimits.floorMeters, switched.base.meters))
        // A run from before the plan doesn't count.
        var again = SpeedHandoff.switchToDistanceCoach(state, runs: [], now: Self.day(15), calendar: Self.calendar)
        #expect(!SpeedHandoff.handBackIfCovered(&again, runs: [CoachRun(start: Self.day(-30), meters: 21_000)], now: Self.day(16)))
    }

    @Test func noTimeAfterAHandBackStartsWithATrial() {
        let state = BuildEngine.refresh(Self.uncoveredHalf(now: nil), runs: [], now: Self.day(15), calendar: Self.calendar)
        var switched = SpeedHandoff.switchToDistanceCoach(state, runs: [], now: Self.day(15), calendar: Self.calendar)
        let runs = [CoachRun(start: Self.day(20), meters: 16_200)]
        SpeedHandoff.handBackIfCovered(&switched, runs: runs, now: Self.day(21))
        let next = BuildEngine.refresh(switched, runs: runs, now: Self.day(22), calendar: Self.calendar)
        let number = next.planCalendar.number(on: Self.day(22), calendar: Self.calendar)
        let kinds = next.week(number)?.sessions.compactMap(\.speedKind) ?? []
        #expect(kinds == [.benchmark])
    }

    @Test func distancePlanWithoutADate() {
        let settings = BuildSettings(
            currentWeeklyMeters: 20_000,
            goal: BuildGoal(event: .halfMarathon, date: Self.day(200)),
            runDays: [.tuesday, .thursday, .sunday]
        )
        #expect(settings.hasDate)
        let block = SpeedPlanSetup.blockSettings(settings, now: Self.now, calendar: Self.calendar)
        #expect(!block.hasDate)
        #expect(block.goal.date == SpeedPlanSetup.blockEndDate(now: Self.now, calendar: Self.calendar))
        let state = BuildEngine.start(block, runs: [], now: Self.now, calendar: Self.calendar)
        #expect(state.planCalendar.count == SpeedBlockPlanner.blockWeeks)
    }
}
