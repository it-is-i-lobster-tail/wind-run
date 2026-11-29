//
//  HapticsSection.swift
//  Wind Run
//

import SwiftUI

/// Haptics settings shared by the iPhone and watch. Both choices follow the runner between devices.
struct HapticsSection: View {
    @AppStorage(HapticDevices.storageKey) private var devices = HapticDevices.both
    @AppStorage(HapticPattern.storageKey) private var pattern = HapticPattern.standard
    @AppStorage(DistanceUnit.storageKey) private var unit = DistanceUnit.kilometers

    var body: some View {
        Section {
            Picker("Buzz on", selection: $devices) {
                ForEach(HapticDevices.allCases) { devices in
                    Text(devices.name).tag(devices)
                }
            }

            if devices != .off {
                Picker("Pattern", selection: $pattern) {
                    ForEach(HapticPattern.allCases) { pattern in
                        Text(pattern.name).tag(pattern)
                    }
                }

                Button("Feel a sample", systemImage: "hand.tap") {
                    Trace.tap("Settings", "Feel a sample", ["pattern": pattern.rawValue])
                    StepHaptics.sample(pattern)
                }
            }
        } header: {
            Text("Haptics")
        } footer: {
            Text(footer)
        }
    }

    private var footer: String {
        #if os(watchOS)
        return devices.includesThisDevice
            ? "Buzzes for steps, goals, pauses, and resumes."
            : "Watch haptics are off."
        #else
        guard devices != .off else { return "No buzzes when a step changes, a goal is reached, or auto-pause stops or starts the clock." }
        let events = "Buzzes when a step changes, a goal is reached, or auto-pause stops or starts the clock."
        // With both on, each device still only buzzes for the runs it records.
        let which = devices == .both ? " The iPhone buzzes on iPhone runs, the watch on watch runs." : ""
        return "\(events) \(pattern.summary(unit: unit))\(which)"
        #endif
    }
}
