//
//  WaypointLegViews.swift
//  Wind Run
//

import MapKit
import SwiftUI

struct ActiveWaypointLeg: View {
    let progress: WaypointProgress
    @State private var path: MKRoute?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if progress.finished {
                Label("Route complete", systemImage: "flag.checkered")
            } else {
                Text("\(progress.effort.name) to \(progress.destination)").font(.headline)
                if let start = progress.start {
                    WaypointMap(workout: progress.workout, start: start, progress: progress, route: path)
                        .frame(height: 160)
                }
            }
        }
        .task(id: progress.target) {
            path = nil
            guard let target = progress.target, let origin = progress.position else { return }
            let request = MKDirections.Request()
            request.source = MKMapItem(location: origin.location, address: nil)
            request.destination = MKMapItem(location: target.location, address: nil)
            request.transportType = progress.workout.activity == .ride ? .cycling : .walking
            let result = try? await MKDirections(request: request).calculate().routes.first
            if !Task.isCancelled { path = result }
        }
    }

}

struct WaypointLocationDetail: View {
    let point: RoutePoint
    @State private var resolved: (point: RoutePoint, address: String)?

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            if let resolved, resolved.point == point {
                Text(resolved.address).font(.subheadline).foregroundStyle(.primary)
            }
            Text(verbatim: "\(point.latitude.formatted(.number.precision(.fractionLength(5)))), \(point.longitude.formatted(.number.precision(.fractionLength(5))))")
                .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
        }
        .task(id: point) {
            resolved = nil
            guard let request = MKReverseGeocodingRequest(location: point.location),
                  let item = try? await request.mapItems.first, !Task.isCancelled else { return }
            if let address = item.address?.shortAddress ?? item.name ?? item.address?.fullAddress, !address.isEmpty {
                resolved = (point, address)
            }
        }
    }
}

struct WaypointEndField: View {
    @Binding var end: WaypointEnd?
    var phaseName: String?
    @Environment(\.waypointSlots) private var slots
    @Environment(\.waypointSport) private var sport
    @State private var editing = false

    private var pin: WaypointEnd? { end?.point == nil ? nil : end }

    var body: some View {
        Button {
            editing = true
        } label: {
            HStack {
                Image(systemName: pin == nil ? "mappin.and.ellipse" : "mappin.circle.fill")
                    .foregroundStyle(Color.accentColor)
                VStack(alignment: .leading, spacing: 3) {
                    if let pin, let point = pin.point {
                        Text(pin.name).lineLimit(2).truncationMode(.tail)
                        WaypointLocationDetail(point: point)
                    } else {
                        Text("Set location on map")
                    }
                }
                Spacer()
                if pin != nil { Image(systemName: "checkmark").foregroundStyle(Color.accentColor).accessibilityHidden(true) }
            }
        }
        .fullScreenCover(isPresented: $editing) {
            let field = WaypointSlot(phase: phaseName ?? "Main End", end: end) { end = $0 }
            let ordered = slots.contains { $0.id == field.id } ? slots.map { $0.id == field.id ? field : $0 } : slots + [field]
            NavigationStack {
                WorkoutWaypointPicker(slots: ordered, selected: field.id)
                    .environment(\.waypointSport, sport)
            }
        }
    }
}
