import CoreLocation
import MapKit
import SwiftData
import SwiftUI

struct HistoryMapView: View {
    /// Opens Search history over the tabs.
    let openSearch: () -> Void
    @Query(sort: \Run.startDateValue, order: .reverse) private var history: [Run]

    var body: some View {
        let completed = history.filter { $0.status == .complete }
        NavigationStack {
            WorkoutStartMap(starts: completed.compactMap { HistoryMapStart($0) })
                .safeAreaInset(edge: .bottom) {
                    Button {
                        Trace.tap("Map", "History")
                        openSearch()
                    } label: {
                        HStack {
                            Image(systemName: "list.bullet")
                            VStack(alignment: .leading) {
                                Text("History").font(.title2.bold())
                                Text(completed.isEmpty ? "No completed workouts yet" : "\(completed.count) workouts")
                                    .font(.subheadline).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right").foregroundStyle(.secondary)
                        }
                        .padding()
                        .glassEffect(.clear.tint(Color(uiColor: .systemBackground).opacity(0.45)).interactive(), in: .rect(cornerRadius: 22))
                    }.buttonStyle(.plain).padding(.horizontal).padding(.bottom, 6)
                }
        }
    }
}

private struct WorkoutStartMap: View {
    let starts: [HistoryMapStart]
    @Namespace private var mapScope
    @State private var camera: MapCameraPosition = .userLocation(fallback: .automatic)
    @State private var locationManager = CLLocationManager()
    @State private var selectedPin: UUID?
    @State private var selection: [HistoryMapCluster.Group]?
    @State private var scale = HistoryMapScale(mapWidth: 1, viewWidth: 1)

    var body: some View {
        GeometryReader { geometry in
            let pins = HistoryMapCluster.make(starts, scale: scale)
            Map(position: $camera, selection: $selectedPin, scope: mapScope) {
                UserAnnotation()
                ForEach(pins) { pin in
                    if let leading = pin.groups.first {
                        workoutMarker(pin, type: leading.type)
                    }
                }
            }
            .onMapCameraChange(frequency: .continuous) { context in
                let next = HistoryMapScale(mapWidth: context.rect.width, viewWidth: geometry.size.width)
                if scale != next { scale = next }
            }
            .onChange(of: selectedPin) { _, id in
                if let id, let pin = pins.first(where: { $0.id == id }) {
                    selection = pin.groups
                }
            }
            .onChange(of: selection == nil) { _, closed in
                if closed { selectedPin = nil }
            }
            .mapStyle(.standard(pointsOfInterest: .excludingAll))
            .mapControls { }
            .toolbar(.hidden, for: .navigationBar)
            .overlay(alignment: .topTrailing) {
                VStack(spacing: 8) {
                    Button {
                        withAnimation { camera = .userLocation(fallback: .automatic) }
                    } label: {
                        Image(systemName: "location")
                            .font(.title3.weight(.semibold))
                            .frame(width: 44, height: 44)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Color.accentColor)
                    .glassEffect(.regular.interactive(), in: Circle())
                    .accessibilityLabel("Center on my location")
                    MapCompass(scope: mapScope)
                }
                .padding(.trailing, 16)
                .padding(.top, 8)
            }
            .mapScope(mapScope)
            .navigationDestination(item: $selection) { groups in
                List(groups) { group in
                    NavigationLink {
                        HistoryGroupDestination(group: group) { selection = nil }
                    } label: {
                        HStack {
                            Label { Text(group.type.title) } icon: { WorkoutGlyph(value: group.type.symbol) }
                            Spacer()
                            Text(group.runs.count, format: .number).foregroundStyle(.secondary)
                        }
                    }
                }
                .navigationTitle("Workouts here")
            }
            .onAppear {
                if locationManager.authorizationStatus == .notDetermined {
                    locationManager.requestWhenInUseAuthorization()
                }
            }
        }
    }

    @MapContentBuilder
    private func workoutMarker(_ pin: HistoryMapCluster, type: HistoryWorkoutType) -> some MapContent {
        let count = pin.starts.count
        let title = count == 1 ? "1 workout" : "\(count.formatted()) workouts"
        let coordinate = pin.anchor.point.coordinate
        let image = type.symbol.hasPrefix("workout.") ? Image(type.symbol) : Image(systemName: type.symbol)
        Marker(coordinate: coordinate) {
            Label { Text(title) } icon: { image }
        }
        .tint(.indigo)
        .annotationTitles(.hidden)
        .tag(pin.id)

        // MapKit draws native marker titles at a fixed weight.
        Annotation("", coordinate: coordinate, anchor: .top) {
            Text(title)
                .font(.caption.bold())
                .foregroundStyle(.primary)
                .shadow(color: Color(uiColor: .systemBackground), radius: 1)
                .fixedSize()
                .padding(.top, 3)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .annotationTitles(.hidden)
    }
}

private struct HistoryGroupDestination: View {
    let group: HistoryMapCluster.Group
    let closeAfterDeletion: () -> Void
    @AppStorage(DistanceUnit.storageKey) private var unit = DistanceUnit.kilometers

    var body: some View {
        if group.runs.count == 1, let run = group.runs.first {
            RunDetailView(run: run, closeAfterDeletion: closeAfterDeletion)
        } else {
            List(group.runs) { run in
                NavigationLink { RunDetailView(run: run, closeAfterDeletion: closeAfterDeletion) } label: {
                    VStack(alignment: .leading) {
                        Text(RunFormat.distance(run.distanceMeters, unit: unit)).font(.headline)
                        Text(RunFormat.startDateAndTime(run.startDate, in: run.recordedTimeZone))
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle(group.type.title)
        }
    }
}
