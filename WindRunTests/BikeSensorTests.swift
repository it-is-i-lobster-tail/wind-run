//
//  BikeSensorTests.swift
//  Wind Run Tests
//

import CoreLocation
import Foundation
import SwiftData
import Testing
@testable import WindRun

/// Reading a Bluetooth speed and cadence sensor's packets.
struct CyclingSensorPacketTests {
    @Test func aWheelAndCrankPacketIsReadLittleEndian() throws {
        let data = Data([0x03, 0x78, 0x56, 0x34, 0x12, 0x00, 0x04, 0x02, 0x01, 0x00, 0x08])
        let packet = try #require(CyclingSensorPacket(data))
        #expect(packet.wheel == .init(turns: 0x1234_5678, eventTime: 1024))
        #expect(packet.crank == .init(turns: 0x0102, eventTime: 2048))
    }

    @Test func eachHalfCanComeAlone() throws {
        let wheel = try #require(CyclingSensorPacket(Data([0x01, 1, 0, 0, 0, 0, 4])))
        #expect(wheel == CyclingSensorPacket(wheel: .init(turns: 1, eventTime: 1024)))
        let crank = try #require(CyclingSensorPacket(Data([0x02, 7, 0, 0, 4])))
        #expect(crank == CyclingSensorPacket(crank: .init(turns: 7, eventTime: 1024)))
        #expect(CyclingSensorPacket(Data([0x00])) == CyclingSensorPacket())
    }

    @Test func aPacketShorterThanItsFlagsSayIsRefused() {
        #expect(CyclingSensorPacket(Data()) == nil)
        let whole: [UInt8] = [0x03, 1, 0, 0, 0, 0, 4, 7, 0, 0, 4]
        for length in 1..<whole.count {
            #expect(CyclingSensorPacket(Data(whole.prefix(length))) == nil, "\(length) bytes")
        }
        #expect(CyclingSensorPacket(Data(whole + [9, 9])) != nil)
    }

    @Test func aSliceOfDataIsReadFromItsOwnStart() {
        let data = Data([0xFF, 0xFF, 0x02, 7, 0, 0, 4]).dropFirst(2)
        #expect(CyclingSensorPacket(data)?.crank?.turns == 7)
    }
}

/// Speed, distance and cadence from those packets.
struct CyclingSensorTrackerTests {
    private static let start = Date(timeIntervalSinceReferenceDate: 0)
    private var tracker = CyclingSensorTracker()

    private func at(_ seconds: TimeInterval) -> Date { Self.start.addingTimeInterval(seconds) }

    private mutating func wheel(_ turns: UInt32, time: UInt16, at seconds: TimeInterval) -> Double {
        tracker.record(.init(wheel: .init(turns: turns, eventTime: time)), at: at(seconds), circumference: 2.1).meters
    }

    private mutating func crank(_ turns: UInt16, time: UInt16, at seconds: TimeInterval) {
        _ = tracker.record(.init(crank: .init(turns: turns, eventTime: time)), at: at(seconds), circumference: 2.1)
    }

    @Test mutating func theFirstPacketOnlySetsWhereToCountFrom() {
        #expect(wheel(50_000, time: 100, at: 0) == 0)
        #expect(tracker.speed(at: at(0)) == nil)
        #expect(tracker.measuresWheel(at: at(0)))
    }

    @Test mutating func speedIsGroundOverTheSensorsOwnTime() throws {
        _ = wheel(100, time: 0, at: 0)
        #expect(abs(wheel(104, time: 1024, at: 1) - 8.4) < 0.001)
        let speed = try #require(tracker.speed(at: at(1)))
        #expect(abs(speed - 8.4) < 0.001)
    }

    @Test mutating func theClockGoingRoundDoesNotShow() throws {
        _ = wheel(100, time: 65_024, at: 0)
        #expect(abs(wheel(104, time: 512, at: 1) - 8.4) < 0.001)
        let speed = try #require(tracker.speed(at: at(1)))
        #expect(abs(speed - 8.4) < 0.001)
    }

    @Test mutating func aStoppedWheelReadsZeroAfterThreeSeconds() {
        _ = wheel(100, time: 0, at: 0)
        _ = wheel(104, time: 1024, at: 1)
        for second in 2...4 {
            #expect(wheel(104, time: 1024, at: Double(second)) == 0)
        }
        #expect(tracker.speed(at: at(3.9)) ?? 0 > 8)
        #expect(tracker.speed(at: at(4)) == 0)
    }

    /// After a stop longer than the clock's 64 seconds, the turn's time is anyone's guess. Its ground isn't.
    @Test mutating func settingOffAfterALongStopHasNoFalseSpeed() {
        _ = wheel(100, time: 0, at: 0)
        for second in 1...70 { _ = wheel(100, time: 0, at: Double(second)) }
        #expect(abs(wheel(101, time: 5, at: 71) - 2.1) < 0.001)
        #expect(tracker.speed(at: at(71)) == nil)
        _ = wheel(103, time: 1029, at: 72)
        #expect(abs((tracker.speed(at: at(72)) ?? 0) - 4.2) < 0.001)
    }

    @Test mutating func aSilenceStartsTheCountAgain() {
        _ = wheel(100, time: 0, at: 0)
        #expect(tracker.speed(at: at(5)) == nil)
        #expect(!tracker.measuresWheel(at: at(5)))
        #expect(wheel(200, time: 9_000, at: 30) == 0)
        #expect(abs(wheel(204, time: 10_024, at: 31) - 8.4) < 0.001)
    }

    @Test mutating func aTotalThatGoesDownStartsAgainFromThere() {
        _ = wheel(1_000, time: 0, at: 0)
        #expect(wheel(2, time: 1024, at: 1) == 0)
        #expect(abs(wheel(6, time: 2048, at: 2) - 8.4) < 0.001)
    }

    @Test mutating func aLeapNoBikeCouldMakeIsLeftOut() {
        _ = wheel(100, time: 0, at: 0)
        #expect(wheel(100_000, time: 1024, at: 1) == 0)
        #expect(tracker.speed(at: at(1)) == nil)
    }

    @Test mutating func cadenceCountsAcrossItsOwnRollover() throws {
        crank(65_535, time: 65_024, at: 0)
        crank(1, time: 512, at: 1)
        // Two turns in a second.
        #expect(abs(try #require(tracker.cadence(at: at(1))) - 120) < 0.001)
        crank(1, time: 512, at: 2)
        crank(1, time: 512, at: 4)
        #expect(tracker.cadence(at: at(4)) == 0)
    }

    @Test mutating func onlyPedalTurnsMeansCadenceMode() {
        crank(1, time: 0, at: 0)
        crank(2, time: 700, at: 1)
        #expect(!tracker.isCadenceOnly)
        crank(3, time: 1_400, at: 2)
        #expect(tracker.isCadenceOnly)
        #expect(tracker.speed(at: at(2)) == nil)
        _ = wheel(5, time: 0, at: 3)
        #expect(!tracker.isCadenceOnly)
    }

    /// A sensor switched from speed to cadence keeps sending, but GPS has to take the ride over.
    @Test mutating func pedalPacketsDoNotKeepAQuietWheelMeasuring() {
        _ = wheel(100, time: 0, at: 0)
        _ = wheel(104, time: 1024, at: 1)
        for second in 2...6 { crank(UInt16(second), time: UInt16(second) * 1024, at: Double(second)) }
        #expect(tracker.isCadenceOnly)
        #expect(!tracker.measuresWheel(at: at(6)))
        #expect(tracker.speed(at: at(6)) == nil)
        #expect(tracker.cadence(at: at(6)) == 60)
        // GPS covered the gap, so the wheel only sets where to count from.
        #expect(wheel(150, time: 7_168, at: 7) == 0)
        #expect(tracker.measuresWheel(at: at(7)))
        #expect(abs(wheel(154, time: 8_192, at: 8) - 8.4) < 0.001)
    }

    /// Some sensors send the wheel and the pedals in turn.
    @Test mutating func pedalPacketsBetweenWheelPacketsLoseNothing() {
        _ = wheel(100, time: 0, at: 0)
        crank(1, time: 1024, at: 1)
        #expect(abs(wheel(108, time: 2048, at: 2) - 16.8) < 0.001)
        crank(2, time: 3072, at: 3)
        #expect(tracker.measuresWheel(at: at(3)))
    }

    @Test func theSimulatorsSensorRidesAtItsSpeed() throws {
        var tracker = CyclingSensorTracker()
        for second in 0...70 {
            _ = tracker.record(BikeSensorDemo.speed.packet(second: second), at: at(Double(second)), circumference: 2.1)
        }
        #expect(abs(try #require(tracker.speed(at: at(70))) - 7.35) < 0.01)
        #expect(abs(try #require(tracker.cadence(at: at(70))) - 84) < 0.5)
    }
}

/// A ride's distance from the wheel, with GPS where the sensor was silent.
@MainActor
struct BikeSensorRideTests {
    private let container = WindRunSchema.makeContainer(inMemory: true)

    private func at(_ seconds: Double, in ride: Run) -> Date { ride.startDate.addingTimeInterval(seconds) }

    /// A GPS fix `second` seconds in, heading north at 10 m/s.
    private func fix(_ second: Int, in ride: Run) -> RouteSample {
        RouteSample(timestamp: at(Double(second), in: ride), latitude: Double(second) * 10 / 111_195, longitude: 0,
                    horizontalAccuracy: 3, speed: 10)
    }

    private func makeRide() -> Run {
        let ride = Run(sport: .cycling)
        container.mainContext.insert(ride)
        return ride
    }

    @Test func gpsAddsNothingWhileTheWheelMeasures() {
        let ride = makeRide()
        for second in 0...20 {
            ride.record(fix(second, in: ride))
            ride.recordWheelDistance(second == 0 ? 0 : 8, at: at(Double(second) + 0.5, in: ride))
        }
        #expect(abs(ride.distanceMeters - 160) < 0.001)
        #expect(ride.usesWheelDistance)
        // The charts' distances end on the ride's.
        #expect(abs((ride.activeRoute.last?.meters ?? 0) - 160) < 0.001)
    }

    @Test func gpsTakesOverADropoutWithoutLosingOrRepeatingGround() {
        let ride = makeRide()
        for second in 0...60 {
            ride.record(fix(second, in: ride))
            // Silent from 20 to 40 seconds. The packet at 41 only sets where to count from.
            if second <= 20 || second > 40 {
                ride.recordWheelDistance(second == 0 || second == 41 ? 0 : 10, at: at(Double(second), in: ride))
            }
        }
        // 600 m ridden. The smoothed line lags by a few meters, and the second before a packet that only sets
        // the count isn't in either.
        #expect(abs(ride.distanceMeters - 600) < 20)
    }

    @Test func aPausedRideAddsNoWheelDistance() {
        let ride = makeRide()
        ride.recordWheelDistance(10, at: at(1, in: ride))
        ride.pause()
        #expect(ride.recordWheelDistance(10, at: at(2, in: ride)) == 0)
        #expect(ride.distanceMeters == 10)
    }

    @Test func aSensorThatNeverMeasuredLeavesTheRideToGPS() {
        let ride = makeRide()
        for second in 0...10 { ride.record(fix(second, in: ride)) }
        #expect(!ride.usesWheelDistance)
        #expect(ride.wheelMeters == nil)
        #expect(abs(ride.distanceMeters - 100) < 5)
    }

    @Test func aRideWithNoGPSStillGivesHealthItsDistanceOnce() throws {
        let ride = makeRide()
        ride.recordWheelDistance(5_000, at: at(1, in: ride))
        ride.finish(at: at(900, in: ride))
        let workout = try #require(HealthWorkout(ride))
        #expect(abs(workout.distance.reduce(0) { $0 + $1.meters } - 5_000) < 0.001)
    }

    @Test func aRideWithNoGPSKeepsItsCalories() throws {
        let ride = makeRide()
        ride.recordWheelDistance(5_000, at: at(1, in: ride))
        ride.finish(at: at(900, in: ride))
        ride.settleCalories(bodyMass: 70)
        let expected = CalorieEstimator.cyclingKilocaloriesPerKg(meters: 5_000, seconds: 900) * 70
        #expect(expected > 0)
        #expect(abs(try #require(ride.activeCalories) - expected) < 0.001)
    }

    // MARK: What the screens say

    private func row(_ report: BikeSensorReport?, meters: Double = 1_000) -> SensorRow? {
        var facts = RunSensorFacts()
        facts.runMeters = meters
        facts.report = RunSensorReport(
            heartRateOn: false, health: .allowed, heartRateSession: .off, stepsOn: false, motionAllowed: true,
            barometerUsed: true, locationAllowed: true, preciseLocation: true, earbudsConnected: false, bikeSensor: report
        )
        return RunSensorRules.bikeSensor(facts)
    }

    @Test func theRidesPageSaysWhatTheSensorDid() {
        #expect(row(nil) == nil)
        #expect(row(BikeSensorReport())?.state == .problem)
        #expect(row(BikeSensorReport(wasHeard: true))?.state == .warning)
        #expect(row(BikeSensorReport(wasHeard: true, isCadenceOnly: true, averageCadence: 81.6))?.detail.contains("82 rpm") == true)
        #expect(row(BikeSensorReport(wasHeard: true, wheelMeters: 1_000))?.detail == "Measured the whole distance.")
        #expect(row(BikeSensorReport(wasHeard: true, wheelMeters: 750))?.detail == "Measured 75% of the distance, and GPS the rest.")
    }

    @Test func noticesFollowTheSensor() {
        func notices(wheel: Bool, cadenceOnly: Bool) -> [RunNotice] {
            ActiveRunView.notices(locationDenied: true, locationApproximate: false, status: .active, gps: .weak,
                                  heartRateStopped: false, goalReached: false, wheelIsMeasuring: wheel, bikeSensorIsCadenceOnly: cadenceOnly)
        }
        #expect(notices(wheel: true, cadenceOnly: false).isEmpty)
        #expect(notices(wheel: false, cadenceOnly: true) == [.locationOff, .bikeSensorCadenceOnly])
    }

    @Test func aStoppedWheelReadsZeroAndAnUnknownSpeedADash() {
        var snapshot = RunSnapshot(elapsed: 60, meters: 200, unit: .kilometers)
        snapshot.sport = .cycling
        #expect(DisplayMetric.currentPace.reading(snapshot).value == "––")
        snapshot.isWheelStopped = true
        #expect(DisplayMetric.currentPace.reading(snapshot).value == "0")
    }

    /// Paired devices can run different versions: a status from before bike sensors still reads.
    @Test func anOlderAppsLiveStatusStillReads() throws {
        let status = LiveRunStatus(runID: UUID(), device: .iPhone, sport: .cycling, state: .running, elapsed: 60, meters: 200,
                                   currentPace: 150, averagePace: 150, beatsPerMinute: nil)
        let data = try #require(status.encoded())
        let text = try #require(String(data: data, encoding: .utf8))
        #expect(!text.contains("cyclingCadence") && !text.contains("isWheelStopped"))
        #expect(LiveRunStatus.decode(data)?.cyclingCadence == nil)
    }

    // MARK: Settings

    @Test func wheelSizeFallsBackAndSyncsButTheSensorStaysHere() {
        let defaults = UserDefaults(suiteName: UUID().uuidString)!
        #expect(BikeWheel.millimeters(in: defaults) == BikeWheel.standard)
        defaults.set(12.0, forKey: BikeWheel.storageKey)
        #expect(BikeWheel.millimeters(in: defaults) == BikeWheel.standard)
        defaults.set(2_288.0, forKey: BikeWheel.storageKey)
        #expect(BikeWheel.meters(in: defaults) == 2.288)
        #expect(BikeWheel.sizes.allSatisfy { BikeWheel.range.contains($0.millimeters) })
        #expect(CloudSettings.keys.contains(BikeWheel.storageKey))
        #expect(!CloudSettings.keys.contains(BikeSensor.idKey) && !CloudSettings.keys.contains(BikeSensor.nameKey))
    }

    @Test func aSensorIsRememberedUntilForgotten() {
        let defaults = UserDefaults(suiteName: UUID().uuidString)!
        let sensor = BikeSensor(defaults: defaults)
        #expect(!sensor.isSaved)
        let id = UUID()
        sensor.add(.init(id: id, name: "Test sensor"))
        let next = BikeSensor(defaults: defaults)
        #expect(next.savedID == id && next.savedName == "Test sensor")
        next.forget()
        #expect(!BikeSensor(defaults: defaults).isSaved)
    }
}
