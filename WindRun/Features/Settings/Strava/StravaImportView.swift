import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct StravaImportView: View {
    @Environment(\.modelContext) private var context
    @AppStorage(DistanceUnit.storageKey) private var unit = DistanceUnit.kilometers
    @State private var useAppleHealth = false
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
    @State private var detailID: UUID?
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
                    Text("Choose a ZIP from Files for routes and heart rate, or activities.csv for workout summaries. Review any possible duplicates before saving.")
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
        .navigationDestination(item: $detailID) { id in
            if let export, let review, let row = review.rows.first(where: { $0.id == id }) {
                StravaDuplicateDetails(row: row, matches: review.comparisonMatches(for: row), source: export, summariesOnly: summariesOnly)
            }
        }
        .fileImporter(isPresented: $choosing, allowedContentTypes: [.zip, .commaSeparatedText]) { result in
            do {
                let url = try result.get()
                busy = true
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
            Toggle("Fill gaps from Apple Health", isOn: $useAppleHealth)
        } footer: {
            Text("For every workout you import, look for missing GPS routes and heart-rate readings in Apple Health.")
        }
        Section {
            Text("\(selected.count) ready to import · \(skipped.count) skipped · \(pending) to review")
                .monospacedDigit()
            Button(selected.count == 1 ? "Import 1 workout" : "Import \(selected.count) workouts") {
                busy = true
                progress = 0
                saving = true
            }
            .disabled(selected.isEmpty || pending > 0)
        } footer: {
            if review.alreadyPresent > 0 { Text("Already included or imported: \(review.alreadyPresent)") }
            if review.skipped > 0 { Text("Unsupported or incomplete activities: \(review.skipped)") }
        }
        Section {
            ForEach(review.rows.filter { !pendingOnly || (!selected.contains($0.id) && !skipped.contains($0.id)) }) { row in
                workoutRow(row, matches: review.comparisonMatches(for: row))
            }
            if pendingOnly && pending == 0 {
                Text("No duplicates left to review.").foregroundStyle(.secondary)
            }
        } header: {
            HStack {
                Text("Workouts")
                Spacer()
                Toggle("Issues only", isOn: $pendingOnly)
                    .fixedSize().textCase(nil)
            }
        }
    }

    private func workoutRow(_ row: StravaImportReview.Row, matches: [StravaMatch]) -> some View {
        let name = row.activity.name.isEmpty ? row.activity.sport.name : row.activity.name
        return VStack(alignment: .leading, spacing: 6) {
            Button { detailID = row.id } label: {
                VStack(alignment: .leading, spacing: 5) {
                    Text(name).font(.headline)
                    Text(summary(row.activity.start, row.activity.meters, row.activity.elapsed))
                        .font(.subheadline).foregroundStyle(.secondary)
                    if !matches.isEmpty {
                        Label(matches.count == 1 ? "1 possible duplicate" : "\(matches.count) possible duplicates",
                              systemImage: "square.on.square").font(.caption.weight(.medium)).foregroundStyle(.orange)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }.buttonStyle(.plain)
            HStack(spacing: 8) {
                action("Import", tint: selected.contains(row.id) ? .green : .accentColor) {
                    skipped.remove(row.id)
                    selected.insert(row.id)
                }.accessibilityAddTraits(selected.contains(row.id) ? .isSelected : [])
                action("Skip", tint: skipped.contains(row.id) ? .orange : .secondary) {
                    selected.remove(row.id)
                    skipped.insert(row.id)
                }.accessibilityAddTraits(skipped.contains(row.id) ? .isSelected : [])
                action("Details", tint: .primary) { detailID = row.id }
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
        .background {
            Color.clear.contentShape(Rectangle()).onTapGesture { detailID = row.id }.accessibilityHidden(true)
        }
        .listRowInsets(EdgeInsets())
    }

    private func action(_ title: LocalizedStringKey, tint: Color, perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            Text(title).font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: 34)
                .background(tint.opacity(0.12), in: Capsule())
                .frame(minHeight: 44).contentShape(Rectangle())
        }
        .foregroundStyle(tint)
        .buttonStyle(.plain)
    }

    @concurrent private static func open(_ url: URL) async throws -> StravaExport { try StravaExport(url: url) }

    private func summary(_ date: Date, _ meters: Double, _ seconds: Double) -> String {
        "\(date.formatted(date: .abbreviated, time: .shortened)) · \(RunFormat.distance(meters, unit: unit)) · \(RunFormat.duration(seconds))"
    }

    private func prepare(_ source: StravaExport) throws {
        let review = StravaImportReview(activities: source.activities, skipped: source.skipped,
                                        saved: try context.fetch(FetchDescriptor<Run>()))
        self.export = source
        self.review = review
        selected = review.selected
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
                var completed = recording
                if useAppleHealth {
                    let supplement = try? await StravaHealthReview.check(activity,
                        missingRoute: recording.route.isEmpty && activity.sport.usesGPS,
                        missingHeart: recording.heart.isEmpty)
                    try Task.checkCancellation()
                    completed = supplement?.filling(recording) ?? recording
                }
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
                useAppleHealth = false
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
