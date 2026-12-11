//
//  BuildService.swift
//  Wind Run
//

import Foundation
import OSLog
import SwiftData

/// A coach call: the plan's state, the runs it counts, now and the calendar in, the new state out.
typealias BuildCall = (BuildPlanState, [CoachRun], Date, Calendar) -> BuildPlanState

/// Runs coach calls against the stored plan: reads the plan's state and the runs, calls the coach, and stores what
/// comes back, with the copy of the weeks the screens show and runs link to.
@MainActor
struct BuildService {
    static let flavor = "buildDistance"
    /// Every Build Distance rules version starts with this, then the state's version number.
    static let rulesPrefix = "build-"
    static let rulesVersion = "\(rulesPrefix)\(BuildPlanState.currentVersion)"
    /// The runs the coach reads go back this far before the plan's first week, for its first weeks' runs.
    static let runsBefore = 28

    let context: ModelContext
    var calendar: Calendar = .current

    /// The last decoded state of each plan, so screens don't decode it on every redraw.
    private struct StateKey: Equatable {
        var plan: PersistentIdentifier
        var updated: Date
        var size: Int
    }
    private static var states: [PersistentIdentifier: (key: StateKey, state: BuildPlanState)] = [:]
    /// Plans whose state couldn't be read, so it's logged once rather than on every redraw.
    private static var unreadable: [PersistentIdentifier: StateKey] = [:]

    init(context: ModelContext, calendar: Calendar = .current) {
        self.context = context
        self.calendar = calendar
    }

    // MARK: Reading

    /// The runner's current plan.
    func currentPlan() -> CoachPlan? {
        ((try? context.fetch(FetchDescriptor<CoachPlan>())) ?? []).active
    }

    /// The plan's state, with its days in this device's time zone.
    func state(of plan: CoachPlan) -> BuildPlanState? {
        storedState(of: plan)?.inZone(of: calendar)
    }

    /// The plan's state as stored. Nil when there's none yet, it can't be read, or a newer Wind Run saved it.
    private func storedState(of plan: CoachPlan) -> BuildPlanState? {
        guard let data = plan.stateData, plan.rulesVersion.hasPrefix(Self.rulesPrefix) else { return nil }
        let key = StateKey(plan: plan.persistentModelID, updated: plan.updatedDate, size: data.count)
        if let cached = Self.states[key.plan], cached.key == key { return cached.state }
        if Self.unreadable[key.plan] == key { return nil }
        do {
            let state = try JSONDecoder().decode(BuildPlanState.self, from: data)
            // A newer coach's state would lose what this one doesn't know about if it were saved again.
            guard state.version <= BuildPlanState.currentVersion else {
                Self.unreadable[key.plan] = key
                Logger.coach.error("The coach state is from a newer version (\(state.version), \(data.count) bytes)")
                return nil
            }
            Self.states[key.plan] = (key, state)
            return state
        } catch {
            Self.unreadable[key.plan] = key
            Logger.coach.error("Couldn't read the coach state (\(plan.rulesVersion, privacy: .public), \(data.count) bytes): \(error)")
            return nil
        }
    }

    /// Why a plan can't be shown.
    enum Problem: Equatable {
        /// Its state isn't on this device yet: iCloud is still bringing it.
        case loading
        /// A newer Wind Run saved it.
        case newer
        /// An earlier version of the coach made it, or it can't be read.
        case unreadable
    }

    /// Nil when the plan can be shown.
    func problem(with plan: CoachPlan) -> Problem? {
        guard storedState(of: plan) == nil else { return nil }
        guard let data = plan.stateData else { return .loading }
        if let number = Self.rulesNumber(plan.rulesVersion), number > BuildPlanState.currentVersion {
            return .newer
        }
        struct Version: Decodable { var version: Int }
        if plan.rulesVersion.hasPrefix(Self.rulesPrefix), let version = try? JSONDecoder().decode(Version.self, from: data).version, version > BuildPlanState.currentVersion {
            return .newer
        }
        return .unreadable
    }

    /// The number in a Build Distance rules version, or nil for any other.
    static func rulesNumber(_ version: String) -> Int? {
        version.hasPrefix(rulesPrefix) ? Int(version.dropFirst(rulesPrefix.count)) : nil
    }

    /// Stops a plan whose state can't be read, so the runner can set up a new one.
    func retireUnreadable(_ plan: CoachPlan) {
        guard problem(with: plan) == .unreadable else { return }
        plan.stop()
        context.saveQuietly()
        Trace.log(.coach, "Unreadable plan stopped")
    }

    /// The runs the plan can count, from 4 weeks before its first week on, or every run: Wind Run's own, ones logged
    /// by hand ("I ran this elsewhere"), and other apps' runs in Apple Health. A Health run on a day with a run logged
    /// by hand is taken to be the same run.
    func runs(for state: BuildPlanState? = nil) -> [CoachRun] {
        let since = state.flatMap { calendar.date(byAdding: .day, value: -Self.runsBefore, to: $0.planCalendar.firstStart) }
        let own = RecentRunsReader.appRuns(in: context, since: since)
        let logged = state?.otherRuns ?? []
        let calendar = calendar
        let health = RecentRunsReader.planHealthRuns.filter { run in
            run.start >= (since ?? .distantPast) && !logged.contains { calendar.isDate($0.start, inSameDayAs: run.start) }
        }
        return (own + logged + health).sorted { $0.start < $1.start }
    }

    // MARK: Calls

    /// Starts a plan from setup's answers. Starting a new plan stops the old one.
    @discardableResult
    func start(_ settings: BuildSettings, now: Date = .now) -> CoachPlan {
        currentPlan()?.stop()
        // A week more, since the plan's first week can start up to 6 days before today.
        let since = calendar.date(byAdding: .day, value: -Self.runsBefore - 7, to: now)
        let state = BuildEngine.start(settings, runs: RecentRunsReader.appRuns(in: context, since: since), now: now, calendar: calendar)
        let plan = CoachPlan(flavor: Self.flavor, startDate: state.planCalendar.firstStart, eventDate: state.goalDate, goalDistanceMeters: settings.goal.meters)
        context.insert(plan)
        save(state, to: plan, now: now)
        Trace.log(.coach, "Plan started", ["coach": settings.isSpeed ? "speed" : "distance", "weeks": state.planCalendar.count, "event": settings.goal.event.rawValue, "runDays": settings.runDays.count])
        return plan
    }

    /// Calls the coach with the plan's state and stores the result. Nothing is saved when nothing changed, so a
    /// refresh doesn't send the plan to iCloud again, or write an older copy over a newer one from another device.
    @discardableResult
    func perform(on plan: CoachPlan, now: Date = .now, _ call: BuildCall) -> BuildPlanState? {
        guard let stored = storedState(of: plan) else { return nil }
        let state = stored.inZone(of: calendar)
        let updated = call(state, runs(for: state), now, calendar)
        let changed = updated != stored || plan.rulesVersion != Self.rulesVersion
        trace(from: state, to: updated, changed: changed, now: now)
        if changed { save(updated, to: plan, now: now) }
        return updated
    }

    /// At app open, after each saved run, and when the day changes.
    @discardableResult
    func refresh(_ plan: CoachPlan, now: Date = .now) -> BuildPlanState? {
        let context = context
        return perform(on: plan, now: now) { state, runs, now, calendar in
            var state = BuildEngine.refresh(state, runs: runs, now: now, calendar: calendar)
            // A distance plan working up to a Speed goal goes back to the Speed coach once a run covers it.
            if SpeedHandoff.handBackIfCovered(&state, runs: runs, now: now) {
                Trace.log(.coach, "Plan handed back to the Speed coach", ["week": state.planCalendar.number(on: now, calendar: calendar)])
                state = BuildEngine.refresh(state, runs: runs, now: now, calendar: calendar)
            }
            // A Speed plan's finished time trial sets or raises its paces, then the week's sessions take them.
            let paces = state.settings.speed?.nowSeconds
            SpeedTrialReader.count(in: &state, context: context, calendar: calendar)
            if state.settings.speed?.nowSeconds != paces {
                state = BuildEngine.refresh(state, runs: runs, now: now, calendar: calendar)
            }
            return state
        }
    }

    private func save(_ state: BuildPlanState, to plan: CoachPlan, now: Date) {
        do {
            plan.saveState(try JSONEncoder().encode(state), rulesVersion: Self.rulesVersion, at: now)
        } catch {
            Logger.coach.error("Couldn't store the coach state (\(state.weeks.count) weeks): \(error)")
        }
        BuildProjection.apply(state, to: plan, in: context, calendar: calendar)
        context.saveQuietly()
    }

    /// What the coach decided, in counts and states only.
    private func trace(from before: BuildPlanState, to after: BuildPlanState, changed: Bool, now: Date) {
        Trace.log(.coach, changed ? "Plan worked out and saved" : "Plan worked out, nothing changed", [
            "week": after.planCalendar.number(on: now, calendar: calendar),
            "weeksClosed": after.weeks.filter(\.closed).count - before.weeks.filter(\.closed).count,
            "status": after.status.traceName,
            "holdNext": after.holdNext,
            "lowWeeks": after.lowWeeks,
            "baseDown": after.base.meters < before.base.meters - 0.5,
            "paused": after.isPaused,
            "injuries": after.openInjuries.count,
        ])
    }
}

extension BuildPlanStatus {
    /// For the trace.
    var traceName: String {
        switch self {
        case .active: "active"
        case .complete: "complete"
        case .stopped: "stopped"
        }
    }
}

/// Copies the plan's weeks into the stored weeks and workouts the screens show and runs link to. Weeks are matched
/// by number and workouts by session id, which stays the same when a week is planned again, so a linked run keeps
/// its workout.
@MainActor
enum BuildProjection {
    /// The stored week's order for engine week `number`: week 1 is order 0.
    nonisolated static func order(ofWeek number: Int) -> Int { number - 1 }

    static func apply(_ state: BuildPlanState, to plan: CoachPlan, in context: ModelContext, calendar: Calendar) {
        let status: CoachPlanStatus = switch state.status {
        case .active: state.isPaused ? .paused : .active
        case .complete: .complete
        case .stopped: .stopped
        }
        plan.updateSummary(status: status, startDate: state.planCalendar.firstStart, eventDate: state.goalDate, goalDistanceMeters: state.settings.goal.meters)
        plan.setFlavor(BuildService.flavor)

        mergeDuplicates(in: plan, context: context)
        var orders = Set<Int>()
        for planned in state.weeks {
            let order = Self.order(ofWeek: planned.number)
            orders.insert(order)
            let week = plan.week(at: order) ?? plan.addWeek(order: order)
            let long = planned.sessions.first { $0.kind == .long }
            week.update(
                kind: planned.kind.rawValue,
                title: planned.kind.name,
                because: "",
                startDate: planned.start,
                plannedMeters: planned.adjustedTarget.meters,
                plannedSeconds: nil,
                longRunMeters: long?.target.meters,
                longRunSeconds: nil,
                outcome: planned.outcomeName
            )
            sync(planned, into: week, speed: state.settings.speed, hasDate: state.settings.hasDate, in: context, calendar: calendar)
        }
        for week in plan.weeks where !orders.contains(week.order) && !week.workouts.contains(where: \.isDone) {
            plan.removeWeek(week)
            context.delete(week)
        }
    }

    /// Two iPhones on iCloud can each add the same week or session before either sees the other's copy, and
    /// iCloud keeps both. One of each stays: weeks with the same number become one, and of two copies of a
    /// session, the one with a run linked to it stays, with every run moved onto it.
    static func mergeDuplicates(in plan: CoachPlan, context: ModelContext) {
        var weeks: [Int: CoachWeek] = [:]
        var merged = 0
        for week in plan.weeks {
            guard let kept = weeks[week.order] else {
                weeks[week.order] = week
                continue
            }
            for workout in week.workouts {
                week.removeWorkout(workout)
                kept.workoutsValue = (kept.workoutsValue ?? []) + [workout]
            }
            plan.removeWeek(week)
            context.delete(week)
            merged += 1
        }
        for week in plan.weeks {
            var sessions: [UUID: CoachWorkout] = [:]
            for workout in week.workouts {
                guard let id = workout.sessionID else { continue }
                guard let other = sessions[id] else {
                    sessions[id] = workout
                    continue
                }
                let (keep, drop) = other.runs.isEmpty && !workout.runs.isEmpty ? (workout, other) : (other, workout)
                for run in drop.runs {
                    run.coachWorkoutValue = keep
                }
                week.removeWorkout(drop)
                context.delete(drop)
                sessions[id] = keep
                merged += 1
            }
        }
        if merged > 0 {
            Trace.log(.coach, "Merged copies from another device", ["count": merged])
        }
    }

    private static func sync(_ planned: BuildWeek, into week: CoachWeek, speed: SpeedGoal?, hasDate: Bool, in context: ModelContext, calendar: Calendar) {
        var ids = Set<UUID>()
        // A planned run with nothing left in the week for it is a rest day, so it isn't shown.
        let shown = planned.sessions.filter { !$0.status.isPlanned || $0.isToDo }
        for (order, session) in shown.sorted(by: { $0.date < $1.date }).enumerated() {
            ids.insert(session.id)
            let dayOffset = calendar.dateComponents([.day], from: planned.start, to: session.date).day ?? 0
            let workout = week.workout(withSessionID: session.id)
                ?? week.addWorkout(sessionID: session.id, kind: session.kind.rawValue, dayOffset: dayOffset)
            let practice = session.easyInstead == true ? nil : session.practice
            let speedWorkout = speed?.workout(for: session)
            let pace = practice == nil ? speedWorkout?.mainPace : session.practicePace
            if let speedWorkout {
                syncSpeedSteps(speedWorkout, workout: workout, context: context)
            } else {
                syncSteps(practice, meters: session.target.meters, pace: pace, workout: workout, context: context)
            }
            let eventTitle = speed.map { $0.hasRaceDate ? "Race" : "Time trial" } ?? (hasDate ? session.kind.name : "Distance check")
            let title = speedWorkout?.kind.title ?? practice?.title ?? (session.kind == .event ? eventTitle : session.title)
            workout.update(
                kind: session.kind.rawValue,
                dayOffset: dayOffset,
                date: session.date,
                order: order,
                status: session.status.rawName,
                // The climb is shown from the plan, in the unit each screen uses, so none is kept here.
                target: CoachWorkoutTarget(
                    title: title,
                    detail: speedWorkout?.kind.why ?? practice?.summary ?? "",
                    notes: "",
                    // A speed session runs as long as its steps take, even when the week's share left is less.
                    meters: max(session.target.meters, speedWorkout.map { $0.estimatedMeters(easyPace: speed?.paces.map { ($0.easy.lowerBound + $0.easy.upperBound) / 2 } ?? 390) } ?? 0),
                    seconds: nil,
                    pace: pace,
                    effort: nil,
                    runWalk: nil,
                    isKeySession: session.kind != .easy,
                    isQuality: practice != nil || speedWorkout?.kind.isQuality == true
                )
            )
        }
        for workout in week.workouts where !(workout.sessionID.map(ids.contains) ?? false) && !workout.isDone {
            syncSteps(nil, meters: 0, pace: nil, workout: workout, context: context)
            week.removeWorkout(workout)
            context.delete(workout)
        }
    }
    /// A Speed plan session's steps, as a workout the run screen and the watch can follow. The work steps' pace is
    /// the workout's target pace. Kept when nothing about the session changed.
    private static func syncSpeedSteps(_ session: SpeedWorkout, workout: CoachWorkout, context: ModelContext) {
        let signature = session.signature
        guard signature != workout.stepsSignature || workout.intervalPlan == nil else { return }
        let previous = workout.intervalPlan
        let plan = IntervalPlan(name: session.kind.title)
        context.insert(plan)
        plan.targetPace = session.mainPace
        for (index, group) in session.groups.enumerated() {
            let block = plan.addBlock(repeatCount: group.repeats)
            for step in group.steps {
                let goal: IntervalGoal = if let seconds = step.seconds {
                    .time(seconds)
                } else if let meters = step.meters {
                    .distance(meters: meters)
                } else {
                    .open
                }
                block.addStep(step.kind.intervalKind(first: index == 0), goal: goal)
            }
        }
        workout.setIntervalPlan(plan)
        workout.setStepsSignature(signature)
        if let previous, previous.isCustomValue == nil, previous.runs.isEmpty,
           (previous.coachWorkoutsValue ?? []).allSatisfy({ $0 === workout }) {
            context.delete(previous)
        }
    }

    /// Keep the steps a recorded run used when an upcoming prescription changes.
    private static func syncSteps(_ practice: BuildPractice?, meters: Double, pace: ClosedRange<Double>?, workout: CoachWorkout, context: ModelContext) {
        let signature = practice.map { "\($0.rawValue)-\(meters)-\(pace?.lowerBound ?? 0)-\(pace?.upperBound ?? 0)" } ?? ""
        guard signature != workout.stepsSignature || (practice != nil && workout.intervalPlan == nil) else { return }
        let previous = workout.intervalPlan
        var replacement: IntervalPlan?
        if let practice {
            let plan = IntervalPlan(name: practice.title)
            context.insert(plan)
            plan.targetPace = pace
            if practice == .speed {
                plan.addBlock().addStep(.warmup, goal: .distance(meters: meters * 0.2))
                let repeats = plan.addBlock(repeatCount: 3)
                repeats.addStep(.work, goal: .distance(meters: meters * 0.1))
                repeats.addStep(.recovery, goal: .distance(meters: meters * 0.1))
                plan.addBlock().addStep(.cooldown, goal: .distance(meters: meters * 0.2))
            } else {
                let workShare = practice == .shortPace ? 0.2 : 0.4
                let easy = meters * (1 - workShare) / 2
                plan.addBlock().addStep(.warmup, goal: .distance(meters: easy))
                plan.addBlock().addStep(.work, goal: .distance(meters: meters * workShare))
                plan.addBlock().addStep(.cooldown, goal: .distance(meters: easy))
            }
            replacement = plan
        }
        workout.setIntervalPlan(replacement)
        workout.setStepsSignature(signature)
        if let previous, previous.isCustomValue == nil, previous.runs.isEmpty,
           (previous.coachWorkoutsValue ?? []).allSatisfy({ $0 === workout }) {
            context.delete(previous)
        }
    }

}

extension CoachFormat {
    /// "About 2,800 ft of climb." when the run has climb.
    static func climbNote(_ meters: Double, unit: DistanceUnit) -> String? {
        guard meters >= 1 else { return nil }
        return "About \(unit.climb(meters)) of climb."
    }
}

extension CoachPlan {
    /// The stored copy of engine week `number`.
    func storedWeek(_ number: Int) -> CoachWeek? {
        week(at: BuildProjection.order(ofWeek: number))
    }
}

extension BuildPlanState {
    /// The climb planned for a session, 0 when there's none.
    func climb(ofSession id: UUID?) -> Double {
        guard let id else { return 0 }
        return BuildEngine.locate(id, in: self)?.session.target.climb ?? 0
    }
}

extension BuildSessionStatus {
    /// How the status is stored with the workout's copy.
    var rawName: String {
        switch self {
        case .planned: CoachWorkoutStatus.planned
        case .done: CoachWorkoutStatus.done
        case .missed: CoachWorkoutStatus.missed
        }
    }
}
