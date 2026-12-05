//
//  RouteChunkTests.swift
//  Wind Run Tests
//

import Foundation
import SwiftData
import Testing
@testable import WindRun

/// While a run records, its fixes go into chunks in a store of their own, not onto its route, so each fix
/// costs the same however long the run goes. Everything that reads the route still sees every fix, and the
/// finish puts them all on the route.
@MainActor
struct RouteChunkTests {
    private let start = Date(timeIntervalSinceReferenceDate: 0)
    private let container = WindRunSchema.makeContainer(inMemory: true)
    private var context: ModelContext { container.mainContext }

    private func makeRun() -> Run {
        let run = Run(startDate: start)
        context.insert(run)
        return run
    }

    private func record(_ count: Int, into run: Run, from first: Int = 0) {
        for second in first..<(first + count) {
            run.record(RouteSample(timestamp: start.addingTimeInterval(Double(second)), latitude: Double(second) * 3 / 111_111,
                                   longitude: 0, horizontalAccuracy: 5, speed: 3, speedAccuracy: 0.3))
        }
    }

    private func chunkCount() throws -> Int {
        try context.fetchCount(FetchDescriptor<RouteChunk>())
    }

    @Test func fixesGoIntoChunksNotOntoTheRoute() throws {
        let run = makeRun()
        record(Run.chunkSize + 5, into: run)
        #expect(run.routeSamplesValue?.isEmpty ?? true)
        #expect(try chunkCount() == 1)
        // Reading the route sees every fix, written or still waiting.
        #expect(run.routeReadings.count == Run.chunkSize + 5)
        #expect(run.route.count == Run.chunkSize + 5)
        #expect(run.routeReadings.map(\.timestamp) == (0..<(Run.chunkSize + 5)).map { start.addingTimeInterval(Double($0)) })
    }

    @Test func finishingPutsEveryFixOnTheRouteAndDeletesTheChunks() throws {
        let run = makeRun()
        record(2 * Run.chunkSize + 7, into: run)
        run.finish(at: start.addingTimeInterval(200))
        #expect(run.routeSamplesValue?.count == 2 * Run.chunkSize + 7)
        #expect(run.routePackedCountValue == 2 * Run.chunkSize + 7)
        #expect(try chunkCount() == 0)
        #expect(WatchRunRecord(run)?.route.count == 2 * Run.chunkSize + 7)
    }

    @Test func discardingDeletesTheChunks() throws {
        let run = makeRun()
        record(Run.chunkSize * 2, into: run)
        run.discard(at: start.addingTimeInterval(200))
        #expect(try chunkCount() == 0)
    }

    @Test func pausingWritesTheFixesWaiting() throws {
        let run = makeRun()
        record(3, into: run)
        #expect(try chunkCount() == 0)
        run.pause(at: start.addingTimeInterval(3))
        #expect(try chunkCount() == 1)
    }

    @Test func distanceKeepsUpFixByFix() {
        let run = makeRun()
        record(11, into: run)
        #expect(abs(run.distanceMeters - 30) < 2 * DistanceEstimator.countingStep)
    }

    @Test func theLastFixTimeCountsFixesInChunks() {
        let run = makeRun()
        record(Run.chunkSize + 4, into: run)
        #expect(run.lastRecordedDate == start.addingTimeInterval(Double(Run.chunkSize + 3)))
    }

    @Test func aRunPickedUpAfterTheAppClosedCarriesOnFromItsChunks() throws {
        let run = makeRun()
        record(Run.chunkSize + 10, into: run)
        try context.save()
        let id = run.runID
        // The app closed: the ten fixes not yet in a chunk are lost, the chunk is kept.
        let fresh = ModelContext(container)
        let reloaded = try #require(try fresh.fetch(FetchDescriptor<Run>(predicate: #Predicate { $0.runIDValue == id })).first)
        #expect(reloaded.routeReadings.count == Run.chunkSize)
        record(Run.chunkSize, into: reloaded, from: Run.chunkSize + 10)
        // The new chunk follows the old one rather than taking its place.
        let chunks = try fresh.fetch(RouteChunk.descriptor(for: id))
        #expect(chunks.map(\.indexValue) == [0, 1])
        reloaded.finish(at: start.addingTimeInterval(500))
        #expect(reloaded.routeSamplesValue?.count == 2 * Run.chunkSize)
    }

    @Test func chunksLeftByRunsNoLongerRecordingAreDeleted() throws {
        let kept = UUID()
        context.insert(RouteChunk(runID: kept, index: 0, count: 0, data: Data()))
        context.insert(RouteChunk(runID: UUID(), index: 0, count: 0, data: Data()))
        RouteChunk.deleteLeftovers(in: context, keeping: [kept])
        let left = try context.fetch(FetchDescriptor<RouteChunk>())
        #expect(left.map(\.runIDValue) == [kept])
    }

    @Test func chunksNeverJoinTheSyncedSchema() {
        let synced = Set(WindRunSchema.schema.entities.map(\.name))
        #expect(!synced.contains("RouteChunk"))
        #expect(Set(WindRunSchema.fullSchema.entities.map(\.name)).contains("RouteChunk"))
    }

    @Test func anExistingRunsStoreOpensWithTheNewRecordingStoreBesideIt() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "chunks-upgrade-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let id: UUID
        do {
            // The store as the app before this change left it: runs only, one configuration.
            let old = try ModelContainer(for: WindRunSchema.schema, configurations: ModelConfiguration(
                schema: WindRunSchema.schema, url: folder.appending(path: "runs.store"), cloudKitDatabase: .none))
            let run = Run(startDate: start)
            old.mainContext.insert(run)
            run.finish(at: start.addingTimeInterval(60))
            try old.mainContext.save()
            id = run.runID
        }
        let upgraded = try WindRunSchema.openContainer(in: folder)
        #expect(try upgraded.mainContext.fetch(FetchDescriptor<Run>()).map(\.runID) == [id])
        let run = Run(startDate: start)
        upgraded.mainContext.insert(run)
        record(Run.chunkSize, into: run)
        try upgraded.mainContext.save()
        #expect(try upgraded.mainContext.fetchCount(FetchDescriptor<RouteChunk>()) == 1)
    }
}
