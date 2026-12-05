import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct StravaImportView: View {
    @Environment(\.modelContext) private var context
    @AppStorage(DistanceUnit.storageKey) private var unit = DistanceUnit.kilometers
    @State private var healthChecks: [UUID: Task<Void, Never>] = [:]
    @State private var supplements: [UUID: StravaHealthSupplement] = [:]
    @State private var choosing = false
    @State private var busy = false
    @State private var message: String?
    @State private var export: StravaExport?
    @State private var review: StravaImportReview?
    @State private var selected: Set<UUID> = []
    @State private var summariesOnly = false
    @State private var progress = 0
    @State private var saving = false
    @State private var request: ImportRequest?

    private struct ImportRequest: Identifiable {
        let id = UUID()
        let url: URL
    }

    var body: some View {
        List {
            Section {
                Button("Choose Strava Export…") { choosing = true }
                    .disabled(busy)
            } footer: {
                Text("Choose your Strava account export ZIP to include GPS and heart rate. Choose activities.csv to import workout summaries only.")
            }
            if let message { Section { Text(message) } }
            if busy {
                ProgressView(saving ? "Importing \(progress) of \(selected.count)…" : "Reading export…")
            } else if let review {
                Section {
                    Button("Import Selected (\(selected.count))") {
                        busy = true
                        progress = 0
                        saving = true
                    }
                    .disabled(selected.isEmpty || !selected.isDisjoint(with: healthChecks.keys))
                    if review.alreadyPresent > 0 { Text("Already included or imported: \(review.alreadyPresent)") }
                    if review.skipped > 0 { Text("Unsupported or incomplete activities skipped: \(review.skipped)") }
                } footer: {
                    Text("Check the workouts you want to keep. Similar distances or elapsed times on the same day are flagged so you can compare the recordings.")
                }
                Section("Workouts") {
                    ForEach(review.rows) { row in
                        VStack(alignment: .leading, spacing: 6) {
                            Toggle(isOn: Binding(get: { selected.contains(row.id) }, set: { keep in
                                if keep { selected.insert(row.id) } else { selected.remove(row.id) }
                            })) {
                                Text(row.activity.name.isEmpty ? row.activity.sport.name : row.activity.name)
                                    .font(.headline)
                            }
                            Text(summary(row.activity.start, row.activity.meters, row.activity.elapsed))
                            StravaHealthToggle(enabled: Binding(
                                get: { healthChecks[row.id] != nil || supplements[row.id] != nil },
                                set: { setHealth($0, for: row.activity) }
                            ), status: supplements[row.id]?.summary)
                            ForEach(row.matches) { match in
                                Label("Possible duplicate · \(match.saved ? "Wind Run history" : "This export")", systemImage: "square.on.square")
                                Text("\(match.title) · \(summary(match.date, match.meters, match.seconds))")
                            }
                        }
                        .font(.footnote)
                    }
                }
            }
        }
        .navigationTitle("Import from Strava")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear { clearHealthChecks() }
        .fileImporter(isPresented: $choosing, allowedContentTypes: [.zip, .commaSeparatedText]) { result in
            do {
                let url = try result.get()
                busy = true
                clearHealthChecks()
                review = nil
                export = nil
                message = nil
                request = ImportRequest(url: url)
            } catch {
                if (error as NSError).code != NSUserCancelledError { message = error.localizedDescription }
            }
        }
        .task(id: request?.id) {
            guard let request else { return }
            do {
                let source = try await Self.open(request.url)
                try Task.checkCancellation()
                summariesOnly = request.url.pathExtension.lowercased() == "csv"
                try prepare(source)
                if summariesOnly { message = "This CSV contains workout summaries. To add GPS or heart rate, choose the ZIP or turn on Apple Health below." }
            } catch { message = error.localizedDescription }
            self.request = nil
            busy = false
        }
        .task(id: saving) {
            guard saving, let export, let review else { return }
            await save(export, review)
            saving = false
            busy = false
        }
        .traceScreen("Import from Strava")
    }

    @concurrent private static func open(_ url: URL) async throws -> StravaExport { try StravaExport(url: url) }

    private func summary(_ date: Date, _ meters: Double, _ seconds: Double) -> String {
        "\(date.formatted(date: .abbreviated, time: .shortened)) · \(RunFormat.distance(meters, unit: unit)) · \(RunFormat.duration(seconds))"
    }

    private func clearHealthChecks() {
        for task in healthChecks.values { task.cancel() }
        healthChecks.removeAll()
        supplements.removeAll()
    }

    private func setHealth(_ enabled: Bool, for activity: StravaActivity) {
        let id = activity.id
        healthChecks.removeValue(forKey: id)?.cancel()
        supplements.removeValue(forKey: id)
        guard enabled, let export else { return }
        healthChecks[id] = Task {
            let result: StravaHealthSupplement
            do {
                let original = summariesOnly ? StravaRecording() : try await export.recording(for: activity)
                try Task.checkCancellation()
                result = try await StravaHealthReview.check(activity, missingRoute: original.route.isEmpty && activity.sport.usesGPS,
                                                           missingHeart: original.heart.isEmpty)
            } catch {
                result = StravaHealthSupplement(notes: ["Couldn’t check this activity. Turn off and on to try again."])
            }
            guard !Task.isCancelled else { return }
            supplements[id] = result
            healthChecks[id] = nil
        }
    }

    private func prepare(_ source: StravaExport) throws {
        let review = StravaImportReview(activities: source.activities, skipped: source.skipped,
                                        saved: try context.fetch(FetchDescriptor<Run>()))
        self.export = source
        self.review = review
        selected = review.selected
    }

    private func save(_ source: StravaExport, _ review: StravaImportReview) async {
        let writer = ModelContext(context.container)
        writer.autosaveEnabled = false
        var imported = 0
        var importedCount: String { imported == 1 ? "1 workout" : "\(imported) workouts" }
        var failed: [String] = []
        var changed = false
        do {
            for row in review.rows where selected.contains(row.id) {
                try Task.checkCancellation()
                let activity = row.activity
                let recording: StravaRecording
                do {
                    recording = summariesOnly ? StravaRecording() : try await source.recording(for: activity)
                } catch {
                    failed.append(activity.name)
                    progress += 1
                    continue
                }
                try Task.checkCancellation()
                let completed = supplements[row.id]?.filling(recording) ?? recording
                switch try row.save(recording: completed, in: writer) {
                case .inserted: imported += 1
                case .alreadyImported: break
                case .needsReview: changed = true
                }
                if changed { break }
                progress += 1
            }
            if changed {
                try prepare(source)
                message = "Imported \(importedCount). Your history changed during import. Review the new possible duplicates before continuing."
            } else {
                clearHealthChecks()
                self.export = nil
                self.review = nil
                message = "Imported \(importedCount)."
                if !failed.isEmpty {
                    message = "Imported \(importedCount). Skipped \(failed.count) with unreadable recordings, including \(failed.prefix(3).joined(separator: ", ")). You can import their summaries using activities.csv."
                }
            }
        } catch {
            writer.rollback()
            message = "Imported \(importedCount) before stopping. \(error.localizedDescription)"
        }
    }
}
