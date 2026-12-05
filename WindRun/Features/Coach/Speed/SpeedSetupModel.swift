//
//  SpeedSetupModel.swift
//  Wind Run
//

import Foundation
import Observation

/// The Speed setup's answers while the runner fills the form in: the goal on top (distance, target, race date),
/// then the time now from their runs, then run days, and what it all adds up to (the owner, 2026-11-30).
@Observable
final class SpeedSetupModel {
    var distance: SpeedDistance {
        didSet {
            guard distance != oldValue else { return }
            editedNow = false
            fillNow()
            presetTarget()
        }
    }
    /// The time the runner wants, in seconds.
    var targetSeconds: TimeInterval {
        didSet { editedTarget = true }
    }
    /// The runner's time now at the distance: from their runs, or typed. Nil means week 1 is a speed trial.
    var nowSeconds: TimeInterval? {
        didSet { if !filling { editedNow = true } }
    }
    var hasRaceDate = false
    var raceDate: Date
    /// Run days and the usual long run, as the distance coach keeps them.
    var days: BuildSettings
    private(set) var history: SpeedHistoryReader.History = .empty
    private(set) var historyRead = false
    /// The weekly mileage now, from the last 4 weeks of runs, which a Speed plan holds steady.
    private(set) var weeklyMeters: Double = 0

    private var editedNow = false
    private var editedTarget = false
    private var filling = false
    private let startingDays: BuildSettings

    let unit: DistanceUnit
    let now: Date
    let calendar: Calendar

    init(saved: SavedBuildAnswers?, distance: SpeedDistance = .tenK, unit: DistanceUnit, now: Date = .now, calendar: Calendar = .current) {
        self.unit = unit
        self.now = now
        self.calendar = calendar
        self.distance = distance
        let opening = (saved ?? SavedBuildAnswers()).settings(recent: nil, now: now, calendar: calendar)
        days = opening
        startingDays = opening
        weeklyMeters = opening.currentWeeklyMeters
        targetSeconds = 0
        let today = calendar.startOfDay(for: now)
        raceDate = calendar.date(byAdding: .day, value: 7 * BuildLimits.defaultGoalWeeks, to: today) ?? today
        editedTarget = false
    }

    // MARK: Filling in from runs

    func fill(history: SpeedHistoryReader.History, recent runs: [CoachRun]) {
        self.history = history
        historyRead = true
        if let week = BuildPlanner.recentWeek(runs, now: now, calendar: calendar) {
            weeklyMeters = week.meters
        }
        fillNow()
        if !editedTarget { presetTarget() }
        Trace.log(.coach, "Speed setup fill", ["efforts": history.efforts.count, "covered": isCovered, "level": history.level.rawValue])
    }

    /// The time now predicted from the runs, unless the runner typed one.
    private func fillNow() {
        guard !editedNow else { return }
        filling = true
        nowSeconds = predictedNow
        filling = false
    }

    /// A first target: the usual gain of one block from now, to the 5 seconds. Before there's a time now, the
    /// field starts from a typical finisher's time.
    private func presetTarget() {
        let start = nowSeconds ?? FinisherPercentiles.table(distance, sex: nil)[5]
        let gain = nowSeconds == nil ? 0 : history.level.blockGain(1)
        let target = ((start * (1 - gain)) / 5).rounded() * 5
        targetSeconds = target
        editedTarget = false
    }

    // MARK: What the runs say

    var firstTime: Bool { history.longestMeters < distance.meters * 0.97 }
    var isCovered: Bool { distance.isCovered(byLongestRun: history.longestMeters) }
    var exponent: Double { SpeedPace.planningExponent(for: distance, efforts: history.efforts, firstTime: firstTime) }
    var predictedNow: TimeInterval? { SpeedPace.currentTime(for: distance, efforts: history.efforts, firstTime: firstTime) }

    /// Where the time now came from, for the line under it.
    var nowSource: String {
        guard let nowSeconds else {
            return "We don't have any data yet about how you run this distance, so we'll start with a speed trial in week 1."
        }
        if editedNow || predictedNow != nowSeconds { return "Typed in. Your paces start from it." }
        if let effort = history.effort(at: distance) {
            return "Your best \(distance.shortName) in the last 6 months, on \(effort.date.formatted(.dateTime.month().day())). Change it if it's off."
        }
        return "Estimated from your best times at other distances. Change it if it's off."
    }

    var startsWithTrial: Bool { nowSeconds == nil }

    func useSpeedTrial(_ on: Bool) {
        nowSeconds = on ? nil : (predictedNow ?? targetSeconds)
    }

    /// How much faster than now the target is.
    var improvement: Double? {
        nowSeconds.map { SpeedPace.improvement(now: $0, target: targetSeconds) }
    }

    /// Typical 8-week blocks for the improvement: nil before there's a time now, 0 when the target isn't faster.
    var blocksNeeded: Int? {
        improvement.flatMap { history.level.blocksNeeded(for: $0) }
    }

    /// "7.3% faster" or "Slower than now".
    var improvementLine: String? {
        guard let improvement else { return nil }
        if improvement <= 0 { return "No faster than now. The plan keeps you sharp at this pace." }
        return "\((improvement * 100).formatted(.number.precision(.fractionLength(1))))% faster than now."
    }

    /// "Runners like you usually need about 2 blocks of 8 weeks for this." Nothing is refused, whatever the target.
    var estimateLine: String? {
        guard let improvement, improvement > 0 else { return nil }
        guard let blocks = blocksNeeded else {
            return "That's more than a year of training for most runners. The plan still starts, and each test shows how far you've come."
        }
        return blocks == 1
            ? "Runners like you usually get there in one 8-week block."
            : "Runners like you usually need about \(blocks) blocks of 8 weeks for this."
    }

    // MARK: Race date

    var raceDateRange: ClosedRange<Date> {
        let today = calendar.startOfDay(for: now)
        let soonest = BuildGoal.soonestDate(now: now, calendar: calendar)
        let latest = calendar.date(byAdding: .year, value: BuildLimits.latestGoalYears, to: today) ?? today
        return soonest ... latest
    }

    /// Weeks in the plan: to race day, or one 8-week block.
    var planWeeks: Int {
        hasRaceDate ? SpeedBlockPlanner.weeks(from: now, to: raceDate, calendar: calendar) : SpeedBlockPlanner.blockWeeks
    }

    /// A race sooner than the usual time for the gain gets the "Ambitious goal" note. The plan still starts.
    var ambitiousNote: String? {
        guard hasRaceDate, let blocks = blocksNeeded, blocks * SpeedBlockPlanner.blockWeeks > planWeeks else { return nil }
        return "Your race is \(CoachFormat.weeks(planWeeks)) away, and this target usually takes about \(CoachFormat.weeks(blocks * SpeedBlockPlanner.blockWeeks)). The plan still starts, and gets you as close as it safely can."
    }

    // MARK: Run days

    func toggle(_ day: Weekday) {
        guard let runDays = days.runDays(toggling: day) else { return }
        days.runDays = runDays
    }

    /// "4 runs a week: 2 speed sessions from the second block, 1 long run, the rest easy."
    var runDaysFooter: String {
        let count = days.runDays.count
        switch count {
        case ...1: return "1 run a week: no room for speed sessions. Add a day to get them."
        case 2: return "2 runs a week: a speed session every other week and a long run."
        case 3: return "3 runs a week: 1 speed session, 1 long run, 1 easy."
        default: return "\(count) runs a week: 1 speed session, then 2 from the second block, 1 long run, the rest easy."
        }
    }

    /// The outline the plan would follow, for the summary.
    var outline: [SpeedWeekOutline] {
        SpeedBlockPlanner.outline(distance: distance, runDays: days.runDays.count, hasRaceDate: hasRaceDate, totalWeeks: planWeeks, needsBenchmark: startsWithTrial)
    }

    // MARK: Starting

    var hasChanges: Bool { editedTarget || editedNow || hasRaceDate || days != startingDays }

    var startProblem: String? {
        if targetSeconds <= 0 { return "Pick a target time to start your plan." }
        if hasRaceDate, !raceDateRange.contains(raceDate) { return "Pick a race date from a week to 2 years away, or turn it off." }
        return nil
    }

    var canStart: Bool { startProblem == nil }

    /// The Speed goal, from the answers.
    func goal() -> SpeedGoal {
        var goal = SpeedGoal(
            distance: distance,
            targetSeconds: targetSeconds,
            nowSeconds: nowSeconds,
            exponent: exponent,
            firstTime: firstTime,
            level: history.level,
            hasRaceDate: hasRaceDate,
            startsWithBenchmark: nowSeconds == nil,
            pacesRaisedAt: nowSeconds == nil ? nil : now
        )
        goal.startedUncovered = !isCovered
        return goal
    }

    /// The plan's settings, from the answers.
    func settings() -> BuildSettings {
        SpeedPlanSetup.settings(
            goal: goal(),
            raceDate: hasRaceDate ? raceDate : nil,
            currentWeeklyMeters: weeklyMeters,
            runDays: days.runDays,
            longDay: days.longDay,
            now: now,
            calendar: calendar
        )
    }
}

enum SpeedFormat {
    /// "48:30" or "1:49:05".
    static func time(_ seconds: TimeInterval) -> String {
        let total = Int(seconds.rounded())
        let h = total / 3_600, m = total % 3_600 / 60, s = total % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }
}
