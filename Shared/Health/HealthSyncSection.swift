//
//  HealthSyncSection.swift
//  Wind Run
//

import SwiftUI

/// The "Save workouts to Health" switch, shared by the iPhone and watch settings.
///
/// Turning it on asks Health for permission. If Health says no, the switch goes back off,
/// since nothing would be saved.
struct HealthSyncSection: View {
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(HealthSync.enabledKey) private var savesToHealth = false
    @State private var access = HealthSync.shared.access

    private let health = HealthSync.shared

    var body: some View {
        Section {
            Toggle("Save workouts to Health", isOn: $savesToHealth)
                .disabled(!health.isAvailable)
            if savesToHealth, access == .denied {
                HealthBlockedRow(what: "Workouts aren't being saved", screen: "Health & Motion")
            }
        } header: {
            Text("Apple Health")
        } footer: {
            Text(footer)
        }
        .onChange(of: savesToHealth) { _, isOn in
            guard isOn else { return }
            Task {
                access = await health.turnOn()
            }
        }
        // Permission can change in the Settings app while Wind Run is in the background.
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                access = health.access
            }
        }
    }

    private var footer: LocalizedStringKey {
        if !health.isAvailable {
            return "Health isn't available on this device."
        }
        if access == .denied {
            #if os(watchOS)
            return "To save workouts, on your iPhone open Settings > Privacy & Security > Health > Wind Run and allow Workouts."
            #else
            return "To save workouts, open Settings > Privacy & Security > Health > Wind Run and allow Workouts."
            #endif
        }
        #if os(watchOS)
        return "Adds each run or ride you finish to Health. Turning this off only stops new workouts."
        #else
        return "Adds each run or ride you finish to the Health app, with its route and calories, so it counts toward your Move ring. Turning this off only stops new workouts. Workouts already in Health stay there."
        #endif
    }
}
