import SwiftData
import SwiftUI

struct ImportDataView: View {
    var body: some View {
        List {
            Section {
                NavigationLink {
                    StravaImportView()
                } label: {
                    SettingsRowLabel(title: "Strava", detail: "An account export (ZIP) or activities.csv.") {
                        Image(systemName: "doc.text")
                    }
                }
            } footer: { Text("Choose the app your workouts came from.") }
        }
        .navigationTitle("Import Data")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct ImportedWorkoutsView: View {
    @Query private var workouts: [Run]
    @State private var search = ""
    @AppStorage(DistanceUnit.storageKey) private var unit = DistanceUnit.kilometers

    init() {
        let source = Run.stravaDistanceMethod
        _workouts = Query(filter: #Predicate<Run> { $0.distanceMethodValue == source },
                          sort: \.startDateValue, order: .reverse)
    }

    var body: some View {
        let results = workouts.filter { run in
            search.isEmpty || [run.notes, run.sport.name, run.startDate.formatted(date: .abbreviated, time: .omitted)]
                .contains { $0.localizedCaseInsensitiveContains(search) }
        }
        List(results) { run in
            NavigationLink {
                RunDetailView(run: run)
            } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Text(run.notes.split(separator: "\n").first.map(String.init) ?? run.sport.name)
                    Text("\(run.startDate.formatted(date: .abbreviated, time: .shortened)) · \(RunFormat.distance(run.distanceMeters, unit: unit))")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .overlay {
            if workouts.isEmpty { ContentUnavailableView("No imported workouts", systemImage: "tray") }
            else if results.isEmpty { ContentUnavailableView.search(text: search) }
        }
        .searchable(text: $search, prompt: "Search imported workouts")
        .navigationTitle("View Imported Data")
        .navigationBarTitleDisplayMode(.inline)
    }
}
