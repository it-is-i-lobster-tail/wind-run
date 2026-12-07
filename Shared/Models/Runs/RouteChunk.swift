//
//  RouteChunk.swift
//  Wind Run
//

import Foundation
import SwiftData

/// About a minute of a run's GPS fixes while it's being recorded, packed the same way as a finished route
/// (`PackedRoute`). Chunks live in a store of their own on this device and never go to iCloud. When the run
/// finishes, they're folded into its route and deleted.
///
/// Fixes used to go straight onto the run's route, one record a second. Linking each record to the run made
/// SwiftData read the run's whole route again, so every fix cost more than the one before: by hour 12 of a
/// hike, about eight times hour 2. Chunks aren't linked to the run, just tagged with its id, so a fix costs
/// the same at any point in a run.
@Model
final class RouteChunk {
    var runIDValue: UUID = UUID()
    /// The chunk's place in the run, from 0.
    var indexValue: Int = 0
    /// How many fixes it holds.
    var countValue: Int = 0
    var dataValue: Data = Data()

    init(runID: UUID, index: Int, count: Int, data: Data) {
        runIDValue = runID
        indexValue = index
        countValue = count
        dataValue = data
    }

    /// The chunks of the run with `runID`, in order.
    static func descriptor(for runID: UUID) -> FetchDescriptor<RouteChunk> {
        FetchDescriptor(predicate: #Predicate { $0.runIDValue == runID }, sortBy: [SortDescriptor(\.indexValue)])
    }

    /// Deletes chunks left behind by runs no longer being recorded, such as one deleted while it was empty.
    /// `keeping` holds the ids of runs still unfinished.
    static func deleteLeftovers(in context: ModelContext, keeping runIDs: Set<UUID>) {
        guard let chunks = try? context.fetch(FetchDescriptor<RouteChunk>()) else { return }
        var deleted = 0
        for chunk in chunks where !runIDs.contains(chunk.runIDValue) {
            context.delete(chunk)
            deleted += 1
        }
        guard deleted > 0 else { return }
        context.saveQuietly()
        Trace.log(.run, "Leftover route chunks deleted", ["count": deleted])
    }
}
