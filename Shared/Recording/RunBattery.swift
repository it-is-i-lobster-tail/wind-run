//
//  RunBattery.swift
//  Wind Run
//

import Foundation
#if os(watchOS)
import WatchKit
#else
import UIKit
#endif

/// How hot the device got, from coolest to hottest, as `ProcessInfo.ThermalState` says it.
nonisolated enum RunThermalLevel: String, Codable, Comparable, Sendable {
    case nominal
    case fair
    case serious
    case critical

    init(_ state: ProcessInfo.ThermalState) {
        self = switch state {
        case .nominal: .nominal
        case .fair: .fair
        case .serious: .serious
        case .critical: .critical
        @unknown default: .nominal
        }
    }

    private var rank: Int {
        switch self {
        case .nominal: 0
        case .fair: 1
        case .serious: 2
        case .critical: 3
        }
    }

    static func < (lhs: Self, rhs: Self) -> Bool { lhs.rank < rhs.rank }
}

/// The battery of the device that recorded a run: its level at the start and the finish, and whether Low
/// Power Mode was on or the device ran hot. Levels and states only, so it says how much a run costs on
/// that device without saying anything about where or when it was.
nonisolated struct RunBatteryReport: Codable, Hashable, Sendable {
    /// Whole percent, or nil when the device didn't say, such as a simulator.
    var startPercent: Int?
    var endPercent: Int?
    var lowPowerAtStart: Bool
    /// Low Power Mode was on at any point during the run.
    var lowPowerDuringRun: Bool
    var hottest: RunThermalLevel

    /// Shorter runs than this don't say how much an hour costs: the level only moves a percent at a time.
    static let shortestForHourlyRate: TimeInterval = 10 * 60

    /// Percent used over the run, or nil without both readings or when the level went up, such as on a
    /// charger.
    var used: Int? {
        guard let startPercent, let endPercent, startPercent >= endPercent else { return nil }
        return startPercent - endPercent
    }

    /// Percent used an hour, for a run that lasted `seconds` from start to finish, pauses included since
    /// the battery drains through them too. Nil for a run too short to say.
    func usedPerHour(over seconds: TimeInterval) -> Double? {
        guard let used, seconds >= Self.shortestForHourlyRate else { return nil }
        return Double(used) / seconds * 3600
    }
}

/// Watches the battery through one run: notes it at the start, about every five minutes in the trace,
/// whenever Low Power Mode or the device's temperature changes, and at the finish.
final class RunBatteryLog {
    /// How often the trace gets a battery line while the run goes on.
    static let traceInterval: Duration = .seconds(5 * 60)

    private(set) var report: RunBatteryReport
    private var tasks: [Task<Void, Never>] = []
    private let startedAt: Date

    /// Starts from now, or carries on from the report a run already had, such as one picked up after the
    /// app was closed in it, so the start stays the run's real start.
    init(continuing earlier: RunBatteryReport? = nil, startedAt: Date = .now) {
        let lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        let thermal = RunThermalLevel(ProcessInfo.processInfo.thermalState)
        if var earlier {
            earlier.lowPowerDuringRun = earlier.lowPowerDuringRun || lowPower
            earlier.hottest = max(earlier.hottest, thermal)
            report = earlier
        } else {
            report = RunBatteryReport(
                startPercent: Self.currentPercent(),
                endPercent: nil,
                lowPowerAtStart: lowPower,
                lowPowerDuringRun: lowPower,
                hottest: thermal
            )
        }
        self.startedAt = startedAt
    }

    /// Starts tracing the battery as the run goes on.
    func start() {
        stop()
        trace("Battery at start")
        tasks.append(Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: Self.traceInterval)
                guard !Task.isCancelled, let self else { return }
                self.trace("Battery")
            }
        })
        tasks.append(Task { [weak self] in
            for await _ in NotificationCenter.default.notifications(named: .NSProcessInfoPowerStateDidChange) {
                guard let self else { return }
                let on = ProcessInfo.processInfo.isLowPowerModeEnabled
                if on { self.report.lowPowerDuringRun = true }
                self.trace("Low Power Mode changed during the run")
            }
        })
        tasks.append(Task { [weak self] in
            for await _ in NotificationCenter.default.notifications(named: ProcessInfo.thermalStateDidChangeNotification) {
                guard let self else { return }
                self.report.hottest = max(self.report.hottest, RunThermalLevel(ProcessInfo.processInfo.thermalState))
                self.trace("Thermal state changed during the run")
            }
        })
    }

    /// The run finished: the level now goes in the report, which is returned.
    func finish(at date: Date = .now) -> RunBatteryReport {
        stop()
        report.endPercent = Self.currentPercent()
        let seconds = date.timeIntervalSince(startedAt)
        Trace.log(.run, "Battery at finish", [
            "percent": report.endPercent as Any,
            "used": report.used as Any,
            "perHour": report.usedPerHour(over: seconds) as Any,
            "lowPowerDuringRun": report.lowPowerDuringRun,
            "hottest": report.hottest.rawValue,
        ])
        return report
    }

    func stop() {
        tasks.forEach { $0.cancel() }
        tasks = []
    }

    private func trace(_ message: String) {
        Trace.log(.run, message, [
            "percent": Self.currentPercent() as Any,
            "minutes": Int(Date.now.timeIntervalSince(startedAt) / 60),
            "lowPower": ProcessInfo.processInfo.isLowPowerModeEnabled,
            "thermal": RunThermalLevel(ProcessInfo.processInfo.thermalState).rawValue,
        ])
    }

    /// The battery level in whole percent, or nil when the device doesn't say.
    static func currentPercent() -> Int? {
        #if os(watchOS)
        let device = WKInterfaceDevice.current()
        #else
        let device = UIDevice.current
        #endif
        if !device.isBatteryMonitoringEnabled { device.isBatteryMonitoringEnabled = true }
        let level = device.batteryLevel
        guard level >= 0 else { return nil }
        return Int((level * 100).rounded())
    }
}
