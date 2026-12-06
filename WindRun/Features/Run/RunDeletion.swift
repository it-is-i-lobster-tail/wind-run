//
//  RunDeletion.swift
//  Wind Run
//

import Foundation
import SwiftData

/// Deletes a finished run for good: from this iPhone and so from iCloud when sync is on, from the
/// coach's reading of the runner's training, and from Apple Health when the runner asks.
///
/// The runner always gets their way. The coach takes back what the run did: a run it counted goes back
/// to planned (or missed, once its day has passed), and what's left of the week is shared out again.
@MainActor
struct RunDeletion {
    let context: ModelContext
    var calendar: Calendar = .current
    /// Coach mode only runs once the terms are accepted, so the coach is left alone until then.
    var coachIsOn = TermsAcceptance.isCurrent()

    /// Deletes the run and returns what the coach made of the plan without it, or nil with no plan.
    @discardableResult
    func delete(_ run: Run, fromHealth: Bool, now: Date = .now) -> BuildPlanState? {
        let healthWorkoutID = run.healthWorkoutID
        // What was deleted and what it touches, with no dates or ids.
        Trace.log(.run, "Deleted", [
            "kind": run.kind.rawValue,
            "fromHealth": fromHealth && healthWorkoutID != nil,
            "hadHealthWorkout": healthWorkoutID != nil,
            "coachSession": run.coachWorkoutValue != nil,
            "coachOn": coachIsOn,
        ])
        // Its route, pauses and heart rate go with it.
        let runID = run.runID
        RunDerivedCache.shared.remove(runID: runID)
        if !Self.deleteInOneGo(run, in: context) {
            // A coach session or interval plan it followed stays. Unlink them first: they can keep listing
            // the deleted run, and reading it through them (the coach checks whether a session is done) crashes.
            run.coachWorkoutValue = nil
            run.intervalPlanValue = nil
            context.delete(run)
            context.saveQuietly()
        }
        // Search keeps the start's town for each workout, so it goes too.
        WorkoutSearchIndex.shared.forget(runID)

        if fromHealth, let healthWorkoutID {
            Task { await HealthSync.shared.deleteWorkout(healthWorkoutID) }
        }

        let coach = BuildService(context: context, calendar: calendar)
        guard coachIsOn, let plan = coach.currentPlan() else { return nil }
        let state = coach.refresh(plan, now: now)
        Trace.log(.coach, "Re-planned after a run was deleted", ["planned": state != nil])
        return state
    }

    /// Deletes the run and what was recorded with it in a context of its own, which never loaded the run's
    /// rows, so the store removes them in one go. A run recorded before routes were packed keeps every GPS
    /// fix as its own row, thousands for a long run, and on the run's own context SwiftData walked each one
    /// on save (seconds for a long run, after the rows were bulk deleted there too), freezing the iPhone
    /// until iOS killed the app. The run's own context isn't touched, so the rows it may have loaded, as an
    /// open run page does, are never read again. Returns false when it didn't work and the slow way is needed.
    static func deleteInOneGo(_ run: Run, in context: ModelContext) -> Bool {
        // The other context reads the store, so anything not yet saved here has to be in it first.
        context.saveQuietly()
        let id = run.persistentModelID
        let other = ModelContext(context.container)
        other.autosaveEnabled = false
        do {
            try other.delete(model: RouteSample.self, where: #Predicate { $0.runValue?.persistentModelID == id })
            try other.delete(model: HeartRateSample.self, where: #Predicate { $0.runValue?.persistentModelID == id })
            try other.delete(model: RunPause.self, where: #Predicate { $0.runValue?.persistentModelID == id })
            try other.save()
            guard let doomed = other.model(for: id) as? Run else { return false }
            // A coach session or interval plan it followed stays. Unlink them first: they can keep listing
            // the deleted run, and reading it through them (the coach checks whether a session is done) crashes.
            doomed.coachWorkoutValue = nil
            doomed.intervalPlanValue = nil
            other.delete(doomed)
            try other.save()
            return true
        } catch {
            other.rollback()
            // The run's own context still deletes it, only more slowly.
            Trace.log(.error, "Run not deleted in one go", ["error": String(describing: type(of: error))])
            return false
        }
    }
}
