//
//  WatchRunHistory.swift
//  Wind Run
//

import Foundation
import SwiftData

enum WatchRunHistory {
    static let receiptsKey = "watchSavedRunReceipts"
    static let recentLimit = 5

    static func receipts(from data: Data?) -> Set<UUID> {
        guard let data else { return [] }
        return (try? JSONDecoder().decode(Set<UUID>.self, from: data)) ?? []
    }

    /// Records a receipt before cleaning up the file staged for transfer.
    static func recordReceipt(for runID: UUID, in defaults: UserDefaults) {
        var confirmed = receipts(from: defaults.data(forKey: receiptsKey))
        guard confirmed.insert(runID).inserted, let data = try? JSONEncoder().encode(confirmed) else { return }
        defaults.set(data, forKey: receiptsKey)
    }

    /// Runs the iPhone confirmed are kept on the watch this long, beyond the newest few it lists.
    static let keptOnWatch: TimeInterval = 30 * 24 * 60 * 60

    /// Deletes finished runs the iPhone has confirmed it saved, other than the newest few and those from the
    /// last 30 days, so the watch's store doesn't grow with every run ever recorded on it.
    static func pruneConfirmedRuns(in context: ModelContext, defaults: UserDefaults = .standard, now: Date = .now) {
        let confirmed = receipts(from: defaults.data(forKey: receiptsKey))
        guard !confirmed.isEmpty else { return }
        let cutoff = now.addingTimeInterval(-keptOnWatch)
        do {
            let ended = try context.fetch(FetchDescriptor<Run>(
                predicate: #Predicate { $0.endDateValue != nil },
                sortBy: [SortDescriptor(\.startDateValue, order: .reverse)]
            ))
            let old = ended.dropFirst(recentLimit).filter { run in
                confirmed.contains(run.runID) && (run.endDate ?? now) < cutoff
            }
            guard !old.isEmpty else { return }
            for run in old {
                // Unlinked first, as on the iPhone: reading a deleted run through a session or plan crashes.
                run.coachWorkoutValue = nil
                run.intervalPlanValue = nil
                context.delete(run)
            }
            try context.save()
            Trace.log(.watch, "Old watch runs removed", ["count": old.count])
        } catch {
            Trace.error("Couldn't remove old watch runs", error)
        }
    }

    /// The five newest finished runs and any older runs still waiting for the iPhone.
    static func visibleRuns(_ newestFirst: [Run], confirmed: Set<UUID>) -> [Run] {
        newestFirst.filter { $0.status == .complete }.enumerated().compactMap { index, run in
            index < recentLimit || !confirmed.contains(run.runID) ? run : nil
        }
    }
}
