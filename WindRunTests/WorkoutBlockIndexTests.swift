import Foundation
import SwiftData
import Testing
@testable import WindRun

struct WorkoutBlockIndexTests {
    // Project test coordinates into block (0,0), with x/y in kilometers.
    private func fix(_ x: Double, _ y: Double, meters: Double = 0, stretch: Int = 0) -> WorkoutRouteProfile.Fix {
        let columns = (40_000 * cos(2.5 * Double.pi / 180)).rounded()
        return .init(point: .init(latitude: y * 0.009, longitude: x * 360 / columns), meters: meters, stretch: stretch)
    }

    @Test func candidatesIncludeSharedBlocksAndBorderPairs() throws {
        let home = try #require(WorkoutRouteProfile(fixes: [fix(0.96, 0.96)]))
        var lookup = WorkoutBlockIndex()
        func insert(_ x: Double, _ y: Double) throws -> UUID {
            let id = UUID()
            lookup.insert(id, try #require(WorkoutRouteProfile(fixes: [fix(x, y)])))
            return id
        }
        let same = try insert(0.2, 0.2)
        let edge = try insert(1.06, 0.93)
        let diagonal = try insert(1.05, 1.05)
        _ = try insert(1.14, 1.14) // Inside both edge strips, outside the corner radius.
        _ = try insert(1.2, 0.96)
        _ = try insert(25, 25)
        #expect(lookup.candidates(for: home) == [same, edge, diagonal])
        lookup.remove(diagonal, try #require(WorkoutRouteProfile(fixes: [fix(1.05, 1.05)])))
        #expect(lookup.candidates(for: home) == [same, edge])
    }

    @Test(arguments: [35.0, -35.0])
    func boundaryCandidatesAreLocalAndBidirectional(latitude: Double) throws {
        func route(_ offset: Double, _ longitude: Double) throws -> WorkoutRouteProfile {
            try #require(WorkoutRouteProfile(fixes: [.init(point: .init(latitude: latitude + offset,
                                                                          longitude: longitude), meters: 0, stretch: 0)]))
        }
        let a = try route(-0.0089, -0.0001), b = try route(0.0089, 0.0001)
        let aID = UUID(), bID = UUID()
        var index = WorkoutBlockIndex()
        index.insert(aID, a)
        index.insert(bID, b)
        index.insert(UUID(), try route(0.0092, 0))
        index.insert(UUID(), try route(0.001, 20))
        #expect(index.candidates(for: a) == [aID, bID])
        #expect(index.candidates(for: b).contains(aID))
        index.remove(bID, b)
        #expect(index.candidates(for: a) == [aID])
    }

    @Test @MainActor func crossBandRepeatGetsOverlapCreditInBothDirections() throws {
        func record(_ start: Double) throws -> WorkoutSearchRecord {
            let latitudes = [start, 35, 35.001, 35.002, 35.003, 35.004]
            let longitudes = latitudes.indices.map { -97 + Double($0) / 100 }
            let fixes = latitudes.indices.map { i in
                WorkoutRouteProfile.Fix(point: .init(latitude: latitudes[i], longitude: longitudes[i]),
                                        meters: Double(i) * 900, stretch: 0)
            }
            return .init(id: UUID(), date: .now, sport: "running", type: "free", title: "", notes: "",
                         distance: 4500, duration: 1500, place: nil,
                         cells: WorkoutSearchSimilarity.cells(latitudes: latitudes, longitudes: longitudes),
                         profile: try #require(WorkoutRouteProfile(fixes: fixes)))
        }
        let a = try record(34.99999), b = try record(35.00001)
        for (source, target) in [(a, b), (b, a)] {
            let result = WorkoutSearchEngine.search(.init(filters: [.similar(source.id, "Like this run")]), in: [a, b])
            #expect(result.ids == [target.id])
        }
    }

    @Test @MainActor func finishedWorkoutUpdatesCachedMatchesBothWays() async throws {
        let store = WindRunSchema.makeContainer(inMemory: true)
        let index = WorkoutSearchIndex(persists: false) { _ in nil }
        func run() -> Run {
            let start = Date.now
            let run = Run(startDate: start)
            store.mainContext.insert(run)
            for i in 0..<8 {
                run.record(RouteSample(timestamp: start.addingTimeInterval(Double(i) * 10),
                                       latitude: 32.8, longitude: -96.7 + Double(i) * 0.0003,
                                       altitude: 100, horizontalAccuracy: 3, verticalAccuracy: 3))
            }
            return run
        }
        let a = run(), b = run(), c = run()
        a.finish(at: a.startDate.addingTimeInterval(80))
        b.finish(at: b.startDate.addingTimeInterval(80))
        await index.update(for: [a, b, c])
        let original = try #require(index.facts[a.runID]?.similarityScores?[b.runID])
        #expect(index.facts[b.runID]?.similarityScores?[a.runID] == original)
        #expect(index.facts[c.runID] == nil)

        c.finish(at: c.startDate.addingTimeInterval(80))
        await index.update(for: [c])
        #expect(index.facts[a.runID]?.similarityScores?.count == 2)
        #expect(index.facts[c.runID]?.similarityScores?.count == 2)
        // A stored row answers the search even without live route geometry.
        var records = try [a, b, c].map { run in
            let stored = try JSONEncoder().encode(index.facts[run.runID])
            return WorkoutSearchRecord(run: run, facts: try JSONDecoder().decode(WorkoutSearchFacts.self, from: stored))
        }
        for i in records.indices { records[i].profile = nil }
        let result = WorkoutSearchEngine.search(.init(filters: [.similar(c.runID, "Like this run")]), in: records)
        #expect(Set(result.ids) == [a.runID, b.runID])

        c.workoutTypeValue = "cycling"
        await index.update(for: [c])
        #expect(index.facts[c.runID]?.similarityScores == [:])
        #expect(index.facts[a.runID]?.similarityScores == [b.runID: original])
        index.forget(b.runID)
        #expect(index.facts[a.runID]?.similarityScores == [:])
        await index.placesSettled()
    }

    @Test @MainActor func cachedResultsRespectSportAndExactScoreBoundaries() {
        func record(_ sport: String) -> WorkoutSearchRecord {
            .init(id: UUID(), date: .now, sport: sport, type: "free", title: "", notes: "",
                  distance: 5000, duration: 1500, place: nil)
        }
        for sport in ["running", "hiking", "cycling"] {
            var target = record(sport)
            let best = record(sport), upper = record(sport), lower = record(sport), hidden = record(sport)
            let otherSports = ["running", "hiking", "cycling"].filter { $0 != sport }.map(record)
            target.similarityScores = [best.id: 0.60.nextUp, upper.id: 0.60, lower.id: 0.15, hidden.id: 0.15.nextDown]
            for other in otherSports { target.similarityScores?[other.id] = 1 }
            let result = WorkoutSearchEngine.search(.init(filters: [.similar(target.id, "Like this workout")]),
                                                    in: [target, best, upper, lower, hidden] + otherSports)
            #expect(result.ids == [best.id])
            #expect(result.closeIDs == [upper.id, lower.id])
        }
    }

    @Test func sparseRouteVisitsIntermediateBlocksButNeverBridgesAPause() throws {
        let route = try #require(WorkoutRouteProfile(fixes: [
            fix(0.2, 0.5), fix(3.2, 0.5, meters: 3000), fix(9.2, 0.5, meters: 3000, stretch: 1)
        ]))
        #expect(Set(route.blocks.map(\.column)) == [0, 1, 2, 3, 9])
        #expect(abs(route.midway.longitude - fix(1.7, 0.5).point.longitude) < 0.000001)
        #expect(abs(route.center.longitude - fix(4.7, 0.5).point.longitude) < 0.000001)
    }

    @Test @MainActor func exactWeightsAndZeroOverlapCandidate() throws {
        let start = fix(0.1, 0.1)
        let first = try #require(WorkoutRouteProfile(fixes: [start, fix(0.8, 0.1, meters: 700)]))
        let second = try #require(WorkoutRouteProfile(fixes: [start, fix(0.1, 0.7, meters: 600)]))
        func record(_ p: WorkoutRouteProfile, _ cells: [Int64], _ distance: Double) -> WorkoutSearchRecord {
            .init(id: UUID(), date: .now, sport: "running", type: "free", title: "", notes: "",
                  distance: distance, duration: 320, place: nil, cells: cells, profile: p)
        }
        let a = record(first, [1, 2, 3], 700)
        let b = record(second, [2, 3, 4], 600)
        let mid = first.center.meters(to: second.center)
        let end = first.end.meters(to: second.end)
        let rms = sqrt((end * end + 2 * mid * mid) / 4)
        let expected = 0.60 * 0.5 + 0.15 + 0.15 / (1 + rms / 1000) + 0.10 * 600 / 700
        #expect(abs(WorkoutSearchSimilarity.score(a, like: b) - expected) < 1e-8)

        let nearby = record(second, [4, 5], 600)
        let results = WorkoutSearchEngine.search(.init(filters: [.similar(a.id, "Like this run")]), in: [a, nearby])
        #expect(results.closeIDs == [nearby.id])
    }
}
