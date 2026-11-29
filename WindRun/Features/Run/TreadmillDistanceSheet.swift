//
//  TreadmillDistanceSheet.swift
//  Wind Run
//

import SwiftData
import SwiftUI

/// Why the treadmill distance sheet is open: the end of a treadmill run, or the runner changing it later.
enum TreadmillDistanceAsk: String, Identifiable {
    case atFinish
    case edit

    var id: Self { self }
}

/// The treadmill's own distance for a finished treadmill run: the distance from steps filled in, to keep or
/// change to what the treadmill's console said. What's saved is the run's distance in Wind Run and in Health.
struct TreadmillDistanceSheet: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @AppStorage(DistanceUnit.storageKey) private var unit = DistanceUnit.kilometers

    let run: Run
    let ask: TreadmillDistanceAsk

    @State private var text = ""
    /// The text the box opened with, so saving it untouched keeps the distance to the meter.
    @State private var startingText = ""
    @FocusState private var isFocused: Bool

    private var unitName: String { unit == .kilometers ? "km" : "mi" }
    private var entered: Double? {
        text == startingText ? run.distanceMeters : TreadmillDistanceCheck.meters(from: text, unit: unit)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        TextField("Distance", text: $text)
                            .keyboardType(.decimalPad)
                            .font(.title.monospacedDigit().weight(.semibold))
                            .focused($isFocused)
                            .accessibilityLabel("Treadmill distance in \(unit == .kilometers ? "kilometers" : "miles")")
                        Text(unitName)
                            .font(.title3)
                            .foregroundStyle(.secondary)
                    }
                } header: {
                    Text(ask == .atFinish ? "Does this match the treadmill?" : "Distance")
                } footer: {
                    Text(footer)
                }
            }
            .navigationTitle("Treadmill Distance")
            .navigationBarTitleDisplayMode(.inline)
            .traceScreen("Treadmill distance")
            .toolbar {
                if ask == .edit {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") {
                            Trace.tap("Treadmill distance", "Cancel")
                            dismiss()
                        }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(ask == .atFinish && text == startingText ? "Confirm" : "Save") { save() }
                        .disabled(entered == nil)
                }
            }
        }
        // At the end the runner answers: keeping the distance is an answer too, so it's a button, not a swipe.
        .interactiveDismissDisabled(ask == .atFinish)
        .presentationDetents([.medium])
        .onAppear {
            startingText = TreadmillDistanceCheck.text(run.distanceMeters, unit: unit)
            text = startingText
        }
    }

    private var footer: String {
        let estimate = RunFormat.distance(run.treadmillEstimate, unit: unit)
        switch ask {
        case .atFinish:
            return "Wind Run measured \(estimate) from your steps. If the treadmill shows something else, type its distance."
        case .edit:
            return "Measured from your steps: \(estimate)."
        }
    }

    private func save() {
        guard let entered else { return }
        Trace.tap("Treadmill distance", ask == .atFinish ? "Confirm" : "Save", ["changed": text != startingText])
        TreadmillDistanceCheck.apply(entered, to: run, atFinish: ask == .atFinish, in: modelContext)
        dismiss()
    }
}
