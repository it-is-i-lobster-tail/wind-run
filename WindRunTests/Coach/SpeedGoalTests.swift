//
//  SpeedGoalTests.swift
//  WindRunTests
//

import Foundation
import Testing
@testable import WindRun

/// A Speed plan on the distance coach's weeks: mileage held, the block's quality sessions on the right runs, the
/// last day a race or a time trial, and time trials moving the paces (the owner, 2026-11-30).
@MainActor
struct SpeedGoalTests {
    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }()

    /// Tuesday 1 December 2026, 09:00 UTC.
    static let now = Date(timeIntervalSince1970: 1_796_115_600)

    static func goal(now seconds: TimeInterval? = 52 * 60 + 18, raceDate: Bool = false) -> SpeedGoal {
        SpeedGoal(
            distance: .tenK, targetSeconds: 48 * 60 + 30, nowSeconds: seconds, exponent: 1.07, firstTime: false,
            level: .regular, hasRaceDate: raceDate, startsWithBenchmark: seconds == nil, pacesRaisedAt: nil
        )
    }

    static func state(_ goal: SpeedGoal, raceDate: Date? = nil, runDays: [Weekday] = [.tuesday, .thursday, .saturday, .sunday]) -> BuildPlanState {
        let settings = SpeedPlanSetup.settings(goal: goal, raceDate: raceDate, currentWeeklyMeters: 30_000, runDays: runDays, longDay: .sunday, now: now, calendar: calendar)
        return BuildEngine.start(settings, runs: [], now: now, calendar: calendar)
    }

    @Test func noRaceDateIsOneBlock() {
        let state = Self.state(Self.goal())
        #expect(state.planCalendar.count == SpeedBlockPlanner.blockWeeks)
        #expect(state.settings.speed?.hasRaceDate == false)
        // The last day is the block's 10 km time trial.
        #expect(state.settings.goal.meters == SpeedDistance.tenK.testMeters)
        #expect(state.settings.goal.event == .tenK)
    }

    @Test func mileageIsHeld() {
        let settings = SpeedPlanSetup.settings(goal: Self.goal(), raceDate: nil, currentWeeklyMeters: 30_000, runDays: [.tuesday, .sunday], longDay: .sunday, now: Self.now, calendar: Self.calendar)
        #expect(settings.goal.peakWeekMeters == 30_000)
        #expect(settings.goal.peakWeekClimbMeters == 0)
        let low = SpeedPlanSetup.settings(goal: Self.goal(), raceDate: nil, currentWeeklyMeters: 0, runDays: [.tuesday, .sunday], longDay: .sunday, now: Self.now, calendar: Self.calendar)
        #expect(low.goal.peakWeekMeters == BuildLimits.floorMeters)
    }

    @Test func firstWeekGetsAQualitySession() {
        let state = Self.state(Self.goal())
        let week = state.weeks.first
        let quality = week?.sessions.compactMap(\.speedKind) ?? []
        // 4 run days in block 1: one session, and a 10K leads with threshold.
        #expect(quality == [.threshold])
        #expect(week?.sessions.allSatisfy { $0.practice == nil } == true)
        // Never on the long run or the day next to it.
        let long = week?.sessions.first { $0.kind == .long }
        let session = week?.sessions.first { $0.speedKind != nil }
        if let long, let session {
            let gap = abs(Self.calendar.dateComponents([.day], from: long.date, to: session.date).day ?? 0)
            #expect(gap > 1)
        }
    }

    @Test func noTimeMeansASpeedTrialFirst() {
        let state = Self.state(Self.goal(now: nil))
        let kinds = state.weeks.first?.sessions.compactMap(\.speedKind) ?? []
        #expect(kinds == [.benchmark])
        // Trials go on the long run.
        #expect(state.weeks.first?.sessions.first { $0.speedKind == .benchmark }?.kind == .long)
        #expect(state.settings.speed?.paces == nil)
    }

    @Test func lastDayIsTheTrialOrTheRace() {
        let event = BuildSession(date: Self.now, kind: .event, target: WeekVolume(meters: 10_000, climb: 0))
        #expect(Self.goal().workout(for: event)?.kind == .test)
        #expect(Self.goal(raceDate: true).workout(for: event)?.kind == .race)
        var easy = BuildSession(date: Self.now, kind: .easy, target: WeekVolume(meters: 6_000, climb: 0))
        #expect(Self.goal().workout(for: easy) == nil)
        easy.speedKind = .vo2max
        easy.speedRung = 2
        #expect(Self.goal().workout(for: easy)?.rung == 2)
        easy.easyInstead = true
        #expect(Self.goal().workout(for: easy) == nil)
    }

    @Test func raceDatePlanTapers() {
        let race = Self.calendar.date(byAdding: .day, value: 7 * 15, to: Self.now) ?? Self.now
        let state = Self.state(Self.goal(raceDate: true), raceDate: race)
        #expect(state.settings.speed?.hasRaceDate == true)
        #expect(state.settings.goal.meters == SpeedDistance.tenK.meters)
        #expect(state.planCalendar.count >= 15)
    }

    @Test func benchmarkSetsTheTimeNow() {
        var goal = Self.goal(now: nil)
        let id = UUID()
        goal.count(trial: .benchmark, sessionID: id, seconds: 52 * 60, meters: 10_000, on: Self.now, calendar: Self.calendar)
        #expect(abs((goal.nowSeconds ?? 0) - 52 * 60) < 1e-6)
        #expect(goal.paces != nil)
        // Each trial counts once.
        goal.count(trial: .benchmark, sessionID: id, seconds: 40 * 60, meters: 10_000, on: Self.now, calendar: Self.calendar)
        #expect(abs((goal.nowSeconds ?? 0) - 52 * 60) < 1e-6)
    }

    @Test func benchmarkAtAnotherDistanceIsCarried() {
        var goal = Self.goal(now: nil)
        goal.distance = .halfMarathon
        goal.count(trial: .benchmark, sessionID: UUID(), seconds: 25 * 60, meters: 5_000, on: Self.now, calendar: Self.calendar)
        let expected = SpeedPace.predict(SpeedEffort(meters: 5_000, seconds: 25 * 60, date: Self.now), to: SpeedDistance.halfMarathon.meters, exponent: 1.07)
        #expect(abs((goal.nowSeconds ?? 0) - expected) < 1e-6)
    }

    @Test func testRaisesPacesSlowly() {
        var goal = Self.goal(now: 3_000)
        goal.pacesRaisedAt = Self.now
        let later = Self.calendar.date(byAdding: .day, value: 14, to: Self.now) ?? Self.now
        goal.count(trial: .test, sessionID: UUID(), seconds: 2_700, meters: 10_000, on: later, calendar: Self.calendar)
        #expect(abs((goal.nowSeconds ?? 0) - 3_000 * 0.98) < 1e-6)
        #expect(goal.pacesRaisedAt == later)
        // A slower test doesn't move them back.
        goal.count(trial: .test, sessionID: UUID(), seconds: 3_300, meters: 10_000, on: later, calendar: Self.calendar)
        #expect(abs((goal.nowSeconds ?? 0) - 3_000 * 0.98) < 1e-6)
    }

    @Test func stepsChangeOnlyWithTheSession() {
        let paces = Self.goal().paces
        let a = SpeedLadder.workout(.threshold, rung: 1, distance: .tenK, paces: paces)
        let b = SpeedLadder.workout(.threshold, rung: 1, distance: .tenK, paces: paces)
        #expect(a.signature == b.signature)
        #expect(a.signature != SpeedLadder.workout(.threshold, rung: 2, distance: .tenK, paces: paces).signature)
        #expect(a.signature != SpeedLadder.workout(.threshold, rung: 1, distance: .tenK, paces: Self.goal(now: 50 * 60).paces).signature)
        #expect(a.mainPace == paces?.threshold)
        #expect(SpeedLadder.workout(.hills, rung: 0, distance: .tenK, paces: nil).mainPace == nil)
    }

    @Test func oldPlansStillRead() throws {
        // A distance plan saved before Speed plans has no speed fields.
        var state = Self.state(Self.goal())
        state.settings.speed = nil
        let data = try JSONEncoder().encode(state)
        let decoded = try JSONDecoder().decode(BuildPlanState.self, from: data)
        #expect(decoded.settings.speed == nil)
        #expect(!decoded.settings.isSpeed)
    }
}
