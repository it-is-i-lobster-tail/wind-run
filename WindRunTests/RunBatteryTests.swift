//
//  RunBatteryTests.swift
//  Wind Run Tests
//

import Foundation
import Testing
@testable import WindRun

@MainActor
struct RunBatteryTests {
    private func report(start: Int?, end: Int?, lowPower: Bool = false, hottest: RunThermalLevel = .nominal) -> RunBatteryReport {
        RunBatteryReport(startPercent: start, endPercent: end, lowPowerAtStart: false, lowPowerDuringRun: lowPower, hottest: hottest)
    }

    @Test func usedIsTheDropFromStartToFinish() {
        #expect(report(start: 90, end: 78).used == 12)
        #expect(report(start: 90, end: nil).used == nil)
        #expect(report(start: nil, end: 50).used == nil)
        // Charged during the run: no figure rather than a wrong one.
        #expect(report(start: 40, end: 60).used == nil)
    }

    @Test func anHourlyRateOnlyForRunsLongEnoughToSay() {
        #expect(report(start: 90, end: 78).usedPerHour(over: 2 * 3600) == 6)
        #expect(report(start: 90, end: 89).usedPerHour(over: 5 * 60) == nil)
    }

    @Test func hotterIsGreater() {
        #expect(RunThermalLevel.nominal < .fair)
        #expect(RunThermalLevel.fair < .serious)
        #expect(RunThermalLevel.serious < .critical)
        #expect(max(RunThermalLevel.serious, .fair) == .serious)
    }

    @Test func olderReportsWithoutABatteryStillRead() throws {
        let old = #"{"heartRateOn":true,"health":"allowed","heartRateSession":"started","heartRateEndedEarly":false,"workoutSessionStarted":true,"stepsOn":true,"motionAllowed":true,"barometerUsed":true,"locationAllowed":true,"preciseLocation":true,"earbudsConnected":false}"#
        let decoded = try JSONDecoder().decode(RunSensorReport.self, from: Data(old.utf8))
        #expect(decoded.battery == nil)
    }

    @Test func aBatteryCarriesLevelsAndStatesOnly() throws {
        let data = try JSONEncoder().encode(report(start: 90, end: 80, lowPower: true, hottest: .fair))
        let text = try #require(String(data: data, encoding: .utf8))
        #expect(Set(try #require(JSONSerialization.jsonObject(with: data) as? [String: Any]).keys)
                == ["startPercent", "endPercent", "lowPowerAtStart", "lowPowerDuringRun", "hottest"])
        #expect(!text.contains("latitude"))
    }

    private func facts(_ battery: RunBatteryReport?, seconds: TimeInterval? = 3600, onWatch: Bool = true) -> RunSensorFacts {
        let sensors = RunSensorReport(heartRateOn: true, health: .allowed, heartRateSession: .started, stepsOn: true,
                                      motionAllowed: true, barometerUsed: true, locationAllowed: true,
                                      preciseLocation: true, earbudsConnected: false, battery: battery)
        return RunSensorFacts(report: sensors, recordedOnWatch: onWatch, runSeconds: seconds)
    }

    @Test func theSensorsSectionSaysWhatTheRunUsed() throws {
        let row = try #require(RunSensorRules.battery(facts(report(start: 95, end: 83))))
        #expect(row.id == .battery)
        #expect(row.detail == "Used 12% of the watch's battery, about 12% an hour.")
        let iPhone = try #require(RunSensorRules.battery(facts(report(start: 50, end: 45, lowPower: true, hottest: .serious), seconds: 1800, onWatch: false)))
        #expect(iPhone.detail == "Used 5% of the iPhone's battery, about 10% an hour. Low Power Mode was on. It got hot, which uses more.")
        let short = try #require(RunSensorRules.battery(facts(report(start: 50, end: 49), seconds: 120)))
        #expect(short.detail == "Used 1% of the watch's battery.")
    }

    @Test func noRowWithoutBothLevels() {
        #expect(RunSensorRules.battery(facts(nil)) == nil)
        #expect(RunSensorRules.battery(facts(report(start: 50, end: nil))) == nil)
        #expect(!RunSensorRules.rows(facts(nil), now: SensorSetup()).contains { $0.id == .battery })
    }

    @Test func sensorSavesStretchOutOnLongRuns() {
        #expect(RunRecorder.sensorSaveInterval(after: 0) == 60)
        #expect(RunRecorder.sensorSaveInterval(after: 30 * 60) == 150)
        #expect(RunRecorder.sensorSaveInterval(after: 3600) == 300)
        #expect(RunRecorder.sensorSaveInterval(after: 12 * 3600) == 300)
    }
}
