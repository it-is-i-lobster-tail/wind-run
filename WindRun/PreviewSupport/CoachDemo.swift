//
//  CoachDemo.swift
//  Wind Run
//

#if DEBUG
import Foundation
import SwiftData

/// Opens the Coach tab on a screen, for simulator screenshots, which can't tap. Launch with `-coachDemo PAGE`:
/// start (the two coach cards), speedSetup (Go faster setup), compare (setup with "Compare with runners like you"
/// open), speedWheels (setup with the Target wheels open), sources (setup with "About These Numbers" open) or speedPlan (a Go faster plan running; add
/// `-seedSampleRuns` so it's in a store that isn't kept). Pass `-termsAcceptedVersion` with the current terms
/// version so the terms don't come first. Debug builds only.
enum CoachDemo {
    static var page: String? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-coachDemo") else { return nil }
        return arguments.indices.contains(index + 1) ? arguments[index + 1] : "start"
    }

    /// Setup opens straight away on these.
    static var opensSpeedSetup: Bool { ["speedSetup", "speedWheels", "compare", "sources"].contains(page ?? "") }

    /// A 10K plan from 52:18 toward 48:30 with no race date, for the plan screen.
    @MainActor
    static func startSpeedPlan(in context: ModelContext) {
        guard page == "speedPlan", BuildService(context: context).currentPlan() == nil else { return }
        let goal = SpeedGoal(
            distance: .tenK, targetSeconds: 48 * 60 + 30, nowSeconds: 52 * 60 + 18, exponent: 1.07, firstTime: false,
            level: .regular, hasRaceDate: false, startsWithBenchmark: false, pacesRaisedAt: .now
        )
        let settings = SpeedPlanSetup.settings(
            goal: goal, raceDate: nil, currentWeeklyMeters: 28_000,
            runDays: [.tuesday, .thursday, .saturday, .sunday], longDay: .sunday, now: .now, calendar: .current
        )
        BuildService(context: context).start(settings)
    }
}
#endif
