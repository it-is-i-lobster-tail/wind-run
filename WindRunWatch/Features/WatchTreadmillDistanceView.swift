//
//  WatchTreadmillDistanceView.swift
//  Wind Run Watch
//

import SwiftData
import SwiftUI
import WatchKit

/// The end of a treadmill run on the watch: the distance from steps, which the Digital Crown changes to what
/// the treadmill's console says. An indoor ride asks the same about the bike. Confirm keeps it, then the run goes on to the iPhone with it.
struct WatchTreadmillDistanceView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    let run: Run
    let unit: DistanceUnit

    /// The distance in `unit`, as the crown sets it, to two decimals.
    @State private var amount = 0.0
    @State private var startingAmount = 0.0

    /// How far one step of the crown goes. A ride nothing measured starts from 0, so it climbs by tenths.
    private var step: Double { run.sport.isRide && run.distanceMeters <= 0 ? 0.1 : 0.01 }
    private var unitName: String { unit == .kilometers ? "km" : "mi" }

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                Text(question)
                    .font(.footnote)
                    .multilineTextAlignment(.center)
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(amount, format: .number.precision(.fractionLength(2)))
                        .font(.system(.title, design: .rounded).monospacedDigit().weight(.semibold))
                    Text(unitName)
                        .foregroundStyle(.secondary)
                }
                .focusable()
                .digitalCrownRotation($amount, from: 0, through: 200, by: step, sensitivity: .low, isContinuous: false, isHapticFeedbackEnabled: true)
                .accessibilityLabel(run.sport.isRide ? "Ride distance" : "Treadmill distance")
                .accessibilityValue("\(amount.formatted(.number.precision(.fractionLength(2)))) \(unit == .kilometers ? "kilometers" : "miles")")
                .accessibilityAdjustableAction { direction in
                    switch direction {
                    case .increment: amount += step
                    case .decrement: amount = max(0, amount - step)
                    @unknown default: break
                    }
                }
                Text("Turn the Digital Crown to change it.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                // A full accent fill, so the black label reads clearly; the plain tinted fill is too dark for it.
                Button(changed ? "Save" : "Confirm", systemImage: "checkmark") { save() }
                    .buttonStyle(.borderedProminent)
                    .tint(.accentColor)
                    .foregroundStyle(.onAccent)
            }
        }
        .navigationTitle(run.sport.isRide ? "Indoor Ride" : "Treadmill")
        .traceScreen("Watch treadmill distance")
        .onAppear {
            startingAmount = (run.distanceMeters / unit.meters * 100).rounded() / 100
            amount = startingAmount
        }
    }

    private var question: String {
        guard run.sport.isRide else { return "Does this match the treadmill?" }
        return startingAmount > 0 ? "Does this match the bike?" : "How far does the bike say you rode?"
    }

    private var changed: Bool { abs(amount - startingAmount) >= 0.005 }

    private func save() {
        // Untouched, the distance stays as measured, to the meter.
        let meters = changed ? amount * unit.meters : run.distanceMeters
        Trace.tap("Watch treadmill distance", changed ? "Save" : "Confirm")
        WKInterfaceDevice.current().play(.click)
        let healthWork = TreadmillDistanceCheck.apply(meters, to: run, atFinish: true, in: modelContext)
        Task {
            // Health first, so the iPhone's copy knows its Health workout.
            await healthWork?.value
            await HealthSync.shared.waitForSave(of: run)
            SettingsSync.shared.sendRun(run)
        }
        dismiss()
    }
}
