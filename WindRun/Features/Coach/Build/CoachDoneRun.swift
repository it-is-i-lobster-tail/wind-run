//
//  CoachDoneRun.swift
//  Wind Run
//

import Foundation
import SwiftData

/// The run that counted for a coach session, and whether it came up short of the session's distance.
///
/// The coach ticks a session off with the run started from it, or with any run on its day, however far it went,
/// since only the week's total matters. The screens say which run it was and how far it got, so a 4.7 mi run
/// ticking off a 9.8 mi long run doesn't read as the long run done.
enum CoachDoneRun {
    /// Under this share of the session's distance, the session shows as done short.
    static let shortShare = 0.9

    /// The finished run behind `workout`: one linked to it, else the one the coach matched on its day.
    static func run(for workout: CoachWorkout, in context: ModelContext) -> Run? {
        if let linked = workout.runs.first(where: { $0.status == .complete }) { return linked }
        guard let sessionID = workout.sessionID, let plan = workout.week?.plan,
              let state = BuildService(context: context).state(of: plan),
              let runID = state.weeks.lazy.flatMap(\.sessions).first(where: { $0.id == sessionID })?.status.runID else { return nil }
        return run(id: runID, in: context)
    }

    /// The distance of each session's run in `week`, by session, for the week's list. `others` are the plan's runs
    /// Wind Run didn't record (logged by hand, or from Apple Health).
    static func meters(in week: BuildWeek, context: ModelContext, others: [CoachRun] = []) -> [UUID: Double] {
        var meters: [UUID: Double] = [:]
        for session in week.sessions {
            guard let runID = session.status.runID else { continue }
            if let run = run(id: runID, in: context) {
                meters[session.id] = run.distanceMeters
            } else if let other = others.first(where: { $0.id == runID }) {
                meters[session.id] = other.meters
            }
        }
        return meters
    }

    /// True when a run of `meters` came up well short of what the session planned.
    static func isShort(_ meters: Double?, of workout: CoachWorkout) -> Bool {
        guard let meters, let target = workout.targetMeters, target > 0 else { return false }
        return meters < target * shortShare
    }

    private static func run(id: UUID, in context: ModelContext) -> Run? {
        var descriptor = FetchDescriptor<Run>(predicate: #Predicate { $0.runIDValue == id })
        descriptor.fetchLimit = 1
        return try? context.fetch(descriptor).first
    }
}
