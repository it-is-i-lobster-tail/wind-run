//
//  RanElsewhere.swift
//  Wind Run
//

import SwiftData
import SwiftUI

/// "I ran this elsewhere": a run done without Wind Run, and not in Apple Health, logged by hand with its distance so
/// it ticks the session off (the owner, 2026-12-08). Only the day and distance are kept, with the plan.
struct RanElsewhereButton: View {
    @Environment(\.modelContext) private var modelContext
    let workout: CoachWorkout
    let unit: DistanceUnit

    @State private var asks = false

    var body: some View {
        if let plan = workout.week?.plan, let id = workout.sessionID,
           let state = BuildService(context: modelContext).state(of: plan), let item = BuildEngine.locate(id, in: state),
           state.status.isCurrent, !item.week.closed, item.session.status.runID == nil {
            Button("I ran this elsewhere", systemImage: "checkmark.circle") {
                Trace.tap("Coach workout", "I ran this elsewhere", ["kind": workout.kind])
                asks = true
            }
            .frame(maxWidth: .infinity)
            .sheet(isPresented: $asks) {
                RanElsewhereSheet(planned: item.session.target.meters, unit: unit) { meters in
                    BuildService(context: modelContext).perform(on: plan) { state, runs, now, calendar in
                        BuildEngine.logRunElsewhere(id, meters: meters, state: state, runs: runs, now: now, calendar: calendar)
                    }
                }
            }
        }
    }
}

/// How far the run went, filled in with the planned distance.
private struct RanElsewhereSheet: View {
    @Environment(\.dismiss) private var dismiss
    let planned: Double
    let unit: DistanceUnit
    let save: (Double) -> Void

    @State private var distance: Double

    init(planned: Double, unit: DistanceUnit, save: @escaping (Double) -> Void) {
        self.planned = planned
        self.unit = unit
        self.save = save
        _distance = State(initialValue: (planned / unit.meters * 10).rounded() / 10)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    NumberRow(title: "Distance", value: $distance, unit: unit.symbol, maxDigits: 5)
                } footer: {
                    Text("Counts toward this week like a run recorded with Wind Run. Runs other apps save to Apple Health count on their own.")
                }
            }
            .navigationTitle("Ran Elsewhere")
            .navigationBarTitleDisplayMode(.inline)
            .traceScreen("Ran elsewhere")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        Trace.tap("Ran elsewhere", "Save")
                        save(distance * unit.meters)
                        dismiss()
                    }
                    .disabled(distance <= 0)
                }
            }
        }
        .presentationDetents([.medium])
    }
}

/// A session ticked off by a run Wind Run didn't record: one logged by hand, which can be taken back, or one from
/// Apple Health.
struct OtherDoneRunCard: View {
    @Environment(\.modelContext) private var modelContext
    let workout: CoachWorkout
    let unit: DistanceUnit

    var body: some View {
        let service = BuildService(context: modelContext)
        if let plan = workout.week?.plan, let id = workout.sessionID, let state = service.state(of: plan),
           let runID = BuildEngine.locate(id, in: state)?.session.status.runID {
            let logged = state.otherRuns?.first { $0.id == runID }
            let run = logged ?? service.runs(for: state).first { $0.id == runID }
            VStack(alignment: .leading, spacing: 8) {
                let short = CoachDoneRun.isShort(run?.meters, of: workout)
                Label(short ? "Done with a shorter run" : "Done", systemImage: short ? "circle.lefthalf.filled" : "checkmark.circle.fill")
                    .font(.headline)
                    .foregroundStyle(.tint)
                if let run {
                    Text("\(RunFormat.distance(run.meters, unit: unit)), \(logged != nil ? "logged by hand" : "from Apple Health").")
                    if short, let target = workout.targetMeters {
                        let left = max(0, target - run.meters)
                        Text("The other \(RunFormat.distance(left, unit: unit)) is shared over the rest of the week's runs, since only the week's total counts.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                if logged != nil, state.status.isCurrent {
                    Button("Remove this run", role: .destructive) {
                        Trace.tap("Coach workout", "Remove logged run")
                        service.perform(on: plan) { state, runs, now, calendar in
                            BuildEngine.removeRunElsewhere(runID, state: state, runs: runs, now: now, calendar: calendar)
                        }
                    }
                }
            }
        }
    }
}
