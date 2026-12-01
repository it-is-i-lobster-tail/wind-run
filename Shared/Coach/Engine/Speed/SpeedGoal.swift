//
//  SpeedGoal.swift
//  Wind Run
//

import Foundation

/// What a Speed plan ("Go faster") works toward, kept in the plan's settings: a distance, a target time, and the
/// runner's time now that the paces come from. A Speed plan runs on the same weeks, days and run matching as the
/// distance coach, with its weekly mileage held where it is and quality sessions in place of the distance coach's
/// pace practice (the owner, 2026-11-30: speed work only in the Speed coach, distance work only in the distance coach).
struct SpeedGoal: Codable, Hashable {
    var distance: SpeedDistance
    /// The time the runner wants, in seconds.
    var targetSeconds: TimeInterval
    /// The runner's time now at `distance`, which every pace comes from. Nil until the week 1 speed trial is run.
    var nowSeconds: TimeInterval?
    /// Riegel's exponent for moving between distances, the runner's own when their runs give one.
    var exponent: Double
    /// True when the runner hasn't run the distance before.
    var firstTime: Bool
    var level: SpeedRunnerLevel
    /// False when the runner picked no race date: the plan is one 8-week block ending in a time trial.
    var hasRaceDate: Bool
    /// True when the plan started without a time at the distance, so week 1 is a speed trial.
    var startsWithBenchmark: Bool
    /// When the paces last moved up, so they rise at most 2% a fortnight.
    var pacesRaisedAt: Date?
    /// The time trials already counted, by session, so each counts once.
    var countedTrials: [UUID: TimeInterval] = [:]
    /// True when the runner's longest run hadn't covered the distance when the plan started ("Go").
    var startedUncovered: Bool?
    /// The runner said "Keep going as I am" to the distance coach card, so it doesn't come back.
    var declinedDistanceCoach: Bool?
    /// When the distance coach handed the plan back, for a word about it on the plan screen.
    var handedBackAt: Date?

    /// The paces the sessions use, nil until there's a time now.
    var paces: TrainingPaces? {
        nowSeconds.map { TrainingPaces(now: $0, target: targetSeconds, distance: distance, exponent: exponent) }
    }

    /// How much faster the target is than now, nil before there's a time now.
    var improvement: Double? {
        nowSeconds.map { SpeedPace.improvement(now: $0, target: targetSeconds) }
    }

    /// Race-pace work uses the goal pace once it's within one block of now.
    var usesGoalPace: Bool {
        paces?.usesGoalPace(level: level) ?? false
    }

    /// Counts a finished time trial: a benchmark sets the time now, a test raises it by at most 2% a fortnight. The
    /// trial's own time is over `meters`; it's carried to the plan's distance with the plan's exponent.
    mutating func count(trial kind: SpeedSessionKind, sessionID: UUID, seconds: TimeInterval, meters: Double, on date: Date, calendar: Calendar) {
        guard countedTrials[sessionID] == nil, seconds > 0, meters > 0 else { return }
        countedTrials[sessionID] = seconds
        let predicted = SpeedPace.predict(SpeedEffort(meters: meters, seconds: seconds, date: date), to: distance.meters, exponent: exponent)
        guard predicted > 0 else { return }
        if let old = nowSeconds, kind != .benchmark {
            let days = pacesRaisedAt.map { calendar.dateComponents([.day], from: $0, to: date).day ?? 0 } ?? 14
            let raised = TrainingPaces.raised(from: old, to: predicted, daysSinceLastRaise: days)
            if raised < old {
                nowSeconds = raised
                pacesRaisedAt = date
            }
        } else {
            nowSeconds = predicted
            pacesRaisedAt = date
        }
    }
}

/// Builds the settings a Speed plan starts with.
enum SpeedPlanSetup {
    /// Days from today to the goal date of a plan with no race date: 8 weeks, starting today.
    static let blockDays = SpeedBlockPlanner.blockWeeks * 7 - 1

    /// The goal date for a plan with no race date: the last day of an 8-week block that starts today.
    static func blockEndDate(now: Date, calendar: Calendar) -> Date {
        let today = calendar.startOfDay(for: now)
        return calendar.date(byAdding: .day, value: blockDays, to: today) ?? today
    }

    /// The plan's settings: the week held at the mileage the runner runs now (the distance coach does the building),
    /// easy every 4th week like a block's week 4, and the plan's last day a race or, with no race date, the time trial.
    static func settings(
        goal: SpeedGoal,
        raceDate: Date?,
        currentWeeklyMeters: Double,
        runDays: [Weekday],
        longDay: Weekday?,
        now: Date,
        calendar: Calendar
    ) -> BuildSettings {
        var goal = goal
        goal.hasRaceDate = raceDate != nil
        let date = raceDate.map { calendar.startOfDay(for: $0) } ?? blockEndDate(now: now, calendar: calendar)
        // With no race date the last day is the block's time trial, so that's its distance.
        let eventMeters = raceDate == nil ? goal.distance.testMeters : goal.distance.meters
        var buildGoal = BuildGoal(event: goal.distance.goalEvent, meters: eventMeters, date: date)
        let held = max(BuildLimits.floorMeters, currentWeeklyMeters)
        buildGoal.peakWeekMeters = held
        buildGoal.peakWeekClimbMeters = 0
        var settings = BuildSettings(currentWeeklyMeters: held, goal: buildGoal, runDays: runDays, easyWeeks: .standard, preferredLongDay: longDay)
        settings.speed = goal
        return settings
    }
}

extension BuildEngine {
    /// Puts a Speed plan's quality sessions for `week` on its runs (plan doc, "The progression model"): the week's
    /// sessions from its block outline, each on its ladder rung. Trials and marathon pace go on the long run; the
    /// rest go on easy runs that aren't next to the long run or to each other. Nothing while an injury is open, and
    /// nothing extra in the last week, whose last day is the race or the time trial.
    static func updateSpeedSessions(_ week: inout BuildWeek, state: BuildPlanState, speed: SpeedGoal, calendar: Calendar) {
        let outline = SpeedBlockPlanner.outline(
            distance: speed.distance,
            runDays: state.settings.runDays.count,
            hasRaceDate: speed.hasRaceDate,
            totalWeeks: state.planCalendar.count,
            needsBenchmark: speed.startsWithBenchmark
        )
        let rungs = SpeedBlockPlanner.rungs(outline)[week.number] ?? [:]
        var wanted = outline.first { $0.number == week.number }?.quality ?? []
        wanted.removeAll { $0 == .race }
        // No time yet, such as a plan handed back from the distance coach before its speed trial: a trial first.
        let trialRun = state.weeks.contains { $0.sessions.contains { $0.speedKind == .benchmark && $0.status.runID != nil } }
        if speed.nowSeconds == nil, !trialRun || week.sessions.contains(where: { $0.speedKind == .benchmark }) {
            wanted = [.benchmark]
        }
        if week.kind == .goal || week.kind == .paused || week.kind == .recovery || !state.openInjuries.isEmpty {
            wanted = []
        }
        // Sessions already run keep what they were.
        for session in week.sessions where !session.status.isPlanned {
            if let kind = session.speedKind, let index = wanted.firstIndex(of: kind) { wanted.remove(at: index) }
        }

        let longDates = week.sessions.filter { $0.kind == .long }.map(\.date)
        func days(_ a: Date, _ b: Date) -> Int { abs(calendar.dateComponents([.day], from: a, to: b).day ?? 0) }
        var chosen: [UUID: SpeedSessionKind] = [:]
        var chosenDates: [Date] = []
        let open = week.sessions.filter { $0.isToDo && $0.kind != .event }
        for kind in wanted {
            let onLong = kind == .marathonPace || kind == .test || kind == .benchmark
            let candidates: [BuildSession]
            if onLong {
                candidates = open.filter { $0.kind == .long } + open.filter { $0.kind == .easy }.sorted { $0.target.meters > $1.target.meters }
            } else {
                candidates = open.filter { $0.kind == .easy }
            }
            let free = candidates.filter { candidate in
                chosen[candidate.id] == nil && !chosenDates.contains { days($0, candidate.date) <= 1 }
                    && (onLong || !longDates.contains { days($0, candidate.date) <= 1 })
            }
            // The roomiest run left, so a session isn't squeezed into a short run.
            guard let pick = onLong ? free.first : free.max(by: { $0.target.meters < $1.target.meters }) else { continue }
            chosen[pick.id] = kind
            chosenDates.append(pick.date)
        }
        for i in week.sessions.indices {
            week.sessions[i].practice = nil
            week.sessions[i].practicePace = nil
            guard week.sessions[i].status.isPlanned else { continue }
            let kind = chosen[week.sessions[i].id]
            week.sessions[i].speedKind = kind
            week.sessions[i].speedRung = kind.map { rungs[$0] ?? 0 }
        }
    }
}

extension SpeedGoal {
    /// The session a Speed plan's run is, as the screens and the watch show it: its steps with paces, or nil for an
    /// easy run or the long run. The last day is the race, or the time trial when there's no race date.
    func workout(for session: BuildSession) -> SpeedWorkout? {
        let goalPace = usesGoalPace
        if session.kind == .event {
            let kind: SpeedSessionKind = hasRaceDate ? .race : .test
            return SpeedLadder.workout(kind, rung: 0, distance: distance, paces: paces, goalPace: goalPace)
        }
        guard let kind = session.speedKind, session.easyInstead != true else { return nil }
        return SpeedLadder.workout(kind, rung: session.speedRung ?? 0, distance: distance, paces: paces, goalPace: goalPace)
    }
}
