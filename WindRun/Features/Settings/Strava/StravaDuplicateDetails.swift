import SwiftData
import SwiftUI

struct StravaDuplicateDetails: View {
    let row: StravaImportReview.Row
    let matches: [StravaMatch]
    let source: StravaExport
    let summariesOnly: Bool

    @Environment(\.modelContext) private var context
    @State private var series: [ComparisonSeries] = []
    @State private var labels: [UUID: String] = [:]
    @State private var failure: String?

    var body: some View {
        Group {
            if let failure {
                ContentUnavailableView("Comparison unavailable", systemImage: "exclamationmark.circle", description: Text(failure))
            } else if series.isEmpty {
                ProgressView("Loading workouts…")
            } else {
                ProgressComparison(group: .open(for: row.activity.sport), runs: series.map(\.run),
                                   initialSeries: series, importLabels: labels)
            }
        }
        .navigationTitle("Workout details")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
    }

    private func load() async {
        var sessions: [ComparisonSeries] = []
        var names: [UUID: String] = [:]

        func add(_ activity: StravaActivity, sourceLabel: String) async throws {
            let recording = summariesOnly ? StravaRecording() : try? await source.recording(for: activity)
            try Task.checkCancellation()
            let run = activity.makeRun(recording: recording ?? StravaRecording())
            sessions.append(ComparisonSeries(run))
            let name = activity.name.isEmpty ? activity.sport.name : activity.name
            names[run.runID] = "\(sourceLabel) · \(name)" + (recording == nil ? " (summary only)" : "")
        }

        do {
            try await add(row.activity, sourceLabel: "Under review")
            for match in matches {
                try Task.checkCancellation()
                if match.saved {
                    let id = match.id
                    var query = FetchDescriptor<Run>(predicate: #Predicate { $0.runIDValue == id })
                    query.fetchLimit = 1
                    guard let run = try context.fetch(query).first else {
                        failure = "A matching workout is no longer in your history."
                        return
                    }
                    sessions.append(ComparisonSeries.cached(run))
                    names[id] = "Wind Run · \(match.title)"
                } else if let activity = source.activities.first(where: { $0.id == match.id }) {
                    try await add(activity, sourceLabel: "In this export")
                }
            }
            labels = names
            series = sessions
        } catch {
            if !Task.isCancelled { failure = error.localizedDescription }
        }
    }
}
