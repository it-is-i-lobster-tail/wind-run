//
//  SpeedTrialReader.swift
//  Wind Run
//

import Foundation
import SwiftData

/// Reads a finished time trial's time from its run, so a Speed plan's paces follow what the runner just ran: the
/// week 1 speed trial sets them, and each block's test moves them up (by at most 2% a fortnight).
@MainActor
enum SpeedTrialReader {
    /// Counts every finished trial in the plan not counted yet.
    static func count(in state: inout BuildPlanState, context: ModelContext, calendar: Calendar) {
        guard var speed = state.settings.speed else { return }
        let before = speed
        for week in state.weeks {
            for session in week.sessions {
                guard let runID = session.status.runID, speed.countedTrials[session.id] == nil else { continue }
                let kind: SpeedSessionKind
                if let speedKind = session.speedKind, speedKind == .benchmark || speedKind == .test {
                    kind = speedKind
                } else if session.kind == .event, !speed.hasRaceDate {
                    kind = .test
                } else {
                    continue
                }
                let meters = kind == .benchmark ? speed.distance.benchmarkMeters : speed.distance.testMeters
                guard let seconds = trialTime(runID: runID, meters: meters, context: context) else { continue }
                speed.count(trial: kind, sessionID: session.id, seconds: seconds, meters: meters, on: session.date, calendar: calendar)
            }
        }
        guard speed != before else { return }
        Trace.log(.coach, "Speed trial counted", ["paces": speed.nowSeconds != nil])
        state.settings.speed = speed
    }

    /// The run's fastest stretch over `meters`, from search's facts when it has them, else worked out now.
    static func trialTime(runID: UUID, meters: Double, context: ModelContext) -> TimeInterval? {
        var descriptor = FetchDescriptor<Run>(predicate: #Predicate { $0.runIDValue == runID })
        descriptor.fetchLimit = 1
        guard let run = try? context.fetch(descriptor).first, run.distanceMeters >= meters * 0.98 else { return nil }
        let key = WorkoutSearchEfforts.key(meters)
        if let known = WorkoutSearchIndex.shared.facts[runID]?.bestEfforts?[key] { return known }
        if let worked = WorkoutSearchFacts(run: run).bestEfforts?[key] { return worked }
        // A treadmill run or one with no route: the whole run, when it was the trial's distance.
        return run.distanceMeters <= meters * 1.05 && run.activeDuration() > 0 ? run.activeDuration() : nil
    }
}
