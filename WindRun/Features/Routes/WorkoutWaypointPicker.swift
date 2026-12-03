//
//  WorkoutWaypointPicker.swift
//  Wind Run
//

import MapKit
import SwiftUI

/// The phase or repeat position identifies a pin even when names or coordinates coincide.
struct WaypointSlot: Identifiable {
    let id: String
    let phaseName: String?
    let value: WorkoutWaypoint
    let placed: Bool
    let save: (WorkoutWaypoint) -> Void
    var remove: (() -> Void)?

    init(phase: String, end: WaypointEnd?, save: @escaping (WaypointEnd) -> Void) {
        id = phase
        phaseName = phase
        placed = end?.point != nil
        value = WorkoutWaypoint(name: end?.name ?? phase, point: end?.point ?? .poolStart, effort: .work)
        self.save = { save(.init(name: $0.name, point: $0.point)) }
    }

    init(leg: WorkoutWaypoint, placed: Bool, save: @escaping (WorkoutWaypoint) -> Void, remove: (() -> Void)?) {
        id = leg.id.uuidString
        phaseName = nil
        value = leg
        self.placed = placed
        self.save = save
        self.remove = remove
    }
}

/// Map edits update the workout draft as each pin changes.
struct WorkoutWaypointPicker: View {
    let slots: [WaypointSlot]
    @State private var selected: String
    @State private var edits: [String: WorkoutWaypoint] = [:]

    init(slots: [WaypointSlot], selected: String) {
        self.slots = slots
        _selected = State(initialValue: selected)
    }

    private func placed(_ slot: WaypointSlot) -> WorkoutWaypoint? {
        edits[slot.id] ?? (slot.placed ? slot.value : nil)
    }

    var body: some View {
        if let index = slots.firstIndex(where: { $0.id == selected }) {
            let slot = slots[index]
            let current = placed(slot)
            let previous = slots[..<index].compactMap(placed).last
            let others = slots.filter { $0.id != selected }.compactMap(placed)
            WaypointEditor(waypoint: current ?? slot.value, showsEffort: slot.phaseName == nil,
                           existingPin: current != nil, phaseName: slot.phaseName, remove: slot.remove,
                           otherPins: others, previous: previous ?? others.last,
                           choices: slots.map { ($0.id, placed($0)?.name ?? $0.value.name) },
                           selected: selected, change: { waypoint in
                edits[slot.id] = waypoint
                slot.save(waypoint)
            }, select: { selected = $0 })
            .environment(\.waypointOrigin, previous?.point)
            .id(selected)
        }
    }
}
