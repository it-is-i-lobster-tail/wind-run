//
//  RunBackfill.swift
//  Wind Run
//

import Foundation
import SwiftData

/// The shared walk behind the one-off upgrades of older runs (`RouteMigration`, `DistanceRemeasure`): one run
/// at a time on the main context, a rest after each change and a save every few, stopping when the task is
/// cancelled or this device starts recording a run.
@MainActor
enum RunBackfill {
    /// Finished runs matching `predicate`, newest first. Fetching identifiers in order can't include unsaved
    /// changes (SwiftData throws instead); the runs these upgrades look for are long since saved, so only the
    /// store is asked.
    static func finishedRunIDs(matching predicate: Predicate<Run>, in context: ModelContext) -> [PersistentIdentifier] {
        var descriptor = FetchDescriptor<Run>(predicate: predicate, sortBy: [SortDescriptor(\.startDateValue, order: .reverse)])
        descriptor.includePendingChanges = false
        return (try? context.fetchIdentifiers(descriptor)) ?? []
    }

    /// Hands each run to `change`, which returns whether it changed the run. Only a change counts toward the
    /// next save and is followed by `pause`.
    static func walk(
        _ ids: [PersistentIdentifier],
        in context: ModelContext,
        saveEvery: Int,
        pause: Duration,
        change: (Run) -> Bool
    ) async {
        var sinceSave = 0
        for id in ids {
            if Task.isCancelled || isRecording { break }
            guard let run = context.model(for: id) as? Run, change(run) else { continue }
            sinceSave += 1
            if sinceSave >= saveEvery {
                context.saveQuietly()
                sinceSave = 0
            }
            try? await Task.sleep(for: pause)
        }
        if sinceSave > 0 { context.saveQuietly() }
    }

    /// Only this device's own run counts. An unfinished run synced from another device, which recovery
    /// leaves alone for a day, would otherwise hold the work off here too.
    private static var isRecording: Bool {
        RunRecovery.recordingRunID() != nil
    }
}
