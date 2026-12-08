//
//  BuildWorkoutDetailView.swift
//  Wind Run
//

import SwiftData
import SwiftUI

/// One planned run: its distance and climb, with a button to run it.
struct BuildWorkoutDetailView: View {
    @Environment(\.modelContext) private var modelContext
    @AppStorage(DistanceUnit.storageKey) private var unit = DistanceUnit.kilometers
    @AppStorage(HeartRateMonitor.storageKey) private var measuresHeartRate = false

    let workout: CoachWorkout

    /// The run under way. The app keeps it, since a re-plan or the plan finishing can take this page away
    /// mid-run.
    private let host = ActiveRunHost.shared

    var body: some View {
        // A re-plan can drop this run while it's open; its row is gone then.
        if workout.isDeleted || workout.modelContext == nil {
            ContentUnavailableView(
                "Run replanned",
                systemImage: "calendar.badge.exclamationmark",
                description: Text("The coach changed this week. Go back to see the new plan.")
            )
        } else {
            details
        }
    }

    private var details: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LayoutMetrics.sectionSpacing) {
                CoachSessionBanner(target: workout.target, unit: unit)

                Text(explanation)
                if let plan = workout.intervalPlan {
                    IntervalPlanCard(plan: plan, unit: unit)
                }

                if workout.isDone {
                    if let run = CoachDoneRun.run(for: workout, in: modelContext) {
                        DoneRunCard(workout: workout, run: run, unit: unit)
                    } else {
                        OtherDoneRunCard(workout: workout, unit: unit)
                    }
                } else if !BuildRunStart.canStart(workout) {
                    Text("Long runs finish at least eight days before your event.")
                    RanElsewhereButton(workout: workout, unit: unit)
                } else {
                    Button {
                        Trace.tap("Coach workout", "Start run", ["kind": workout.kind])
                        start()
                    } label: {
                        // Another day's run can be done today: it swaps days with today's (the owner, 2026-12-08).
                        Label(isToday ? "Start run" : "Do it today", systemImage: "figure.run")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, LayoutMetrics.compactSpacing)
                    }
                    .prominentAccentButton()
                    LiveSensorReadyChips()
                        .frame(maxWidth: .infinity)
                    CoachWorkoutChanges(workout: workout)
                    RanElsewhereButton(workout: workout, unit: unit)
                }
            }
            .padding()
        }
        // The banner already names the run, so the title gives its day.
        .navigationTitle((workout.scheduledDate ?? .now).formatted(.dateTime.weekday(.wide).month(.abbreviated).day()))
        .navigationBarTitleDisplayMode(.inline)
        .traceScreen("Coach workout")
    }

    private var isToday: Bool {
        workout.scheduledDate.map { Calendar.current.isDateInToday($0) } ?? true
    }

    /// "About 380 m of climb." from the plan, in the unit picked now.
    private var climbNote: String? {
        guard let plan = workout.week?.plan, let state = BuildService(context: modelContext).state(of: plan) else { return nil }
        return CoachFormat.climbNote(state.climb(ofSession: workout.sessionID), unit: unit)
    }

    private var explanation: String {
        let climb = climbNote.map { " \($0)" } ?? ""
        if workout.isQuality { return workout.detail + climb }
        switch workout.kind {
        case BuildSessionKind.long.rawValue:
            return "Your longest run of the week, at an easy pace you could chat at.\(climb) Walking breaks are fine."
        case BuildSessionKind.event.rawValue:
            return "Your event. Start easy and walk when you need to.\(climb)"
        default:
            return "An easy run at a pace you could chat at.\(climb) Run it any day you like: only the week's total matters."
        }
    }

    private func start() {
        let workout = workout
        let measuresHeartRate = measuresHeartRate
        host.start(in: modelContext) { recorder in
            // The session may have been replanned away while the sensor check stopped.
            guard !workout.isDeleted, workout.modelContext != nil, BuildRunStart.canStart(workout) else { return false }
            BuildRunStart.attachCues(to: recorder, for: workout)
            recorder.start(coachWorkout: workout, measuresHeartRate: measuresHeartRate)
            return true
        }
    }
}

struct CoachWorkoutChanges: View {
    @Environment(\.modelContext) private var modelContext
    let workout: CoachWorkout

    @ViewBuilder
    var body: some View {
        let service = BuildService(context: modelContext)
        if let plan = workout.week?.plan, let id = workout.sessionID,
           let state = service.state(of: plan), let item = BuildEngine.locate(id, in: state),
           !item.week.closed, item.session.kind != .event, item.session.isToDo,
           item.session.date >= Calendar.current.startOfDay(for: .now) {
            let lighter = item.session.lighterReduction != nil
            Menu("Change workout") {
                if item.session.practice != nil {
                    let easy = item.session.easyInstead == true
                    Button(easy ? "Restore planned effort" : "Run easy instead") {
                        service.perform(on: plan) { state, runs, now, calendar in
                            BuildEngine.useEasyRun(!easy, sessionID: id, state: state, runs: runs, now: now, calendar: calendar)
                        }
                    }
                }
                Button(lighter ? "Restore planned distance" : "Make this run 25% shorter") {
                    service.perform(on: plan) { state, runs, now, calendar in
                        BuildEngine.setLighter(!lighter, sessionID: id, state: state, runs: runs, now: now, calendar: calendar)
                    }
                }
            }
        }
    }
}

/// A done session: the run that counted, which opens it, and how far it went against the plan when it came up
/// short.
private struct DoneRunCard: View {
    let workout: CoachWorkout
    let run: Run?
    let unit: DistanceUnit

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            let short = CoachDoneRun.isShort(run?.distanceMeters, of: workout)
            Label(short ? "Done with a shorter run" : "Done", systemImage: short ? "circle.lefthalf.filled" : "checkmark.circle.fill")
                .font(.headline)
                .foregroundStyle(.tint)
            if let run {
                NavigationLink {
                    RunDetailView(run: run)
                } label: {
                    RunRow(run: run, unit: unit, city: WorkoutSearchIndex.shared.city(for: run.runID))
                }
                .buttonStyle(.plain)
                if short, let target = workout.targetMeters {
                    let left = max(0, target - run.distanceMeters)
                    Text("\(RunFormat.distance(run.distanceMeters, unit: unit)) of \(RunFormat.plannedDistance(target, unit: unit)). The other \(RunFormat.plannedDistance(left, unit: unit)) is shared over the rest of the week's runs, since only the week's total counts.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}
