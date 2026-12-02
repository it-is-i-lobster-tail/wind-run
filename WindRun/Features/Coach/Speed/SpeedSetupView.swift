//
//  SpeedSetupView.swift
//  Wind Run
//

import SwiftData
import SwiftUI

/// "Go faster" setup on one form, laid out like the distance coach's: the goal on top (distance, target, race date),
/// where the runner is now, how the target compares with other finishers, run days, and the plan it makes
/// (the owner, 2026-11-30).
struct SpeedSetupView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    @State private var model: SpeedSetupModel
    @State private var confirmsDiscard = false
    @State private var asksAboutDistance = false
    #if DEBUG
    @State private var demoSheet: String?
    #endif

    /// The answers, to start a Speed plan.
    let onStart: (BuildSettings) -> Void
    /// "Work up to it first": the distance coach for the same distance and race date, with the goal waiting.
    let onWorkUp: (SpeedGoal, Date?) -> Void

    init(saved: SavedBuildAnswers?, unit: DistanceUnit, onStart: @escaping (BuildSettings) -> Void, onWorkUp: @escaping (SpeedGoal, Date?) -> Void) {
        _model = State(initialValue: SpeedSetupModel(saved: saved, unit: unit))
        self.onStart = onStart
        self.onWorkUp = onWorkUp
    }

    var body: some View {
        NavigationStack {
            Form {
                goal
                whereYouAre
                if model.targetSeconds > 0 {
                    Section {
                        FinisherComparisonCard(distance: model.distance, time: model.targetSeconds, now: model.nowSeconds)
                    } header: {
                        Text("How does this compare?")
                    }
                }
                runDays
                plan
            }
            .scrollDismissesKeyboard(.immediately)
            .navigationTitle("Go Faster")
            .navigationBarTitleDisplayMode(.inline)
            .traceScreen("Speed setup")
            // The plan's choices, never the runner's times or dates.
            .onChange(of: model.distance) { _, distance in Trace.changed("Speed setup", "Distance", to: distance.rawValue) }
            .onChange(of: model.hasRaceDate) { _, on in Trace.changed("Speed setup", "Race date", to: on) }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        Trace.tap("Speed setup", "Cancel", ["changed": model.hasChanges])
                        if model.hasChanges { confirmsDiscard = true } else { dismiss() }
                    }
                }
            }
            .guardsUnsavedChanges(model.hasChanges, asking: $confirmsDiscard, screen: "Speed setup") { dismiss() }
            .safeAreaBar(edge: .bottom) { startBar }
            .alert(distanceAlertTitle, isPresented: $asksAboutDistance) {
                Button("Go") {
                    Trace.tap("Speed setup", "Distance alert: Go")
                    start()
                }
                Button("Work up to it first") {
                    Trace.tap("Speed setup", "Distance alert: Work up to it first")
                    var goal = model.goal()
                    goal.hasRaceDate = model.hasRaceDate
                    onWorkUp(goal, model.hasRaceDate ? model.raceDate : nil)
                    dismiss()
                }
                Button("Pick another distance", role: .cancel) {
                    Trace.tap("Speed setup", "Distance alert: Pick another distance")
                }
            } message: {
                Text(distanceAlertMessage)
            }
            #if DEBUG
            .sheet(item: Binding(get: { demoSheet.map(DemoSheet.init(id:)) }, set: { demoSheet = $0?.id })) { sheet in
                if sheet.id == "sources" {
                    FinisherSourcesView()
                } else {
                    RunnerProfileSheet(profile: .constant(RunnerProfile.load()))
                }
            }
            #endif
            .task {
                #if DEBUG
                if CoachDemo.page == "compare" || CoachDemo.page == "sources" {
                    Task {
                        try? await Task.sleep(for: .milliseconds(800))
                        demoSheet = CoachDemo.page
                    }
                }
                #endif
                let history = await SpeedHistoryReader.read(in: modelContext)
                let runs = await RecentRunsReader.recentRuns(in: modelContext)
                model.fill(history: history, recent: runs)
            }
        }
        .scrollEdgeEffectStyle(.soft, for: .all)
    }

    private var startBar: some View {
        VStack(spacing: 6) {
            if let problem = model.startProblem {
                Text(problem)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            Button {
                Trace.tap("Speed setup", "Start my plan", ["distance": model.distance.rawValue, "runDays": model.days.runDays.count, "trial": model.startsWithTrial, "covered": model.isCovered])
                if model.isCovered { start() } else { asksAboutDistance = true }
            } label: {
                Text("Start my plan").frame(maxWidth: .infinity)
            }
            .prominentAccentButton()
            .font(.headline)
            .controlSize(.extraLarge)
            .disabled(!model.canStart)
        }
        .padding()
    }

    private func start() {
        onStart(model.settings())
        dismiss()
    }

    private var distanceAlertTitle: String {
        "Your first \(model.distance.shortName)"
    }

    /// Shown when the runner hasn't covered the distance. Nothing is blocked (the owner, 2026-11-30).
    private var distanceAlertMessage: String {
        let longest = model.history.longestMeters
        let start = model.startsWithTrial ? "We don't have any data yet on how you run this distance, so we'll start with a speed trial in week 1. " : ""
        let runs = longest > 0
            ? "Your longest run so far is \(model.unit.weekly(longest)). "
            : "We haven't seen a run this long from you yet. "
        return start + runs + "If you can't safely run a \(model.distance.shortName) yet, let's work up to it first."
    }

    // MARK: Sections

    private var goal: some View {
        Section {
            Picker("Distance", selection: $model.distance) {
                ForEach(SpeedDistance.allCases, id: \.self) { Text($0.name).tag($0) }
            }
            .pickerStyle(.segmented)
            DurationRow(title: "Target", seconds: $model.targetSeconds, distance: model.distance)
            Toggle("I have a race date", isOn: $model.hasRaceDate)
            if model.hasRaceDate {
                DatePicker("Race day", selection: $model.raceDate, in: model.raceDateRange, displayedComponents: .date)
            }
        } header: {
            Text("Your goal")
        } footer: {
            VStack(alignment: .leading, spacing: 4) {
                if let line = model.improvementLine { Text(line) }
                if let line = model.estimateLine { Text(line) }
                Text(model.hasRaceDate
                    ? "The plan tapers before race day."
                    : "No race date: the plan runs one 8-week block at a time, each ending with a time trial.")
            }
        }
    }

    private var whereYouAre: some View {
        Section {
            Toggle("Start with a speed trial", isOn: Binding(
                get: { model.startsWithTrial },
                set: { model.useSpeedTrial($0) }
            ))
            if let now = model.nowSeconds {
                DurationRow(title: "Your time now", seconds: Binding(get: { now }, set: { model.nowSeconds = $0 }), distance: model.distance)
            }
            LabeledContent("Weekly mileage", value: model.weeklyMeters > 0 ? model.unit.weekly(model.weeklyMeters) : "From your runs")
        } header: {
            Text("Where you are")
        } footer: {
            Text(model.nowSource + " Your weekly mileage stays about where it is: Go further is the coach that builds it.")
        }
    }

    private var runDays: some View {
        Section {
            HStack(spacing: 6) {
                ForEach(Weekday.mondayFirst, id: \.self) { day in
                    DayChip(day: day, on: model.days.runDays.contains(day), canTurnOff: model.days.runDays.count > 1) { model.toggle(day) }
                }
            }
            LongRunPicker(settings: $model.days)
        } header: {
            Text("Run days")
        } footer: {
            Text(model.runDaysFooter)
        }
    }

    private var plan: some View {
        let outline = model.outline
        let quality = outline.reduce(0) { $0 + $1.quality.filter(\.isQuality).count }
        let tests = outline.filter { $0.kind == .test }.count
        return Section {
            LabeledContent("Weeks", value: "\(model.planWeeks)")
            LabeledContent("Speed sessions", value: "\(quality)")
            if tests > 0 {
                LabeledContent("Time trials", value: "\(tests)")
            }
            if let note = model.ambitiousNote {
                Label {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Ambitious goal").font(.headline)
                        Text(note)
                    }
                } icon: {
                    Image(systemName: "flag.checkered")
                        .foregroundStyle(.orange)
                }
            }
        } header: {
            Text("Your plan")
        } footer: {
            Text("Every 4th week is easy, and each 8-week block ends with an easy week and a time trial that moves your paces up. Paces come from your time now, never from your target. " + SafetyText.safetyLine)
        }
    }
}

/// A race time the runner picks. Tapping the row opens wheels under it, like the Timed Run page:
/// minutes and seconds side by side, with hours too for a half or marathon.
struct DurationRow: View {
    let title: String
    @Binding var seconds: TimeInterval
    let distance: SpeedDistance

    @State private var isOpen: Bool

    init(title: String, seconds: Binding<TimeInterval>, distance: SpeedDistance) {
        self.title = title
        _seconds = seconds
        self.distance = distance
        #if DEBUG
        _isOpen = State(initialValue: title == "Target" && CoachDemo.page == "speedWheels")
        #else
        _isOpen = State(initialValue: false)
        #endif
    }

    /// A half or marathon gets an hours wheel. A 5K or 10K counts minutes past 59 instead, so the wheels
    /// don't change shape as the time crosses an hour.
    private var showsHours: Bool { distance == .halfMarathon || distance == .marathon }

    /// "53:35" or "1:52:10". Without an hours wheel, "62:10", to match the wheels.
    static func text(for seconds: TimeInterval, showsHours: Bool = true) -> String {
        let total = max(0, Int(seconds.rounded()))
        let h = showsHours ? total / 3_600 : 0
        let m = (total - h * 3_600) / 60, s = total % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }

    var body: some View {
        Button {
            Trace.tap("Speed setup", "\(title) time", ["open": !isOpen])
            withAnimation(.snappy) { isOpen.toggle() }
        } label: {
            LabeledContent(title) {
                Text(Self.text(for: seconds, showsHours: showsHours))
                    .monospacedDigit()
                    .foregroundStyle(isOpen ? Color.accentColor : Color.primary)
                    .contentTransition(.numericText())
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(Self.text(for: seconds, showsHours: showsHours))
        .accessibilityHint(isOpen ? "Hides the time wheels" : "Shows wheels to change the time")
        if isOpen {
            DurationWheels(
                seconds: Binding(get: { seconds }, set: { seconds = $0 ?? 0 }),
                showsHours: showsHours,
                maxHours: 9,
                maxMinutes: 179
            )
        }
    }
}

#if DEBUG
private struct DemoSheet: Identifiable {
    let id: String
}
#endif

#Preview("Speed setup") {
    SpeedSetupView(saved: nil, unit: .kilometers, onStart: { _ in }, onWorkUp: { _, _ in })
        .modelContainer(WindRunSchema.makeContainer(inMemory: true))
}
