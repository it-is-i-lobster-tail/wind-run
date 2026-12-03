import MapKit
import SwiftUI

struct WaypointBadge: View {
    let number: Int?
    var tint = Color.accentColor

    var body: some View {
        Group {
            if let number { Text("\(number)").font(.caption.bold().monospacedDigit()) }
            else { Image(systemName: "flag.fill").font(.caption2.bold()) }
        }
        .foregroundStyle(.white)
        .frame(width: 25, height: 25)
        .background(tint, in: .circle)
        .overlay { Circle().strokeBorder(.white, lineWidth: 1.5) }
        .accessibilityHidden(true)
    }
}

struct WaypointMap: View {
    let workout: WaypointWorkout
    let start: RoutePoint?
    var progress: WaypointProgress?
    var route: MKRoute?

    private var coordinates: [CLLocationCoordinate2D] {
        let origin = start.map { [$0.coordinate] } ?? []
        return origin + workout.points.map(\.point.coordinate) + (workout.returnsToStart ? origin : [])
    }

    private var region: MKCoordinateRegion {
        let points = (coordinates.isEmpty ? [workout.previewStart.coordinate] : coordinates).map(MKMapPoint.init)
        let bounds = points.reduce(MKMapRect.null) { $0.union(MKMapRect(origin: $1, size: .init(width: 1, height: 1))) }
        let center = MKMapPoint(x: bounds.midX, y: bounds.midY)
        return MKCoordinateRegion(center: center.coordinate,
                                  latitudinalMeters: max(350, bounds.height * MKMetersPerMapPointAtLatitude(center.coordinate.latitude) * 1.6),
                                  longitudinalMeters: max(450, bounds.width * MKMetersPerMapPointAtLatitude(center.coordinate.latitude) * 1.3))
    }

    var body: some View {
        Map(initialPosition: .region(region), interactionModes: [.pan, .zoom]) {
            MapPolyline(coordinates: coordinates)
                .stroke(.accent, style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: [3, 6]))
            if let route { MapPolyline(route.polyline).stroke(.accent, style: StrokeStyle(lineWidth: 5, lineCap: .round)) }
            if let position = progress?.position, let target = progress?.target, route == nil {
                MapPolyline(coordinates: [position.coordinate, target.coordinate])
                    .stroke(.accent, style: StrokeStyle(lineWidth: 4, dash: [7, 4]))
            }
            if let start { Annotation("Start", coordinate: start.coordinate) {
                WaypointBadge(number: nil, tint: .black)
            }.annotationTitles(.hidden) }
            ForEach(Array(workout.points.enumerated()), id: \.element.id) { index, waypoint in
                Annotation(waypoint.name, coordinate: waypoint.point.coordinate) {
                    WaypointBadge(number: index + 1, tint: progress?.leg == index ? .black : .accentColor)
                }.annotationTitles(.hidden)
            }
            if let position = progress?.position {
                Annotation("Current position", coordinate: position.coordinate) {
                    Circle().fill(.blue).frame(width: 15, height: 15)
                        .overlay { Circle().stroke(.white, lineWidth: 3) }
                        .shadow(radius: 2)
                }.annotationTitles(.hidden)
            }
        }
        .mapStyle(.standard(elevation: .flat, emphasis: .muted, pointsOfInterest: .excludingAll))
        .mapControls { MapScaleView() }
        .clipShape(.rect(cornerRadius: 18))
    }
}

extension EnvironmentValues {
    @Entry var waypointSlots: [WaypointSlot] = []
    @Entry var waypointOrigin: RoutePoint?
    @Entry var waypointSport: WorkoutSport = .running
}
