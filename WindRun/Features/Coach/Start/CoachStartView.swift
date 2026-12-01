//
//  CoachStartView.swift
//  Wind Run
//

import SwiftData
import SwiftUI

/// No plan yet: the two coaches, picked by what the runner wants (the owner, 2026-11-30). "Go further" is the
/// distance coach, "Go faster" the Speed coach. One plan at a time.
struct CoachStartView: View {
    @Environment(\.modelContext) private var modelContext
    @AppStorage(DistanceUnit.storageKey) private var unit = DistanceUnit.kilometers

    /// Opens the distance coach's setup straight away when set, such as after an old plan was stopped.
    var startWith: Binding<Bool> = .constant(false)
    /// A plan that just reached its event, to mark the end of it.
    var finished: CoachPlan?

    /// Which setup is open.
    private enum Setup: Identifiable {
        /// `waiting` is a Speed goal the distance plan works up to ("Work up to it first").
        case distance(event: GoalEvent? = nil, date: Date? = nil, waiting: SpeedGoal? = nil)
        case speed

        var id: String {
            switch self {
            case .distance: "distance"
            case .speed: "speed"
            }
        }
    }

    @State private var setup: Setup?
    /// "Work up to it first" opens the distance coach once the Speed setup has closed.
    @State private var workUp: Setup?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LayoutMetrics.sectionSpacing) {
                if let finished {
                    FinishedPlanCard(plan: finished) {
                        Trace.tap("Coach start", "Plan your next event")
                        setup = .distance()
                    }
                }

                Text("Pick what you want from your running. The coach plans the weeks; you run.")
                    .foregroundStyle(.secondary)

                Button {
                    Trace.tap("Coach start", "Go further")
                    setup = .distance()
                } label: {
                    CoachStartCard(
                        title: "Go further",
                        detail: "Build your weekly mileage up to an event, from 5K to an ultra. No speed sessions.",
                        systemImage: "chart.line.uptrend.xyaxis"
                    )
                }
                .buttonStyle(.plain)

                Button {
                    Trace.tap("Coach start", "Go faster")
                    setup = .speed
                } label: {
                    CoachStartCard(
                        title: "Go faster",
                        detail: "Run a 5K, 10K, half or marathon faster. Keeps your mileage about where it is.",
                        systemImage: "stopwatch"
                    )
                }
                .buttonStyle(.plain)
            }
            .padding()
        }
        // A sheet can't present until the screen is in place, so this waits a moment after it appears.
        .task {
            #if DEBUG
            if CoachDemo.opensSpeedSetup {
                try? await Task.sleep(for: .milliseconds(300))
                setup = .speed
                return
            }
            #endif
            guard startWith.wrappedValue else { return }
            startWith.wrappedValue = false
            try? await Task.sleep(for: .milliseconds(300))
            setup = .distance()
        }
        .traceScreen("Coach start")
        .sheet(item: $setup, onDismiss: {
            guard let next = workUp else { return }
            workUp = nil
            Task {
                try? await Task.sleep(for: .milliseconds(300))
                setup = next
            }
        }) { setup in
            switch setup {
            case .distance(let event, let date, let waiting):
                BuildSetupView(saved: BuildAnswerStore(context: modelContext).load(), unit: unit, event: event, goalDate: date, noDate: waiting != nil && date == nil) { settings, answers in
                    Trace.log(.coach, "Plan set up", ["waitingSpeedGoal": waiting != nil])
                    BuildAnswerStore(context: modelContext).save(answers)
                    var settings = settings
                    settings.pendingSpeed = waiting
                    BuildService(context: modelContext).start(settings)
                }
            case .speed:
                SpeedSetupView(saved: BuildAnswerStore(context: modelContext).load(), unit: unit) { settings in
                    Trace.log(.coach, "Speed plan set up")
                    BuildService(context: modelContext).start(settings)
                } onWorkUp: { goal, date in
                    workUp = .distance(event: goal.distance.goalEvent, date: date, waiting: goal)
                }
            }
        }
    }
}

/// The end of a plan: the event, the weeks it took and the biggest one, and the way into the next.
private struct FinishedPlanCard: View {
    @Environment(\.modelContext) private var modelContext
    @AppStorage(DistanceUnit.storageKey) private var unit = DistanceUnit.kilometers

    let plan: CoachPlan
    let planNext: () -> Void

    var body: some View {
        let state = BuildService(context: modelContext).state(of: plan)
        VStack(alignment: .leading, spacing: 10) {
            Label(title(state), systemImage: "flag.checkered")
                .font(.headline)
            if let state {
                Text(summary(state))
                    .foregroundStyle(.secondary)
            }
            Button("Plan your next event", action: planNext)
                .prominentAccentButton()
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .windRunGlassCard()
        .onAppear { Trace.log(.coach, "Finished plan shown", ["weeks": state?.weeks.count ?? 0]) }
    }

    private func title(_ state: BuildPlanState?) -> String {
        guard let state else { return "Your plan is done" }
        let name = state.settings.goal.event.yourName
        let ran = state.weeks.flatMap(\.sessions).contains { $0.kind == .event && $0.status.runID != nil }
        return ran ? "You ran \(name)" : "\(name.capitalizedFirst) plan is done"
    }

    /// "Well done. 16 weeks of training, the biggest at 31.6 km."
    private func summary(_ state: BuildPlanState) -> String {
        let weeks = state.weeks.count
        let biggest = state.weeks.map(\.done.meters).max() ?? 0
        let training = "\(CoachFormat.weeks(weeks)) of training"
        return biggest > 0 ? "Well done. \(training), the biggest at \(unit.weekly(biggest))." : "Well done. \(training)."
    }
}

/// A way into one of the coaches.
private struct CoachStartCard: View {
    let title: String
    let detail: String
    let systemImage: String

    var body: some View {
        HStack(alignment: .top, spacing: LayoutMetrics.sectionSpacing * 0.75) {
            Image(systemName: systemImage)
                .font(.title2)
                .foregroundStyle(.tint)
                .frame(width: 32)
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.headline)
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .foregroundStyle(.tertiary)
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .windRunGlassCard(interactive: true)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

#Preview("Coach start") {
    NavigationStack {
        CoachStartView()
    }
}
