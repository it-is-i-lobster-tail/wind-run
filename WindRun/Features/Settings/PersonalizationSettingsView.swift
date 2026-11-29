//
//  PersonalizationSettingsView.swift
//  Wind Run
//
//  How Wind Run fits you: units, your weight for calories, and what you hear and feel while you run.
//

import SwiftUI

struct PersonalizationSettingsView: View {
    @AppStorage(DistanceUnit.storageKey) private var unit = DistanceUnit.kilometers
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @AppStorage(WorkoutSearchSession.toolSearchKey) private var toolSearch = false

    private var unitPicker: some View {
        Picker("Units", selection: $unit) {
            ForEach(DistanceUnit.allCases) { unit in
                Text("\(unit.systemName) (\(unit.symbol))").tag(unit)
            }
        }
    }

    var body: some View {
        Form {
            Section {
                // At the accessibility text sizes a menu's value cuts to "Impe…l (mi)", so both show as rows.
                if dynamicTypeSize.isAccessibilitySize {
                    unitPicker.pickerStyle(.inline).labelsHidden()
                } else {
                    unitPicker
                }
            } header: {
                Text("Units")
            } footer: {
                Text("Distance, pace, height and weight all follow this.")
            }

            Section {
                BodyWeightRow(unit: unit)
            } header: {
                Text("Body")
            } footer: {
                Text("Used to work out the calories each workout burns. A newer weight in Apple Health replaces it. It syncs with your other settings when iCloud Sync is on.")
            }

            Section {
                Toggle("Use Apple Intelligence for search", isOn: $toolSearch)
            } header: {
                Text("Workout history")
            } footer: {
                Text("On supported devices, submitting a search can use the on-device model. Standard search is available on every device.")
            }

            PaceCalloutSection()
            HapticsSection()
        }
        .navigationTitle("Personalization")
        .navigationBarTitleDisplayMode(.inline)
        .traceScreen("Personalization")
    }
}

/// The runner's weight in their units, for calories. Clearing it turns calories off.
private struct BodyWeightRow: View {
    let unit: DistanceUnit
    @AppStorage(BodyWeight.storageKey) private var kilograms: Double = 0

    var body: some View {
        OptionalNumberField(title: "Weight (\(unit.weightSymbol))", value: Binding(
            get: {
                guard BodyWeight.range.contains(kilograms) else { return nil }
                return BodyWeight.displayed(kilograms, unit: unit)
            },
            set: { value in
                guard let value else {
                    kilograms = 0
                    return
                }
                let typed = BodyWeight.kilograms(fromDisplayed: value, unit: unit)
                // Part way through typing, such as the 7 of 72, isn't a weight yet.
                if BodyWeight.range.contains(typed) { BodyWeight.save(typed) }
            }
        ))
        // The field reads its value when it appears, so it starts again when the units change.
        .id(unit)
    }
}

#Preview("Personalization") {
    NavigationStack { PersonalizationSettingsView() }
}
