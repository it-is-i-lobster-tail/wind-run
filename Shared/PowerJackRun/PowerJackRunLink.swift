//
//  PowerJackRunLink.swift
//  Wind Run
//
//  Wind Run's side of PowerJack Run: the cardio steps PowerJack hands over (`PowerJackRun`).
//

import Foundation
import SwiftData

/// The waiting PowerJack Runs as they travel to the watch.
nonisolated enum PowerJackRunList {
    static func encode(_ runs: [PowerJackRun]) -> Data? {
        try? JSONEncoder().encode(runs)
    }

    /// The waiting ones, oldest first. One the watch can't read, such as from a newer iPhone app, drops only itself.
    static func decode(_ data: Data?, now: Date = .now) -> [PowerJackRun] {
        guard let data else { return [] }
        return LossyList<PowerJackRun>.decode(data, what: "PowerJack Runs")
            .filter { $0.isWaiting && !$0.isStale(now: now) }
            .sorted { $0.createdAt < $1.createdAt }
    }
}

extension PowerJackRun {
    /// The goal a plain run by time or distance starts with, or nil for a run until the runner finishes.
    var goal: RunGoal? {
        if let minutes, minutes > 0 { return .time(seconds: TimeInterval(minutes * 60)) }
        if let meters, meters > 0 { return .distance(meters: meters) }
        return nil
    }
}

#if os(iOS)
/// The entries PowerJack wrote to the App Group the two apps share. Read again whenever Wind Run comes to the
/// front, sent on to the watch, and marked done when a run started from one is saved.
@Observable
final class PowerJackRunLink {
    static let shared = PowerJackRunLink()

    /// The entries waiting to be run, oldest first.
    private(set) var waiting: [PowerJackRun] = []
    /// An entry a link from PowerJack asked to open. The Workout page opens its page and clears this.
    var opening: UUID?

    @ObservationIgnored private let store: PowerJackRunStore?
    @ObservationIgnored private let sync: SettingsSync?

    init(store: PowerJackRunStore? = .shared, sync: SettingsSync? = .shared) {
        self.store = store
        self.sync = sync
    }

    /// Reads the entries again, drops the week-old ones, and sends the waiting ones to the watch.
    func refresh(now: Date = .now) {
        guard let store else { return }
        store.removeStale(now: now)
        let entries = store.entries().filter(\.isWaiting)
        if entries != waiting {
            Trace.log(.data, "PowerJack Runs", ["waiting": entries.count])
            waiting = entries
        }
        sync?.sendPowerJackRuns(entries)
    }

    /// The entry, when it's still waiting.
    func waitingEntry(_ id: UUID) -> PowerJackRun? {
        store?.entry(id).flatMap { $0.isWaiting ? $0 : nil }
    }

    /// A saved run started from an entry marks it done with its time and distance. The first to finish wins, so a
    /// run saved before PowerJack's workout finished without it still counts. Deleting the run later leaves it done.
    func runSaved(_ run: Run) {
        guard let id = run.powerJackRunIDValue, run.status == .complete, let store, let entry = store.entry(id) else { return }
        let saved = store.save(entry.withResult(
            seconds: Int(run.activeDuration().rounded()),
            meters: run.distanceMeters,
            at: run.endDate ?? .now
        ))
        Trace.log(.data, "PowerJack Run saved", ["done": saved.status == .done, "wasWaiting": entry.isWaiting])
        refresh()
    }

    /// Opens a `windrun://powerjack-run?id=` link from PowerJack. False for any other link.
    @discardableResult
    func open(_ url: URL) -> Bool {
        guard url.scheme == PowerJackRun.windRunScheme, let id = PowerJackRun.id(in: url) else { return false }
        Trace.log(.app, "PowerJack Run link opened")
        refresh()
        opening = id
        return true
    }

    /// Wind Run's own workouts, for PowerJack's cardio picker.
    func publish(_ plans: [IntervalPlan]) {
        store?.saveWindRunWorkouts(plans.compactMap { plan in
            plan.planIDValue.map { WindRunWorkout(id: $0, name: plan.name, icon: plan.workoutSymbol) }
        })
    }
}
#endif
