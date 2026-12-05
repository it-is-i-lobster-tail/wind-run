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
}
