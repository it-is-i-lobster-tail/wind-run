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
    @State private var skipped: Set<UUID> = []
    @State private var pendingOnly = true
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
            if review == nil && !busy {
                Section {
                    Button("Choose Strava Export", systemImage: "doc") { choosing = true }
                } footer: {
                    Text("Choose a ZIP from Files for routes and heart rate, or activities.csv for workout summaries. Review your workouts before saving.")
                }
            }
            if let message { Section { Text(message) } }
            if busy {
                ProgressView(saving ? "Importing \(progress) of \(selected.count)…" : "Reading export…")
            } else if let review {
                reviewSections(review)
            }
        }
        .navigationTitle("Strava")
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

    @ViewBuilder private func reviewSections(_ review: StravaImportReview) -> some View {
        let pending = review.rows.count - selected.count - skipped.count
        Section {
            Text("Confirm the workouts you want to import. Check possible duplicates against your history or another recording in this export.")
            Text("\(selected.count) confirmed · \(skipped.count) skipped · \(pending) to review")
                .monospacedDigit()
            Button(selected.count == 1 ? "Import 1 workout" : "Import \(selected.count) workouts") {
                busy = true
                progress = 0
                saving = true
            }
            .disabled(selected.isEmpty || pending > 0 || !selected.isDisjoint(with: healthChecks.keys))
        } footer: {
            if review.alreadyPresent > 0 { Text("Already included or imported: \(review.alreadyPresent)") }
            if review.skipped > 0 { Text("Unsupported or incomplete activities: \(review.skipped)") }
        }
        Section {
            ForEach(review.rows.filter { !pendingOnly || (!selected.contains($0.id) && !skipped.contains($0.id)) }) { row in
                workoutRow(row)
            }
            if pendingOnly && pending == 0 {
                Text("Review complete. Turn off “To review only” to change a choice.").foregroundStyle(.secondary)
            }
        } header: {
            HStack {
                Text("Workouts")
                Spacer()
                Toggle("To review only", isOn: $pendingOnly)
                    .fixedSize().textCase(nil)
            }
        }
        Section {
            if review.rows.contains(where: { $0.matches.isEmpty && !selected.contains($0.id) && !skipped.contains($0.id) }) {
                Button("Confirm remaining workouts without matches") {
                    selected.formUnion(review.rows.filter { $0.matches.isEmpty && !skipped.contains($0.id) }.map(\.id))
                }
            }
            Button("Choose another export", systemImage: "doc") { choosing = true }
        }
    }

    private func workoutRow(_ row: StravaImportReview.Row) -> some View {
        let confirmed = selected.contains(row.id)
        let omitted = skipped.contains(row.id)
        return VStack(alignment: .leading, spacing: 8) {
            Text(summariesOnly ? "Strava CSV" : "Strava export").font(.caption).foregroundStyle(.secondary)
            Text(row.activity.name.isEmpty ? row.activity.sport.name : row.activity.name).font(.headline)
            Text(summary(row.activity.start, row.activity.meters, row.activity.elapsed)).font(.subheadline)
            ForEach(row.matches) { match in
                VStack(alignment: .leading, spacing: 2) {
                    Label(match.saved ? "Possible duplicate in Wind Run" : "Possible duplicate in this export", systemImage: "square.on.square")
                        .foregroundStyle(.orange)
                    Text("\(match.title) · \(summary(match.date, match.meters, match.seconds))").foregroundStyle(.secondary)
                }.font(.caption)
            }
            StravaHealthToggle(enabled: Binding(
                get: { healthChecks[row.id] != nil || supplements[row.id] != nil },
                set: { setHealth($0, for: row.activity) }
            ), status: supplements[row.id]?.summary).font(.footnote)
            HStack {
                Button(confirmed ? "Confirmed" : "Confirm", systemImage: confirmed ? "checkmark.circle.fill" : "checkmark") {
                    skipped.remove(row.id)
                    selected.insert(row.id)
                }.tint(.green)
                Button(omitted ? "Skipped" : "Skip") {
                    selected.remove(row.id)
                    skipped.insert(row.id)
                    setHealth(false, for: row.activity)
                }.tint(.secondary)
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .controlSize(.small)
        }.padding(.vertical, 3)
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
        selected = []
        skipped = []
        pendingOnly = true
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
