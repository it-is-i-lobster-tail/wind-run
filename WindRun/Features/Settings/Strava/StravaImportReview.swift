import Foundation
import SwiftData

struct StravaMatch: Identifiable {
    let id: UUID
    let title: String
    let date: Date
    let meters: Double
    let seconds: TimeInterval
    let saved: Bool

    func resembles(_ activity: StravaActivity) -> Bool {
        if meters > 0 && activity.meters > 0,
           abs(meters - activity.meters) <= max(100, max(meters, activity.meters) * 0.05) {
            return true
        }
        return abs(seconds - activity.elapsed) <= max(60, max(seconds, activity.elapsed) * 0.05)
    }
}

struct StravaImportReview {
    struct Row: Identifiable {
        let activity: StravaActivity
        let matches: [StravaMatch]
        var id: UUID { activity.id }
    }

    var rows: [Row] = []
    var selected: Set<UUID> = []
    private var laterMatches: [UUID: [StravaMatch]] = [:]

    func comparisonMatches(for row: Row) -> [StravaMatch] {
        row.matches + (laterMatches[row.id] ?? [])
    }

    var alreadyPresent = 0
    let skipped: Int

    init(activities: [StravaActivity], skipped: Int, saved: [Run], calendar: Calendar = .current) {
        self.skipped = skipped
        var known = Set(saved.map(\.runID))
        var byDay: [Date: [StravaMatch]] = [:]
        for run in saved where run.status == .complete {
            let match = StravaMatch(id: run.runID, title: run.sport.name, date: run.startDate, meters: run.distanceMeters,
                                    seconds: run.endDate?.timeIntervalSince(run.startDate) ?? 0, saved: true)
            byDay[calendar.startOfDay(for: match.date), default: []].append(match)
        }
        for activity in activities {
            guard known.insert(activity.id).inserted else { alreadyPresent += 1; continue }
            let day = calendar.startOfDay(for: activity.start)
            let matches = byDay[day, default: []].filter { $0.resembles(activity) }
            rows.append(Row(activity: activity, matches: matches))
            if matches.isEmpty {
                selected.insert(activity.id)
            }
            let candidate = StravaMatch(id: activity.id, title: activity.name, date: activity.start,
                                        meters: activity.meters, seconds: activity.elapsed, saved: false)
            for earlier in matches where !earlier.saved {
                laterMatches[earlier.id, default: []].append(candidate)
            }
            byDay[day, default: []].append(candidate)
        }
    }
}

extension StravaImportReview.Row {
    enum SaveResult { case inserted, alreadyImported, needsReview }

    /// Check again after decoding the recording. A watch or iCloud sync may have added a workout since review.
    func save(recording: StravaRecording, in context: ModelContext) throws -> SaveResult {
        let day = Calendar.current.dateInterval(of: .day, for: activity.start)!
        let start = day.start, end = day.end, id = activity.id
        let current = try context.fetch(FetchDescriptor<Run>(predicate: #Predicate {
            ($0.startDateValue >= start && $0.startDateValue < end) || $0.runIDValue == id
        }))
        if current.contains(where: { $0.runID == id }) { return .alreadyImported }
        let refreshed = StravaImportReview(activities: [activity], skipped: 0, saved: current)
        let reviewed = Set(matches.map(\.id))
        if refreshed.rows.first?.matches.contains(where: { !reviewed.contains($0.id) }) == true { return .needsReview }
        context.insert(activity.makeRun(recording: recording))
        try context.save()
        return .inserted
    }
}

extension StravaActivity {
    @MainActor func makeRun(recording: StravaRecording) -> Run {
        let run = Run(sport: sport, startDate: start)
        run.runIDValue = id
        run.notesValue = [name, notes].filter { !$0.isEmpty }.joined(separator: "\n")
        run.statusValue = .complete
        run.endDateValue = start.addingTimeInterval(elapsed)
        run.distanceMetersValue = meters
        run.activeCaloriesValue = calories
        run.importedMovingSecondsValue = moving
        run.importedClimbMetersValue = climb
        run.distanceMethodValue = Run.stravaDistanceMethod
        run.gpsTrackMetersValue = nil
        run.timeZoneIdentifierValue = nil
        let route = recording.route.sorted { $0.timestamp < $1.timestamp }
        run.packRoute(route)
        if !route.isEmpty && !run.hasPackedRoute {
            run.routeSamplesValue = route.map(RouteSample.init)
        }
        run.heartRateSamplesValue = recording.heart.map { HeartRateSample(timestamp: $0.date, beatsPerMinute: $0.bpm) }
        run.pausesValue = recording.pauses.compactMap { interval in
            let from = max(start, interval.start)
            let to = min(start.addingTimeInterval(elapsed), interval.end)
            guard to > from else { return nil }
            let pause = RunPause(startDate: from)
            pause.end(at: to)
            return pause
        }
        return run
    }
}
