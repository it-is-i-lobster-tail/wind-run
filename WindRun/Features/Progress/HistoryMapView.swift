import CoreLocation
import MapKit
import SwiftData
import SwiftUI

struct HistoryMapView: View {
    let openSearch: () -> Void
    @Query(sort: \Run.startDateValue, order: .reverse) private var history: [Run]

    var body: some View {
        let completed = history.filter { $0.status == .complete }
        NavigationStack {
            WorkoutStartMap(starts: completed.compactMap { HistoryMapStart($0) })
                .safeAreaInset(edge: .bottom) {
                    Button(action: openSearch) {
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
    @State private var selection: [HistoryMapCluster.Group]?
    @State private var scale = HistoryMapScale(rect: .init(x: 0, y: 0, width: 1, height: 1),
                                              latitude: 0, viewWidth: 1)

    var body: some View {
        GeometryReader { geometry in
            Map(position: $camera, scope: mapScope) {
                UserAnnotation()
                ForEach(HistoryMapCluster.make(starts, scale: scale)) { cluster in
                    Annotation("", coordinate: cluster.anchor.point.coordinate) {
                        HistoryClusterButton(cluster: cluster, showsTypes: scale.showsTypes) {
                            selection = cluster.groups
                        }
                    }
                    .annotationTitles(.hidden)
                }
            }
            .onMapCameraChange(frequency: .onEnd) { context in
                scale = HistoryMapScale(rect: context.rect, latitude: context.region.center.latitude,
                                        viewWidth: geometry.size.width)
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
                if groups.count == 1, let group = groups.first {
                    HistoryGroupDestination(group: group) { selection = nil }
                } else {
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
            }
            .onAppear {
                if locationManager.authorizationStatus == .notDetermined {
                    locationManager.requestWhenInUseAuthorization()
                }
            }
        }
    }
}

private struct HistoryClusterButton: View {
    let cluster: HistoryMapCluster
    let showsTypes: Bool
    let open: () -> Void

    var body: some View {
        let groups = showsTypes ? cluster.groups : []
        let visible = groups.prefix(groups.count > 4 ? 3 : 4)
        Button(action: open) {
            Group {
                if showsTypes {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4),
                                             count: min(2, groups.count)), spacing: 4) {
                        ForEach(visible) { group in
                            HStack(spacing: 3) {
                                WorkoutGlyph(value: group.type.symbol)
                                Text(group.runs.count, format: .number)
                            }
                        }
                        if groups.count > 4 { Text("+\(groups.count - visible.count)") }
                    }
                    .frame(width: groups.count == 1 ? 52 : 108)
                } else {
                    Text(cluster.starts.count, format: .number)
                        .padding(.horizontal, 5)
                }
            }
            .font(.subheadline.bold().monospacedDigit())
            .foregroundStyle(.white)
            .padding(5)
            .background(.indigo, in: .rect(cornerRadius: 14))
            .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(.white, lineWidth: 2) }
            .shadow(color: .black.opacity(0.22), radius: 3, y: 2)
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(cluster.starts.count == 1 ? "1 workout" : "\(cluster.starts.count) workouts")
        .accessibilityValue(groups.map { "\($0.type.title), \($0.runs.count)" }.joined(separator: ". "))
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
