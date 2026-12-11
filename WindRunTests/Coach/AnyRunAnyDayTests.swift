//
//  AnyRunAnyDayTests.swift
//  WindRunTests
//

import Foundation
import Testing
@testable import WindRun

/// Any run, any day (the owner, 2026-12-08): "Do today" makes a later run today's workout, and "I ran this
/// elsewhere" counts a run Wind Run didn't record.
@MainActor
struct AnyRunAnyDayTests {
    static var calendar: Calendar { BuildPlannerTests.calendar }

    /// Monday 2 November 2026, the first day of the 50K plan's week 1, on Tuesdays, Wednesdays, Thursdays,
    /// Saturdays and Sundays.
    static let monday = BuildPlannerTests.day(5)

    static func at(_ day: Int, hour: Int = 9) -> Date {
        BuildPlannerTests.day(5 + day).addingTimeInterval(Double(hour) * 3_600)
    }

    static func session(_ day: Weekday, in state: BuildPlanState) throws -> BuildSession {
        try #require(state.week(1)?.sessions.first { Weekday(of: $0.date, calendar: calendar) == day })
    }

    func started() -> BuildPlanState {
        BuildEngine.start(BuildPlannerTests.fiftyK(), runs: [], now: Self.monday, calendar: Self.calendar)
    }

    @Test func doTodayMakesALaterRunTodaysWorkout() throws {
        let tuesday = Self.at(1)
        var state = BuildEngine.refresh(started(), runs: [], now: tuesday, calendar: Self.calendar)
        let todays = try Self.session(.tuesday, in: state)
        let long = try #require(state.week(1)?.sessions.first { $0.kind == .long })
        #expect(BuildEngine.canDoToday(long.id, state: state, now: tuesday, calendar: Self.calendar))
        #expect(!BuildEngine.canDoToday(todays.id, state: state, now: tuesday, calendar: Self.calendar))
        state = BuildEngine.doToday(long.id, state: state, runs: [], now: tuesday, calendar: Self.calendar)
        #expect(BuildEngine.todaysSessions(state, now: tuesday, calendar: Self.calendar).map(\.id) == [long.id])
        #expect(state.week(1)?.sessions.first { $0.id == todays.id }?.date == long.date)
        let week = try #require(state.week(1))
        #expect(week.sessions.map(\.date) == week.sessions.map(\.date).sorted())
    }

    @Test func doTodayOnARestDayJustMovesTheRun() throws {
        var state = started()
        let thursday = try Self.session(.thursday, in: state)
        state = BuildEngine.doToday(thursday.id, state: state, runs: [], now: Self.monday, calendar: Self.calendar)
        #expect(BuildEngine.todaysSessions(state, now: Self.monday, calendar: Self.calendar).map(\.id) == [thursday.id])
        #expect(state.week(1)?.sessions.count == 5)
    }

    @Test func aRunLoggedByHandTicksOffItsSession() throws {
        let tuesday = Self.at(1)
        var state = BuildEngine.refresh(started(), runs: [], now: tuesday, calendar: Self.calendar)
        let thursday = try Self.session(.thursday, in: state)
        state = BuildEngine.logRunElsewhere(thursday.id, meters: 5_500, state: state, runs: [], now: tuesday, calendar: Self.calendar)
        let logged = try #require(state.otherRuns?.first)
        #expect(state.otherRuns?.count == 1)
        #expect(logged.meters == 5_500)
        #expect(logged.plannedSessionID == thursday.id)
        // A later run done today counts today, and moves to today on its own.
        #expect(Self.calendar.isDate(logged.start, inSameDayAs: tuesday))
        #expect(logged.movedFrom == thursday.date)
        let todays = try #require(state.week(1)?.sessions.first { Weekday(of: $0.date, calendar: Self.calendar) == .tuesday && $0.id != thursday.id })
        #expect(todays.status == .planned)
        let week = try #require(state.week(1))
        #expect(week.sessions.first { $0.id == thursday.id }?.status == .done(runID: logged.id))
        #expect(abs(week.done.meters - 5_500) < 0.01)

        state = BuildEngine.removeRunElsewhere(logged.id, state: state, runs: [logged], now: tuesday, calendar: Self.calendar)
        #expect(state.otherRuns?.isEmpty == true)
        #expect(state.week(1)?.sessions.first { $0.id == thursday.id }?.status == .planned)
        #expect(state.week(1)?.sessions.first { $0.id == thursday.id }?.date == thursday.date)
        #expect(state.week(1)?.done.meters == 0)
    }

    /// Do today on Thursday's run, then a long run logged by hand: Thursday's run stays today's workout instead of
    /// being pushed to the long run's day, and taking the log back puts the long run on its own day again.
    @Test func loggingByHandLeavesOtherRunsWhereTheyAre() throws {
        let tuesday = Self.at(1)
        var state = BuildEngine.refresh(started(), runs: [], now: tuesday, calendar: Self.calendar)
        let thursday = try Self.session(.thursday, in: state)
        let long = try #require(state.week(1)?.sessions.first { $0.kind == .long })
        state = BuildEngine.doToday(thursday.id, state: state, runs: [], now: tuesday, calendar: Self.calendar)
        state = BuildEngine.logRunElsewhere(long.id, meters: 11_000, state: state, runs: [], now: tuesday, calendar: Self.calendar)
        let logged = try #require(state.otherRuns?.first)
        #expect(BuildEngine.todaysSessions(state, now: tuesday, calendar: Self.calendar).contains { $0.id == thursday.id })
        let moved = try #require(state.week(1)?.sessions.first { $0.id == thursday.id })
        #expect(Self.calendar.isDate(moved.date, inSameDayAs: tuesday))
        #expect(moved.status == .planned)

        state = BuildEngine.removeRunElsewhere(logged.id, state: state, runs: [logged], now: tuesday, calendar: Self.calendar)
        #expect(state.week(1)?.sessions.first { $0.id == long.id }?.date == long.date)
        #expect(state.week(1)?.sessions.first { $0.id == long.id }?.status == .planned)
        #expect(Self.calendar.isDate(try #require(state.week(1)?.sessions.first { $0.id == thursday.id }).date, inSameDayAs: tuesday))
    }

    /// A run from Tuesday logged on Thursday: Tuesday was missed, and now it's done on its own day.
    @Test func aMissedRunCanBeLoggedAfterwards() throws {
        let thursday = Self.at(3)
        var state = BuildEngine.refresh(started(), runs: [], now: thursday, calendar: Self.calendar)
        let tuesday = try Self.session(.tuesday, in: state)
        #expect(tuesday.status == .missed)
        state = BuildEngine.logRunElsewhere(tuesday.id, meters: 6_000, state: state, runs: [], now: thursday, calendar: Self.calendar)
        let logged = try #require(state.otherRuns?.first)
        #expect(Self.calendar.isDate(logged.start, inSameDayAs: tuesday.date))
        #expect(state.week(1)?.sessions.first { $0.id == tuesday.id }?.status == .done(runID: logged.id))
    }

    /// A Health run with no planned session behind it ticks off its day's run, like a Wind Run run would.
    @Test func aHealthRunCountsOnItsDay() throws {
        let tuesday = Self.at(1)
        var state = BuildEngine.refresh(started(), runs: [], now: tuesday, calendar: Self.calendar)
        let todays = try Self.session(.tuesday, in: state)
        let health = CoachRun(start: Self.at(1, hour: 7), meters: 7_000)
        state = BuildEngine.refresh(state, runs: [health], now: Self.at(1, hour: 10), calendar: Self.calendar)
        #expect(state.week(1)?.sessions.first { $0.id == todays.id }?.status == .done(runID: health.id))
    }
}
