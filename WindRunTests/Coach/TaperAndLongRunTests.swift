//
//  TaperAndLongRunTests.swift
//  WindRunTests
//

import Foundation
import Testing
@testable import WindRun

/// The taper before race day and the long-run limit (the owner, 2026-12-07 and 2026-12-08): 1 or 2 weeks of taper,
/// 2 for anything longer than a 10K, a taper week at half the last building week with no long run, and no training
/// long run past 20 mi, the rest going on the run after it.
@MainActor
struct TaperAndLongRunTests {
    static var calendar: Calendar { BuildPlannerTests.calendar }
    static var now: Date { BuildPlannerTests.now }

    static func fiftyK(taper: Int) -> BuildSettings {
        var settings = BuildPlannerTests.fiftyK()
        settings.taperWeeks = taper
        return settings
    }

    @Test func taperFollowsTheEvent() {
        #expect(BuildLimits.defaultTaperWeeks(forMeters: RaceDistance.fiveK) == 1)
        #expect(BuildLimits.defaultTaperWeeks(forMeters: RaceDistance.tenK) == 1)
        #expect(BuildLimits.defaultTaperWeeks(forMeters: RaceDistance.halfMarathon) == 2)
        #expect(BuildLimits.defaultTaperWeeks(forMeters: RaceDistance.marathon) == 2)
        #expect(BuildLimits.defaultTaperWeeks(forMeters: 50_000) == 2)
    }

    /// Plans saved before the choice keep their event week only.
    @Test func savedPlansKeepOneWeek() {
        #expect(BuildPlannerTests.fiftyK().taper == 1)
        var settings = Self.fiftyK(taper: 2)
        settings.hasEventDate = false
        #expect(settings.taper == 1)
    }

    @Test func newSetupPicksTheTaperFromTheEvent() {
        var answers = SavedBuildAnswers()
        answers.event = .marathon
        #expect(answers.settings(recent: nil, now: Self.now, calendar: Self.calendar).taper == 2)
        answers.event = .tenK
        #expect(answers.settings(recent: nil, now: Self.now, calendar: Self.calendar).taper == 1)
    }

    @Test func taperWeekIsHalfTheLastBuildingWeek() throws {
        let timeline = BuildPlanner.timeline(Self.fiftyK(taper: 2), now: Self.now, calendar: Self.calendar)
        #expect(timeline.weeks.count == 22)
        #expect(timeline.weeks[20].kind == .taper)
        #expect(timeline.weeks[21].kind == .goal)
        let lastBuilding = try #require(timeline.weeks.last { $0.kind == .building })
        #expect(lastBuilding.number == 19)
        #expect(abs(timeline.weeks[20].volume.meters - lastBuilding.volume.meters * BuildLimits.taperShare) < 0.01)
        #expect(abs(timeline.weeks[21].volume.meters - lastBuilding.volume.meters * BuildLimits.easyWeekShare) < 0.01)
        // One taper week: the event week alone.
        let one = BuildPlanner.timeline(Self.fiftyK(taper: 1), now: Self.now, calendar: Self.calendar)
        #expect(!one.weeks.contains { $0.kind == .taper })
    }

    /// A plan too short to build before it gets no taper week.
    @Test func shortPlanHasNoTaperWeek() {
        #expect(BuildPlanner.weekKind(2, count: 3, schedule: .standard, taperWeeks: 2) == .building)
        #expect(BuildPlanner.weekKind(3, count: 4, schedule: .standard, taperWeeks: 2) == .taper)
    }

    @Test func taperWeekHasNoLongRun() throws {
        let settings = Self.fiftyK(taper: 2)
        var state = BuildEngine.start(settings, runs: [], now: Self.now, calendar: Self.calendar)
        // A runner who does every run, so the plan reaches the taper week at full size.
        var allRuns: [CoachRun] = []
        for number in 1 ... 20 {
            allRuns += state.week(number)?.sessions.map {
                CoachRun(start: $0.date.addingTimeInterval(7 * 3_600), meters: $0.target.meters, climb: $0.target.climb, plannedSessionID: $0.id)
            } ?? []
            let next = state.planCalendar.start(of: number + 1, calendar: Self.calendar).addingTimeInterval(3_600)
            state = BuildEngine.refresh(state, runs: allRuns, now: next, calendar: Self.calendar)
        }
        let week = try #require(state.week(21))
        #expect(week.kind == .taper)
        #expect(!week.sessions.contains { $0.kind == .long })
        #expect(abs(BuildEngine.total(week.sessions).meters - week.target.meters) < 1)
        // The old long day is no bigger than the week's other runs.
        let biggest = week.sessions.map(\.target.meters).max() ?? 0
        let longDay = week.sessions.first { Weekday(of: $0.date, calendar: Self.calendar) == settings.longDay }
        #expect(abs((longDay?.target.meters ?? 0) - biggest) < 1)
    }

    @Test func longRunStopsAtTwentyMiles() {
        let saturday = BuildPlannerTests.day(3)
        var sessions = [
            BuildSession(date: BuildPlannerTests.day(-1), kind: .easy, target: WeekVolume(meters: 10_000)),
            BuildSession(date: saturday, kind: .long, target: WeekVolume(meters: 40_000, climb: 400)),
            BuildSession(date: BuildPlannerTests.day(4), kind: .easy, target: WeekVolume(meters: 8_000)),
        ]
        BuildPlanner.capLongRun(&sessions, calendar: Self.calendar)
        #expect(abs(sessions[1].target.meters - BuildLimits.longRunMaxMeters) < 0.01)
        #expect(abs(sessions[2].target.meters - (48_000 - BuildLimits.longRunMaxMeters)) < 0.01)
        #expect(sessions[2].followsLongRun == true)
        #expect(sessions[2].title == "Back-to-back run")
        #expect(sessions[0].target.meters == 10_000)
        #expect(abs(sessions.reduce(0) { $0 + $1.target.climb } - 400) < 0.01)
    }

    @Test func longRunUnderTheLimitStaysAsIs() {
        var sessions = [
            BuildSession(date: BuildPlannerTests.day(3), kind: .long, target: WeekVolume(meters: 30_000)),
            BuildSession(date: BuildPlannerTests.day(4), kind: .easy, target: WeekVolume(meters: 8_000)),
        ]
        BuildPlanner.capLongRun(&sessions, calendar: Self.calendar)
        #expect(sessions[0].target.meters == 30_000)
        #expect(sessions[1].followsLongRun == nil)
    }

    /// The run that carries the rest never grows past the long run.
    @Test func carrierNeverPassesTheLimit() {
        var sessions = [
            BuildSession(date: BuildPlannerTests.day(3), kind: .long, target: WeekVolume(meters: 52_000)),
            BuildSession(date: BuildPlannerTests.day(4), kind: .easy, target: WeekVolume(meters: 30_000)),
        ]
        BuildPlanner.capLongRun(&sessions, calendar: Self.calendar)
        #expect(abs(sessions[1].target.meters - BuildLimits.longRunMaxMeters) < 0.01)
        #expect(abs(sessions[0].target.meters - (82_000 - BuildLimits.longRunMaxMeters)) < 0.01)
    }

    /// A big week on three days: the plan's Saturday stops at 20 mi and Sunday carries the rest.
    @Test func bigWeekSplitsOverTwoDays() throws {
        var settings = BuildSettings(currentWeeklyMeters: 80_000, goal: BuildGoal(event: .fiftyK, date: BuildPlannerTests.day(60)), runDays: [.thursday, .saturday, .sunday])
        settings.taperWeeks = 1
        let state = BuildEngine.start(settings, runs: [], now: Self.now, calendar: Self.calendar)
        let week = try #require(state.week(1))
        let long = try #require(week.sessions.first { $0.kind == .long && $0.isToDo })
        #expect(abs(long.target.meters - BuildLimits.longRunMaxMeters) < 0.01)
        #expect(abs(BuildEngine.total(week.sessions).meters - week.target.meters) < 1)
        #expect(week.sessions.contains { $0.followsLongRun == true })
    }
}
