//
//  LiveRunTests.swift
//  Wind Run Tests
//

import Foundation
import SwiftData
import Testing
@testable import WindRun

@MainActor
struct LiveRunTests {
    private let start = Date(timeIntervalSinceReferenceDate: 0)
    private let container = WindRunSchema.makeContainer(inMemory: true)

    private func makeRun() -> Run {
        let run = Run(startDate: start)
        container.mainContext.insert(run)
        return run
    }

    private func status(_ state: LiveRunStatus.State, id: UUID = UUID(), elapsed: TimeInterval = 60) -> LiveRunStatus {
        LiveRunStatus(runID: id, device: .watch, sport: .running, state: state, elapsed: elapsed, meters: 200,
                      currentPace: 300, averagePace: 310, beatsPerMinute: 140)
    }

    @Test func statusTravelsAsJSON() throws {
        let sent = status(.running)
        let data = try #require(sent.encoded())
        #expect(LiveRunStatus.decode(data) == sent)
        // Readings only: nothing about where the run is.
        let text = try #require(String(data: data, encoding: .utf8))
        #expect(!text.contains("latitude") && !text.contains("longitude"))
    }

    @Test func runningTimeCountsOnUntilPaused() {
        let received = Date(timeIntervalSinceReferenceDate: 1_000)
        #expect(status(.running).elapsed(at: received.addingTimeInterval(5), receivedAt: received) == 65)
        #expect(status(.paused).elapsed(at: received.addingTimeInterval(5), receivedAt: received) == 60)
    }

    @Test func endedRunIsNotShownAgainByALateReading() {
        let link = LiveRunLink()
        let id = UUID()
        link.receive(status(.running, id: id))
        #expect(link.remote?.runID == id)
        link.receive(status(.ended, id: id))
        #expect(link.remote == nil)
        link.receive(status(.running, id: id))
        #expect(link.remote == nil)
    }

    @Test func distanceCountsOnAtThePaceBetweenReadings() {
        let received = Date(timeIntervalSinceReferenceDate: 1_000)
        // 300 s per km is 3.33 m a second.
        #expect(abs(status(.running).meters(at: received.addingTimeInterval(0.6), receivedAt: received) - 202) < 0.001)
        // Never guesses more than a few seconds on.
        #expect(abs(status(.running).meters(at: received.addingTimeInterval(60), receivedAt: received) - 210) < 0.001)
        #expect(status(.paused).meters(at: received.addingTimeInterval(5), receivedAt: received) == 200)
    }

    @Test func timeOnTheWayIsAddedBack() {
        let arrived = Date(timeIntervalSinceReferenceDate: 1_000)
        var sent = status(.running)
        sent.sentAt = arrived.addingTimeInterval(-0.12)
        #expect(abs(sent.readingTime(arrivedAt: arrived).timeIntervalSince(arrived) + 0.12) < 0.0001)
        // A clock far out is not believed.
        sent.sentAt = arrived.addingTimeInterval(-30)
        #expect(sent.readingTime(arrivedAt: arrived) == arrived.addingTimeInterval(-1.5))
        sent.sentAt = arrived.addingTimeInterval(5)
        #expect(sent.readingTime(arrivedAt: arrived) == arrived)
        sent.sentAt = nil
        #expect(sent.readingTime(arrivedAt: arrived) == arrived)
    }

    @Test func pauseHereIsNotUndoneByAReadingAlreadyOnItsWay() {
        let link = LiveRunLink()
        let id = UUID()
        link.receive(status(.running, id: id), at: .now)
        link.send(.pause)
        #expect(link.remote?.state == .paused)
        // Sent before the Pause arrived.
        link.receive(status(.running, id: id), at: .now)
        #expect(link.remote?.state == .paused)
        // The other device agrees.
        link.receive(status(.paused, id: id), at: .now)
        #expect(link.remote?.state == .paused)
        // From then on readings are believed again.
        link.receive(status(.running, id: id), at: .now)
        #expect(link.remote?.state == .running)
    }

    @Test func pendingPauseGivesWayAfterAWhile() {
        let link = LiveRunLink()
        let id = UUID()
        link.receive(status(.running, id: id), at: .now)
        link.send(.pause)
        link.receive(status(.running, id: id), at: .now.addingTimeInterval(LiveRunLink.commandSettle + 1))
        #expect(link.remote?.state == .running)
    }

    @Test func linkTestPercentiles() {
        let stats = LinkProbeStats(channel: .message, samples: [40, 10, 30, 20, 50, 60, 70, 80, 90, 100], lost: 1)
        #expect(stats.minimum == 10)
        #expect(stats.maximum == 100)
        #expect(stats.average == 55)
        #expect(stats.median == 50)
        #expect(stats.p95 == 100)
        #expect(LinkProbeStats.percentile(0.5, of: []) == nil)
    }

    @Test func quietAfterNoWord() {
        let link = LiveRunLink()
        let now = Date.now
        link.receive(status(.running), at: now)
        #expect(!link.isQuiet(at: now.addingTimeInterval(5)))
        #expect(link.isQuiet(at: now.addingTimeInterval(LiveRunLink.quietAfter + 1)))
    }

    @Test func appleDistanceStandsInUntilTheFirstGPSFix() {
        let run = makeRun()
        run.recordAppleDistance(120)
        #expect(run.distanceMeters == 120)
        #expect(run.distanceMethod == DistanceEstimator.appleMethod)

        // GPS carries on from Apple's distance once it finds a fix.
        for second in 30...40 {
            run.record(RouteSample(timestamp: start.addingTimeInterval(Double(second)), latitude: Double(second) * 3 / 111_111,
                                   longitude: 0, horizontalAccuracy: 5, speed: 3, speedAccuracy: 0.3))
        }
        #expect(run.distanceMethod == DistanceEstimator.appleThenTrackMethod)
        // The smoothed line reads the 30 m of GPS within a few centimeters, not exactly.
        #expect(abs(run.distanceMeters - 150) < 0.1)
        // Apple's distance after that is kept beside it, not used.
        let measured = run.distanceMeters
        run.recordAppleDistance(400)
        #expect(run.distanceMeters == measured)
        #expect(run.appleDistanceMeters == 400)
    }

    @Test func appleDistanceIsNotUsedOnceGPSCounts() {
        let run = makeRun()
        for second in 0...10 {
            run.record(RouteSample(timestamp: start.addingTimeInterval(Double(second)), latitude: Double(second) * 3 / 111_111,
                                   longitude: 0, horizontalAccuracy: 5, speed: 3, speedAccuracy: 0.3))
        }
        let measured = run.distanceMeters
        run.recordAppleDistance(500)
        #expect(run.distanceMeters == measured)
        #expect(abs(run.distanceMeters - 30) < 0.1)
        #expect(run.distanceMethod == DistanceEstimator.method)
    }
}
