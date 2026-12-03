//
//  RouteBatchTests.swift
//  Wind Run Tests
//

import Foundation
import SwiftData
import Testing
@testable import WindRun

/// Fixes go into the store a batch at a time, since each change to the route costs as much as the route is
/// long. Everything that reads the route sees them all.
@MainActor
struct RouteBatchTests {
    private let start = Date(timeIntervalSinceReferenceDate: 0)
    private let container = WindRunSchema.makeContainer(inMemory: true)

    private func record(_ count: Int, into run: Run, from first: Int = 0) {
        for second in first..<(first + count) {
            run.record(RouteSample(timestamp: start.addingTimeInterval(Double(second)), latitude: Double(second) * 3 / 111_111,
                                   longitude: 0, horizontalAccuracy: 5, speed: 3, speedAccuracy: 0.3))
        }
    }

    private func makeRun() -> Run {
        let run = Run(startDate: start)
        container.mainContext.insert(run)
        return run
    }

    @Test func fixesGoInABatchAtATime() {
        let run = makeRun()
        let extra = 5
        record(Run.routeBatchSize + extra, into: run)
        #expect(run.routeSamplesValue?.count == Run.routeBatchSize)
        // Reading the route puts the rest in first.
        #expect(run.route.count == Run.routeBatchSize + extra)
        #expect(run.routeSamplesValue?.count == Run.routeBatchSize + extra)
    }

    @Test func pausingAndFinishingPutEveryFixIn() {
        let run = makeRun()
        record(3, into: run)
        run.pause(at: start.addingTimeInterval(3))
        #expect(run.routeSamplesValue?.count == 3)
        run.resume(at: start.addingTimeInterval(10))
        record(4, into: run, from: 10)
        run.finish(at: start.addingTimeInterval(20))
        #expect(run.routeSamplesValue?.count == 7)
        #expect(run.routeReadings.count == 7)
    }

    @Test func theLastFixTimeCountsFixesStillWaiting() {
        let run = makeRun()
        record(4, into: run)
        #expect(run.lastRecordedDate == start.addingTimeInterval(3))
    }

    @Test func distanceKeepsUpBetweenBatches() {
        let run = makeRun()
        record(11, into: run)
        // 10 gaps of 3 m, counted as each fix came, not when its batch went in.
        #expect(abs(run.distanceMeters - 30) < 2 * DistanceEstimator.countingStep)
    }
}
