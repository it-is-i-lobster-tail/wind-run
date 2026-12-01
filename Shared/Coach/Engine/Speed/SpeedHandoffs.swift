//
//  SpeedHandoffs.swift
//  Wind Run
//

import Foundation

/// Moving a plan between the two coaches without starting again (the owner, 2026-11-30): the distance, target,
/// dates and week number all stay. A Speed plan whose long runs fall short two weeks in offers the distance coach;
/// a distance plan with a Speed goal waiting goes back to the Speed coach once a run covers the distance.
extension SpeedHandoff {
    /// Long-run distance planned and run in the plan's finished weeks.
    static func longRuns(in state: BuildPlanState) -> (planned: Double, done: Double) {
        var planned = 0.0
        var done = 0.0
        for week in state.weeks where week.closed {
            for session in week.sessions where session.kind == .long {
                planned += session.target.meters
                if session.status.runID != nil { done += session.target.meters }
            }
        }
        return (planned, done)
    }

    /// The longest run since the plan's first week.
    static func longestRun(in state: BuildPlanState, runs: [CoachRun]) -> Double {
        runs.filter { $0.start >= state.planCalendar.firstStart }.map(\.meters).max() ?? 0
    }

    /// True when the Speed plan should offer the distance coach: the runner started without covering the distance,
    /// still hasn't, is two weeks in, and ran under 80% of the long-run distance planned. Never again once declined.
    static func suggestsDistanceCoach(_ state: BuildPlanState, runs: [CoachRun]) -> Bool {
        guard state.status.isCurrent, let speed = state.settings.speed, speed.startedUncovered == true else { return false }
        let long = longRuns(in: state)
        return suggestsDistanceCoach(
            weeksIn: state.weeks.filter(\.closed).count,
            plannedLongMeters: long.planned,
            doneLongMeters: long.done,
            stillBuildingDistance: !speed.distance.isCovered(byLongestRun: longestRun(in: state, runs: runs)),
            declined: speed.declinedDistanceCoach == true
        )
    }

    /// "Switch to the distance coach": the same plan, its weeks and week number kept, now building distance to the
    /// race distance, with the Speed goal waiting to come back.
    static func switchToDistanceCoach(_ state: BuildPlanState, runs: [CoachRun], now: Date, calendar: Calendar) -> BuildPlanState {
        guard var speed = state.settings.speed else { return state }
        var state = state
        speed.handedBackAt = nil
        state.settings.pendingSpeed = speed
        state.settings.speed = nil
        state.settings.hasEventDate = speed.hasRaceDate
        state.settings.goal.meters = speed.distance.meters
        state.settings.goal.peakWeekMeters = BuildGoal.defaultPeak(forMeters: speed.distance.meters)
        clearSpeedSessions(&state)
        return BuildEngine.refresh(state, runs: runs, now: now, calendar: calendar)
    }

    /// "Keep going as I am": the card doesn't come back.
    static func declineDistanceCoach(_ state: BuildPlanState) -> BuildPlanState {
        var state = state
        state.settings.speed?.declinedDistanceCoach = true
        return state
    }

    /// Hands a distance plan back to the Speed coach once a run since the plan started covers the waiting goal's
    /// distance. True when it did.
    @discardableResult
    static func handBackIfCovered(_ state: inout BuildPlanState, runs: [CoachRun], now: Date) -> Bool {
        guard state.status.isCurrent, state.settings.speed == nil, var goal = state.settings.pendingSpeed,
              goal.distance.isCovered(byLongestRun: longestRun(in: state, runs: runs)) else { return false }
        goal.handedBackAt = now
        goal.startedUncovered = false
        state.settings.speed = goal
        state.settings.pendingSpeed = nil
        state.settings.goal.meters = goal.hasRaceDate ? goal.distance.meters : goal.distance.testMeters
        // From here the weekly mileage holds where it got to.
        state.settings.goal.peakWeekMeters = max(BuildLimits.floorMeters, state.base.meters)
        state.settings.goal.peakWeekClimbMeters = 0
        state.settings.easyWeeks = .standard
        state.settings.targetPace = nil
        state.settings.speedWork = nil
        return true
    }

    private static func clearSpeedSessions(_ state: inout BuildPlanState) {
        for w in state.weeks.indices {
            for s in state.weeks[w].sessions.indices where state.weeks[w].sessions[s].status.isPlanned {
                state.weeks[w].sessions[s].speedKind = nil
                state.weeks[w].sessions[s].speedRung = nil
            }
        }
    }
}

extension SpeedPlanSetup {
    /// A distance plan's settings with no event date: one 8-week block, the event day its last day.
    static func blockSettings(_ settings: BuildSettings, now: Date, calendar: Calendar) -> BuildSettings {
        var settings = settings
        settings.hasEventDate = false
        settings.goal.date = blockEndDate(now: now, calendar: calendar)
        return settings
    }
}
