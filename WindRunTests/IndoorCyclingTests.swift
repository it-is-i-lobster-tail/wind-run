//
//  IndoorCyclingTests.swift
//  Wind Run Tests
//

import Foundation
import HealthKit
import SwiftData
import Testing
@testable import WindRun

/// Indoor rides: no GPS, distance from a bike sensor or typed at the end, calories by time.
@MainActor
struct IndoorCyclingTests {
    private let container = WindRunSchema.makeContainer(inMemory: true)
    private let start = Date(timeIntervalSinceReferenceDate: 0)

    private func makeRide(wheelMeters: Double = 0, minutes: Double = 30, finished: Bool = true) -> Run {
        let ride = Run(sport: .indoorCycling, startDate: start)
        container.mainContext.insert(ride)
        if wheelMeters > 0 { ride.recordWheelDistance(wheelMeters, at: start.addingTimeInterval(60)) }
        if finished { ride.finish(at: start.addingTimeInterval(minutes * 60)) }
        return ride
    }

    private func makeDefaults() -> UserDefaults { UserDefaults(suiteName: UUID().uuidString)! }

    private func report(_ sensor: BikeSensorReport? = nil) -> RunSensorReport {
        RunSensorReport(heartRateOn: false, health: .allowed, heartRateSession: .off, stepsOn: false, motionAllowed: true,
                        barometerUsed: false, locationAllowed: false, preciseLocation: false, earbudsConnected: false, bikeSensor: sensor)
    }

    @Test func itIsARideWithNoGPS() {
        let sport = WorkoutSport.indoorCycling
        #expect(!sport.usesGPS && sport.isRide && !sport.isRun)
        #expect(WorkoutSport(stored: sport.rawValue) == sport)
        #expect(WorkoutChoice.open(sport) == .indoorCycling)
        #expect(DisplayLibrary.current.builtInScreen(for: sport) == .indoorCycling)
        // Every built-in display has its own id.
        #expect(Set([DisplayScreen.standard, .cycling, .hike, .treadmill, .indoorCycling].map(\.id)).count == 5)
    }

    @Test func healthSeesAnIndoorRide() throws {
        let configuration = WorkoutSport.indoorCycling.healthConfiguration
        #expect(configuration.activityType == .cycling)
        #expect(configuration.locationType == .indoor)
        #expect(WorkoutSport(configuration) == .indoorCycling)
        #expect(WorkoutSport(WorkoutSport.cycling.healthConfiguration) == .cycling)
        #expect(WorkoutSport.indoorCycling.healthDistanceType == HKQuantityType(.distanceCycling))
        let workout = try #require(HealthWorkout(makeRide(wheelMeters: 9_000)))
        #expect(abs(workout.distance.reduce(0) { $0 + $1.meters } - 9_000) < 0.001)
        #expect(workout.route.isEmpty)
    }

    @Test func aTypedDistanceKeepsTheSensorsBesideIt() {
        let ride = makeRide(wheelMeters: 9_000)
        ride.saveSensorReport(report(BikeSensorReport(wasHeard: true, wheelMeters: 9_000)))
        ride.setTreadmillDistance(10_000)
        #expect(ride.distanceMeters == 10_000)
        #expect(ride.treadmillEstimate == 9_000)
        #expect(ride.distanceMethod == DistanceEstimator.indoorRideEnteredMethod)
        ride.setTreadmillDistance(9_000)
        #expect(ride.distanceMethod == DistanceEstimator.wheelMethod)
    }

    @Test func itAsksUntilTheSensorMatchesThreeTimesApartFromTreadmills() {
        let defaults = makeDefaults()
        let ride = makeRide(wheelMeters: 9_000)
        #expect(TreadmillDistanceCheck.asks(after: ride, in: defaults))
        for _ in 1...3 { TreadmillDistanceCheck.answered(entered: 9_100, estimate: 9_000, for: .indoorCycling, in: defaults) }
        #expect(!TreadmillDistanceCheck.asks(after: ride, in: defaults))
        #expect(TreadmillDistanceCheck.asks(in: defaults))
        // Outdoors never asks.
        #expect(!TreadmillDistanceCheck.asks(after: Run(sport: .cycling, startDate: start), in: defaults))
    }

    @Test func aRideNothingMeasuredAlwaysAsksAndLeavesTheCount() {
        let defaults = makeDefaults()
        for _ in 1...3 { TreadmillDistanceCheck.answered(entered: 9_000, estimate: 9_000, for: .indoorCycling, in: defaults) }
        TreadmillDistanceCheck.answered(entered: 12_000, estimate: 0, for: .indoorCycling, in: defaults)
        #expect(TreadmillDistanceCheck.matches(for: .indoorCycling, in: defaults) == 3)
        #expect(TreadmillDistanceCheck.asks(after: makeRide(), in: defaults))
    }

    @Test func caloriesGoByTimeWithOrWithoutDistance() throws {
        let still = try #require(makeRide(minutes: 60).calorieEstimate)
        let moving = try #require(makeRide(wheelMeters: 30_000, minutes: 60).calorieEstimate)
        #expect(abs(still.perKilogram - 5.8) < 0.001)
        #expect(still.perKilogram == moving.perKilogram)
    }

    @Test func aRideTheAppWasClosedInStillHasAnEnd() {
        let ride = makeRide(finished: false)
        #expect(ride.lastRecordedDate == nil)
        var report = self.report()
        report.recordedUntil = start.addingTimeInterval(600)
        ride.saveSensorReport(report)
        #expect(ride.lastRecordedDate == start.addingTimeInterval(600))
    }

    @Test func aRideWithNoDistanceIsntAMistake() {
        let ride = makeRide(finished: false)
        #expect(ActiveRunView.looksStartedByMistake(ride, at: start.addingTimeInterval(20)))
        #expect(!ActiveRunView.looksStartedByMistake(ride, at: start.addingTimeInterval(120)))
    }

    @Test func itsSensorsLeaveOutGPSAndClimb() {
        let ride = makeRide(wheelMeters: 9_000)
        ride.saveSensorReport(report(BikeSensorReport(wasHeard: true, wheelMeters: 9_000)))
        let ids = RunSensorRules.rows(ride.sensorFacts, now: SensorSetup()).map(\.id)
        #expect(ids == [.heartRate, .bikeSensor])
    }

    @Test func searchFindsItAsARideAndByName() {
        #expect(WorkoutSearchFilter.sportMatches("indoorcycling", isA: "cycling"))
        #expect(!WorkoutSearchFilter.sportMatches("cycling", isA: "indoorcycling"))
        #expect(WorkoutSearchFilter.sport("indoorcycling").label == "Indoor Cycling")
        for words in ["indoor rides", "stationary bike", "indoor cycling"] {
            #expect(WorkoutSearchEngine.parse(words).filters == [.sport("indoorcycling")], "\(words)")
        }
    }

    @Test func itsDisplayReadsSpeedAndPedalCadence() {
        let ride = RunSnapshot.sample(unit: .kilometers, sport: .indoorCycling)
        #expect(ride.sport == .indoorCycling)
        #expect(DisplayMetric.currentPace.reading(ride).label == "CURRENT SPEED")
        #expect(DisplayMetric.cyclingCadence.reading(ride).value == "88")
    }
}
