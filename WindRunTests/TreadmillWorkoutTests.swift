//
//  TreadmillWorkoutTests.swift
//  Wind Run Tests
//

import Foundation
import HealthKit
import Testing
@testable import WindRun

/// Treadmill runs: a built-in workout with its own symbol, no GPS, and distance from the pedometer's steps.
@MainActor
struct TreadmillWorkoutTests {
    private let start = Date(timeIntervalSinceReferenceDate: 0)

    private func at(_ seconds: TimeInterval) -> Date {
        start.addingTimeInterval(seconds)
    }

    // MARK: - The workout

    @Test func treadmillIsABuiltInWorkoutAfterFreeRun() {
        let names = WorkoutChoice.builtIn.map(\.name)
        #expect(names.firstIndex(of: "Treadmill") == names.firstIndex(of: "Free Run").map { $0 + 1 })
        #expect(WorkoutChoice.treadmill.sport == .treadmill)
        #expect(WorkoutChoice.treadmill.type == .free)
        #expect(WorkoutChoice.treadmill.systemImage == "figure.run.treadmill")
    }

    @Test func treadmillUsesNoGPSButCountsAsRunning() {
        #expect(!WorkoutSport.treadmill.usesGPS)
        #expect(WorkoutSport.treadmill.isRun)
        #expect(WorkoutSport.running.isRun)
        #expect(!WorkoutSport.cycling.isRun)
        #expect(!WorkoutSport.hiking.isRun)
        for sport in WorkoutSport.allCases where sport != .treadmill { #expect(sport.usesGPS) }
        #expect(WorkoutSport.treadmill.openDisplayKind == .treadmill)
        #expect(DisplayLibrary.current.builtInScreen(for: .treadmill) == .treadmill)
    }

    @Test func olderVersionsReadATreadmillRunAsARun() {
        // Stored as text, so a version without treadmills still opens the run, as running.
        #expect(WorkoutSport(stored: "treadmill") == .treadmill)
        #expect(WorkoutSport(stored: "rowing") == .running)
    }

    @Test func healthSeesAnIndoorRun() {
        let configuration = WorkoutSport.treadmill.healthConfiguration
        #expect(configuration.activityType == .running)
        #expect(configuration.locationType == .indoor)
        #expect(WorkoutSport.running.healthConfiguration.locationType == .outdoor)
        #expect(WorkoutSport(configuration) == .treadmill)
        #expect(WorkoutSport(WorkoutSport.running.healthConfiguration) == .running)
        #expect(WorkoutSport(WorkoutSport.hiking.healthConfiguration) == .hiking)
        #expect(WorkoutSport(WorkoutSport.cycling.healthConfiguration) == .cycling)
    }

    // MARK: - The symbol is the treadmill's alone

    @Test func noTreadmillSymbolIsInThePicker() {
        let ids = Set(WorkoutSymbolGroup.all.flatMap(\.symbols))
        #expect(ids.isDisjoint(with: WorkoutSport.treadmillSymbols))
        #expect(WorkoutSymbolEntry.search("treadmill").flatMap(\.entries).allSatisfy { !WorkoutSport.treadmillSymbols.contains($0.id) })
    }

    @Test func onlyTreadmillWorkoutsGetTheTreadmillSymbol() {
        for name in ["Treadmill", "Treadmill run", "Dreadmill", "Hotel gym run", "Indoor miles"] {
            #expect(WorkoutIconMatcher.symbol(for: name, sport: .running) != WorkoutSport.treadmillSymbol)
        }
        #expect(WorkoutIconMatcher.symbol(for: "Hill reps", sport: .treadmill) == WorkoutSport.treadmillSymbol)
        // One picked before the symbol was kept for treadmills falls back to the workout's sport.
        for symbol in WorkoutSport.treadmillSymbols { #expect(WorkoutIcon.supported(symbol) == nil) }
        #expect(WorkoutIcon.supported("flame.fill") == "flame.fill")
    }

    @Test func aTreadmillWorkoutCantUseWaypoints() {
        var draft = WorkoutDraft(name: "Belt", main: .time(20 * 60))
        #expect(!draft.usesWaypoints)
        draft.main = .waypoint(WaypointEnd(name: "Waypoint", point: nil))
        #expect(draft.usesWaypoints)
        draft.main = .time(20 * 60)
        draft.cooldown = .waypoint(WaypointEnd(name: "Cooldown End", point: nil))
        #expect(draft.usesWaypoints)
    }

    // MARK: - Distance from steps

    @Test func pedometerMetersCountOnlyWhileRunning() {
        var log = FootstepLog(start: start)
        log.record(totalSteps: 30, totalMeters: 25, cadence: 180, at: at(10), counts: true)
        #expect(log.meters == 25)
        // Paused: the steps and meters are stepped over.
        log.record(totalSteps: 60, totalMeters: 50, cadence: 120, at: at(25), counts: false)
        #expect(log.meters == 25)
        log.record(totalSteps: 90, totalMeters: 75, cadence: 180, at: at(35), counts: true)
        #expect(log.meters == 50)
        #expect(log.samples.compactMap(\.meters).reduce(0, +) == 50)
        // The pedometer's total never goes backwards.
        log.record(totalSteps: 95, totalMeters: 70, cadence: 180, at: at(37), counts: true)
        #expect(log.meters == 50)
    }

    @Test func stepsWithoutMetersKeepNoMeters() {
        var log = FootstepLog(start: start)
        log.record(totalSteps: 30, cadence: 180, at: at(10), counts: true)
        #expect(log.meters == 0)
        #expect(log.samples.first?.meters == nil)
    }

    @Test func stepDistanceTakesOverFromAppleDistance() {
        let run = Run(sport: .treadmill, startDate: start)
        run.recordAppleDistance(40)
        #expect(run.distanceMeters == 40)
        #expect(run.distanceMethod == DistanceEstimator.appleMethod)
        run.recordStepDistance(30)
        // Never backwards.
        #expect(run.distanceMeters == 40)
        #expect(run.distanceMethod == DistanceEstimator.stepsMethod)
        run.recordStepDistance(55)
        #expect(run.distanceMeters == 55)
        // Apple's is still kept beside it, but no longer stands in.
        run.recordAppleDistance(80)
        #expect(run.distanceMeters == 55)
        #expect(run.appleDistanceMeters == 80)
    }

    @Test func savedStepCountsWithoutMetersStillDecode() throws {
        let old = #"[{"start":0,"end":10,"count":30}]"#.data(using: .utf8)!
        let samples = try JSONDecoder().decode([StepCountSample].self, from: old)
        #expect(samples.first?.meters == nil)
        #expect(samples.first?.count == 30)
    }

    // MARK: - Health and calories without a route

    @Test func healthGetsTheStepStretchesScaledToTheRun() {
        let steps = [
            StepCountSample(start: at(0), end: at(10), count: 30, meters: 25),
            StepCountSample(start: at(10), end: at(20), count: 30, meters: 25),
        ]
        let segments = HealthWorkout.stepSegments(steps, start: at(0), end: at(20), pauses: [], totalMeters: 60)
        #expect(segments.map(\.meters) == [30, 30])
        #expect(segments.first?.start == at(0))
    }

    @Test func withoutStepStretchesHealthGetsTheRunningSpreadByTime() {
        let pause = DateInterval(start: at(100), end: at(200))
        let segments = HealthWorkout.stepSegments([], start: at(0), end: at(300), pauses: [pause], totalMeters: 1_000)
        #expect(segments.count == 2)
        #expect(segments.map(\.meters) == [500, 500])
        #expect(segments.last?.start == at(200))
    }

    @Test func treadmillCaloriesComeFromTheStepsOnTheFlat() {
        let steps = [
            StepCountSample(start: at(0), end: at(60), count: 170, meters: 180),
            StepCountSample(start: at(60), end: at(120), count: 170, meters: 180),
        ]
        let legs = Run.treadmillEnergyLegs(steps: steps, meters: 400, seconds: 120)
        #expect(legs.count == 2)
        #expect(abs(legs.reduce(0) { $0 + $1.meters } - 400) < 0.001)
        #expect(legs.allSatisfy { $0.climb == 0 })
        #expect(Run.treadmillEnergyLegs(steps: [], meters: 400, seconds: 120) == [EnergyLeg(meters: 400, seconds: 120, climb: 0)])
        #expect(Run.treadmillEnergyLegs(steps: [], meters: 0, seconds: 120).isEmpty)
    }

    // MARK: - Search and the run screen

    @Test func searchingForRunsFindsTreadmillRuns() {
        #expect(WorkoutSearchFilter.sportMatches("treadmill", isA: "running"))
        #expect(WorkoutSearchFilter.sportMatches("treadmill", isA: "treadmill"))
        #expect(!WorkoutSearchFilter.sportMatches("running", isA: "treadmill"))
        #expect(!WorkoutSearchFilter.sportMatches("hiking", isA: "running"))
    }

    @Test func noStepCounterIsANoDistanceNotice() {
        let notices = ActiveRunView.notices(
            locationDenied: false, locationApproximate: false, status: .active, gps: .good,
            noStepDistance: true, heartRateStopped: false, goalReached: false
        )
        #expect(notices == [.noStepCounter])
        #expect(RunNotice.noStepCounter.meansNoDistance)
    }
}
