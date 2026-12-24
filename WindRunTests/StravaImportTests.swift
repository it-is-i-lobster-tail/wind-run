import CoreLocation
import Foundation
import SwiftData
import Testing
@testable import WindRun

@MainActor
struct StravaImportTests {
    private final class FixtureBundle {}

    @Test func archiveReviewAndNativeConsumers() async throws {
        let url = try #require(Bundle(for: FixtureBundle.self).url(forResource: "StravaSample", withExtension: "zip"))
        let source = try StravaExport(url: url)
        let activities = source.activities
        let first = try #require(activities.first)
        #expect(first.name == "Morning, easy")
        #expect(first.meters == 1103)
        #expect(source.skipped == 1)

        let review = StravaImportReview(activities: activities + [first], skipped: source.skipped, saved: [])
        #expect(review.rows.count == 2)
        #expect(review.alreadyPresent == 1)
        #expect(review.selected == [first.id])
        #expect(review.rows[1].matches.first?.id == first.id)

        let container = WindRunSchema.makeContainer(inMemory: true)
        let writer = ModelContext(container)
        let recording = try await source.recording(for: first)
        #expect(try review.rows[0].save(recording: recording, in: writer) == .inserted)
        #expect(try review.rows[0].save(recording: recording, in: writer) == .alreadyImported)

        let reader = ModelContext(container)
        let saved = try #require(reader.fetch(FetchDescriptor<Run>()).first)
        #expect(saved.status == .complete)
        #expect(saved.distanceMeters == 1103)
        #expect(saved.activeDuration() == 285)
        #expect(saved.routeReadings.count == 2)
        #expect(saved.heartRateSamples.map(\.beatsPerMinute) == [140, 141])
        #expect(HistoryMapStart(saved) != nil)
        #expect(ComparisonSeries(saved).coordinates.first?.count == 2)
        #expect(RecentRunsReader.appRuns(in: reader).first?.climb == 25)
        let repeatReview = StravaImportReview(activities: activities, skipped: 0, saved: [saved])
        #expect(repeatReview.alreadyPresent == 1)
        #expect(repeatReview.selected.isEmpty)
        #expect(repeatReview.rows.first?.matches.first?.saved == true)

        let native = Run(startDate: first.start)
        native.finish(at: first.start.addingTimeInterval(330))
        native.distanceMetersValue = 1099
        #expect(StravaImportReview(activities: [first], skipped: 0, saved: [native]).selected.isEmpty)
        let otherStore = WindRunSchema.makeContainer(inMemory: true)
        let otherContext = otherStore.mainContext
        otherContext.insert(native)
        try otherContext.save()
        #expect(try review.rows[0].save(recording: recording, in: otherContext) == .needsReview)
        let override = StravaImportReview(activities: [first], skipped: 0, saved: [native])
        #expect(try override.rows[0].save(recording: recording, in: otherContext) == .inserted)
        #expect(try otherContext.fetchCount(FetchDescriptor<Run>()) == 2)
        native.startDateValue = first.start.addingTimeInterval(86400)
        #expect(StravaImportReview(activities: [first], skipped: 0, saved: [native]).selected == [first.id])
    }

    @Test func healthSupplementFillsOnlyMissingStreamsAndPersistsForComparison() throws {
        let day = Date(timeIntervalSince1970: 1_720_200_000)
        var extra = StravaHealthSupplement()
        extra.samples.append(date: day, latitude: 42, longitude: -71, altitude: 10, bpm: 140)
        extra.samples.append(date: day.addingTimeInterval(15), latitude: 42.001, longitude: -71, altitude: 12, bpm: 146)
        var original = StravaRecording()
        original.append(date: day, latitude: 40, longitude: -72, altitude: 0, bpm: nil)
        let mixed = extra.filling(original)
        #expect(mixed.route.count == 1 && mixed.route.first?.latitudeValue == 40)
        #expect(mixed.heart.map(\.bpm) == [140, 146])
        original.heart = [(day, 150)]
        #expect(extra.filling(original).heart.map(\.bpm) == [150])

        let csv = "Activity ID,Activity Date,Activity Name,Activity Type,Elapsed Time,Distance\n7,2024-07-05T22:40:00Z,Run,Run,1200,4"
        let activity = try #require(StravaExport.parse(Data(csv.utf8)).0.first)
        let review = StravaImportReview(activities: [activity], skipped: 0, saved: [])
        let store = WindRunSchema.makeContainer(inMemory: true)
        #expect(try review.rows[0].save(recording: extra.filling(StravaRecording()), in: store.mainContext) == .inserted)
        let saved = try #require(ModelContext(store).fetch(FetchDescriptor<Run>()).first)
        #expect(saved.heartRateSamples.count == 2)
        #expect(!ComparisonSeries(saved).coordinates.isEmpty)
    }

    @Test func healthReviewUsesTheActivityWindowAcrossMidnight() throws {
        let start = try Date.ISO8601FormatStyle().parse("2024-07-05T23:58:00Z")
        let activity = DateInterval(start: start, duration: 1800)
        func matches(offset: TimeInterval, duration: TimeInterval) -> Bool {
            StravaHealthReview.matches(DateInterval(start: start.addingTimeInterval(offset), duration: duration), activity: activity)
        }
        #expect(matches(offset: 150, duration: 1770))
        #expect(matches(offset: -90, duration: 1700))
        #expect(!matches(offset: -300, duration: 310))
        #expect(!matches(offset: 1800, duration: 1800))
        #expect(!matches(offset: -3600, duration: 1800))
    }

    @Test func xmlTracksPreserveTimeLocationHeightAndHeart() throws {
        let time = "2026-01-01T12:00:00.250Z"
        let gpx = """
        <gpx xmlns:h="urn:test"><trk><trkseg><trkpt lat="42" lon="-71"><time>\(time)</time><ele>10</ele>
        <extensions><h:hr>145</h:hr></extensions></trkpt></trkseg></trk></gpx>
        """
        let tcx = """
        <TrainingCenterDatabase><Activities><Activity><Lap><Track><Trackpoint><Time>\(time)</Time>
        <Position><LatitudeDegrees>42</LatitudeDegrees><LongitudeDegrees>-71</LongitudeDegrees></Position>
        <AltitudeMeters>10</AltitudeMeters><HeartRateBpm><Value>145</Value></HeartRateBpm>
        </Trackpoint></Track></Lap></Activity></Activities></TrainingCenterDatabase>
        """
        for (name, text) in [("1.gpx", gpx), ("2.tcx", tcx)] {
            let recording = try StravaRecording.decode(Data(text.utf8), filename: name)
            #expect(recording.route.first?.latitudeValue == 42)
            #expect(recording.route.first?.altitudeValue == 10)
            #expect(recording.heart.first?.bpm == 145)
        }
        #expect(throws: (any Error).self) { try StravaExport.parse(Data("random,csv".utf8)) }
    }

    @Test func pointsAtZeroZeroAreLeftOutButKeepTheirHeartRate() throws {
        func point(_ second: Int, _ lat: Double, _ lon: Double) -> String {
            """
            <Trackpoint><Time>2026-01-01T12:00:0\(second)Z</Time><Position><LatitudeDegrees>\(lat)</LatitudeDegrees>
            <LongitudeDegrees>\(lon)</LongitudeDegrees></Position><HeartRateBpm><Value>14\(second)</Value></HeartRateBpm></Trackpoint>
            """
        }
        // The equator and the prime meridian are real places on their own.
        let points = [point(0, 0, 0), point(1, 0, 6.5), point(2, 51.5, 0), point(3, 0, 0)].joined()
        let tcx = "<TrainingCenterDatabase><Activities><Activity><Lap><Track>\(points)</Track></Lap></Activity></Activities></TrainingCenterDatabase>"
        let recording = try StravaRecording.decode(Data(tcx.utf8), filename: "1.tcx")
        #expect(recording.route.map(\.latitudeValue) == [0, 51.5])
        #expect(recording.route.map(\.longitudeValue) == [6.5, 0])
        #expect(recording.heart.map(\.bpm) == [140, 141, 142, 143])
    }

    /// Runs imported before points at 0, 0 were left out still have them stored.
    @Test(arguments: [true, false]) func pointsAtZeroZeroAlreadyStoredAreNotUsed(packed: Bool) throws {
        let start = Date(timeIntervalSince1970: 1_720_200_000)
        let stored = (0..<60).map { i in
            let empty = i < 3 || i == 30
            return RouteReading(timestamp: start.addingTimeInterval(Double(i) * 5), latitude: empty ? 0 : 42 + Double(i) * 0.0001,
                                longitude: empty ? 0 : -71 + 0.0005 * sin(Double(i) / 4), altitude: 10, horizontalAccuracy: -1, verticalAccuracy: -2)
        }
        let container = WindRunSchema.makeContainer(inMemory: true)
        let run = Run(startDate: start)
        container.mainContext.insert(run)
        run.statusValue = .complete
        run.endDateValue = start.addingTimeInterval(300)
        run.distanceMetersValue = 700
        run.distanceMethodValue = Run.stravaDistanceMethod
        if packed { run.packRoute(stored) } else { run.routeSamplesValue = stored.map(RouteSample.init) }
        try container.mainContext.save()

        #expect(run.routeReadings.count == 56)
        #expect(!run.routeReadings.contains { !$0.hasPosition })
        #expect(run.startLocation?.coordinate.latitude == stored[3].latitudeValue)
        #expect((run.activeRoute.last?.meters ?? .infinity) < 1000)
        let places = ComparisonSeries(run).coordinates.flatMap { $0 }
        #expect(!places.isEmpty)
        #expect(places.allSatisfy { $0.latitude > 41 })
        let facts = WorkoutSearchRouteFacts.make(WorkoutSearchRouteFacts.Input(run: run))
        #expect(facts.leftOutFixes)
        #expect(facts.cells.count < 20)
        // Nothing stored is rewritten.
        #expect((packed ? run.packedRoute : run.sampleReadings) == stored)
        // Wind Run's own recordings are read just as they were saved.
        run.distanceMethodValue = DistanceEstimator.method
        #expect(run.routeReadings == stored)
        #expect(run.startLocation?.coordinate.latitude == 0)
    }

    @Test func oversizedManifestsAreRefused() throws {
        let header = "Activity ID,Activity Date,Activity Name,Activity Type,Elapsed Time,Distance\n"
        let row = "7,2024-07-05T22:40:00Z,Run,Run,1200,4\n"
        let atLimit = header + String(repeating: row, count: StravaExport.rowLimit)
        #expect(try StravaExport.parse(Data(atLimit.utf8)).0.count == StravaExport.rowLimit)
        #expect(throws: StravaError.self) { try StravaExport.parse(Data((atLimit + row).utf8)) }
        #expect(throws: StravaError.self) { try StravaExport.parse(Data(count: StravaExport.manifestByteLimit + 1)) }
    }
}
