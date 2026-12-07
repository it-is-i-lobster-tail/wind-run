//
//  RunRecorder+Steps.swift
//  Wind Run
//

import Foundation

/// What a structured run says and shows about its steps: the spoken words, the Lock Screen's step, and the
/// waypoint detector for a run of waypoint steps. Pure functions of the step tracker, apart from the recorder.
extension RunRecorder {
    /// Build one detector for consecutive waypoint steps so a single fix can finish several.
    static func waypointBlock(_ tracker: StepTracker, start: RoutePoint, sport: WorkoutSport) -> WaypointWorkout? {
        var pins: [WorkoutWaypoint] = []
        var returns = false
        var returnEffort = IntervalStepKind.cooldown
        let remaining = tracker.timeline[tracker.index...]
        for (index, step) in remaining.enumerated() {
            guard case .waypoint(let end) = step.goal else { break }
            if end.point == nil, !pins.isEmpty, index == remaining.count - 1 {
                returns = true
                returnEffort = step.kind
            } else {
                pins.append(.init(name: end.name, point: end.point ?? start, effort: step.kind))
            }
        }
        guard let first = pins.first else { return nil }
        return .init(name: first.name, activity: sport == .cycling ? .ride : .run, points: pins,
                     returnsToStart: returns, returnEffort: returnEffort)
    }

    /// Said when the last step ends, whether on its own or because the runner tapped Next.
    static func lastStepDoneText(for sport: WorkoutSport) -> String {
        "That's the last step. \(sport.noun.capitalized) as you like, then finish when you're done."
    }
    /// Said when a walk break starts, and again as its reminder, so both match the button the runner taps.
    static let walkBreakText = "Walk. Tap when you're ready to run again."

    /// "Walk, 1 minute." "Work, 400 meters." "Recover. Tap when you're ready for the next step." An open last
    /// step, such as a cool down, runs until the runner finishes: "Cool down. Finish the run when you're done."
    /// A distance is said in `unit`, the call-outs' unit unless one is given.
    static func spokenStep(
        _ step: PlannedIntervalStep,
        runsUntilFinish: Bool = false,
        sport: WorkoutSport = .running,
        unit: DistanceUnit = DistanceUnit.current()
    ) -> String {
        let name = step.name
        switch step.goal {
        case .time(let seconds): return "\(name), \(SpokenFormat.duration(seconds))."
        case .distance(let meters): return "\(name), \(SpokenFormat.distance(meters, unit: unit))."
        case .waypoint(let end): return "\(name) to \(end.name)."
        case .open where runsUntilFinish: return "\(name). Finish the \(sport.noun) when you're done."
        case .open: return step.isWalk ? Self.walkBreakText : "\(name). Tap when you're ready for the next step."
        }
    }

    #if os(iOS)
    /// While the run is going, the step's clock runs on the Lock Screen from the step's start, or down to its
    /// end; while paused, it shows the time as it stands. A distance step shows the distance left.
    static func stepState(_ tracker: StepTracker, elapsed: TimeInterval, meters: Double, isGoing: Bool, at date: Date, unit: DistanceUnit) -> RunStepState {
        guard let step = tracker.current else {
            return RunStepState(name: "All steps done", number: tracker.timeline.count, count: tracker.timeline.count, isFinished: true)
        }
        let inStep = tracker.elapsedInStep(elapsed)
        // Whole seconds, so the same step sends the same dates every tick.
        let start = Date(timeIntervalSinceReferenceDate: (date.timeIntervalSinceReferenceDate - inStep).rounded())
        var state = RunStepState(name: step.name, number: tracker.index + 1, count: tracker.timeline.count, isFinished: false)
        state.phase = switch step.kind {
        case .warmup: .warmup
        case .work, .recovery: .main
        case .cooldown: .cooldown
        }
        switch tracker.remaining(elapsed: elapsed, meters: meters) {
        case .time(let left):
            if isGoing {
                state.startDate = start
                state.endDate = start.addingTimeInterval(inStep + left)
            } else {
                state.detail = "\(RunFormat.duration(left.rounded(.up))) left"
            }
        case .distance(let left):
            state.detail = "\(RunFormat.distance(left, unit: unit, rounding: .up)) left"
        case .waypoint(let end): state.detail = end.name
        case .open, nil:
            if isGoing {
                state.startDate = start
            } else {
                state.detail = RunFormat.duration(inStep)
            }
            // An open last step, such as a cool down, runs until the run is finished: nothing to tap on to.
            if tracker.waitsForTap {
                state.nextTitle = step.openStepButtonTitle
            }
        }
        return state
    }
    #endif
}
