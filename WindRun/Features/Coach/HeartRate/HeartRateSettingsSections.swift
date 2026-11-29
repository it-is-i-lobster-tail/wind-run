//
//  HeartRateSettingsSections.swift
//  Wind Run
//

import SwiftUI

/// The heart-rate switch (IN-17) in plan settings: one yes or no, since the app finds the source on its own, then the
/// Show only choice and a lab-tested maximum. Its "Heart rate" is the Heart rate switch in Settings, so turning it on
/// or off in either place changes both. Setup doesn't ask.
struct HeartRateSettingsSections: View {
    @Binding var settings: HeartRateSettings

    var body: some View {
        Section {
            // Named as in Settings, so it reads as the one app-wide switch rather than a second, coach-only one.
            Toggle("Heart rate", isOn: $settings.enabled)
                .onChange(of: settings.enabled) { _, isOn in Trace.changed("Plan settings", "Use heart rate", to: isOn) }
        } footer: {
            Text("\(HeartRateSettings.sameSwitchNote) \(HeartRateSettings.question)")
        }
        if settings.enabled {
            Section {
                Picker("Coaching", selection: $settings.useForCoaching) {
                    Text("Ease-off cues").tag(true)
                    Text("Show only").tag(false)
                }
                .onChange(of: settings.useForCoaching) { _, isOn in
                    Trace.changed("Plan settings", "Use heart rate for coaching", to: isOn ? "On" : "Show only")
                }
                if settings.useForCoaching {
                    OptionalNumberField(title: "Lab-tested maximum (bpm)", value: $settings.labMax)
                }
            } footer: {
                VStack(alignment: .leading, spacing: 6) {
                    if settings.useForCoaching, let labMax = settings.labMax, !HeartRateZones.plausibleMax.contains(labMax) {
                        Label("A maximum is between \(Int(HeartRateZones.plausibleMax.lowerBound)) and \(Int(HeartRateZones.plausibleMax.upperBound)) bpm, so this one isn't used.", systemImage: "exclamationmark.triangle")
                            .foregroundStyle(.orange)
                    }
                    Text("\(HeartRateSettings.sourceNote) \(HeartRateSettings.showOnlyHint) A lab-tested maximum lowers the ceiling for easy runs. \(HeartRateSettings.privacyNote)")
                }
            }
        }
    }
}
