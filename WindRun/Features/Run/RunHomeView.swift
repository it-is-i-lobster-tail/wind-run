//
//  RunHomeView.swift
//  Wind Run
//

import SwiftData
import SwiftUI

/// Start Run, the coach's day under it, then the runs you've done.
struct RunHomeView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(DistanceUnit.storageKey) private var unit = DistanceUnit.kilometers
    @AppStorage(HeartRateMonitor.storageKey) private var measuresHeartRate = false

    /// Finished runs, newest first. A run under way has no end yet, so its changes mid-run don't touch this.
    @Query(filter: #Predicate<Run> { $0.endDateValue != nil }, sort: \Run.startDateValue, order: .reverse)
    private var endedRuns: [Run]
    @Query private var coachPlans: [CoachPlan]
    private let searchIndex = WorkoutSearchIndex.shared
    /// The run under way, kept by the app so its screen outlives this page.
    private let host = ActiveRunHost.shared
    @State private var path = NavigationPath()
    /// The light live check behind the chips under the start buttons.
    @State private var readyCheck: SensorCheck
    /// Whether the chips are on screen, so the check only runs while they're seen.
    @State private var chipsShowing = false

    /// Switches to the Coach section, for a rest day or a paused plan.
    private let showCoach: () -> Void

    init(showCoach: @escaping () -> Void = {}) {
        self.showCoach = showCoach
        #if DEBUG
        _readyCheck = State(initialValue: SensorCheckDemo.readyCheck ?? SensorCheck())
        #else
        _readyCheck = State(initialValue: SensorCheck())
        #endif
    }

    private var coachPlan: CoachPlan? {
        guard TermsAcceptance.isCurrent() else { return nil }
        return coachPlans.active
    }

    var body: some View {
        // Each worked out once a redraw: the coach's day reads the plan, and the history filters every run.
        let today = coachDay
        let finishedRuns = endedRuns.filter { $0.status == .complete }
        NavigationStack(path: $path) {
            ScrollView {
                VStack(spacing: LayoutMetrics.sectionSpacing * 2) {
                    VStack(spacing: LayoutMetrics.sectionSpacing) {
                        StartButtons(today: today.today, unit: unit, freeRun: { startRun() }, showCoach: showCoach)
                        SensorReadyChips(check: readyCheck) { path.append(SensorCheckRoute()) }
                            .onAppear {
                                chipsShowing = true
                                startReadyCheck()
                            }
                            .onDisappear {
                                chipsShowing = false
                                readyCheck.stop()
                            }
                    }
                    .padding(.top, LayoutMetrics.sectionSpacing * 2)

                    history(finishedRuns)
                }
                .padding(.horizontal)
            }
            .navigationTitle("Run")
            .traceScreen("Run")
            .navigationDestination(for: Run.self) { run in
                RunDetailView(run: run)
            }
            .navigationDestination(for: CoachWorkout.self) { workout in
                BuildWorkoutDetailView(workout: workout)
            }
            .navigationDestination(for: SensorCheckRoute.self) { _ in
                SensorCheckView()
            }
            .navigationDestination(for: TrendsRoute.self) { _ in
                ProgressHomeView()
            }
        }
        // Checked again on coming back from the Settings app, and never in the background.
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                readyCheck.refresh()
                startReadyCheck()
            } else {
                readyCheck.stop()
            }
        }
        // The chips' check comes back once a run's screen closes.
        .onChange(of: host.isBusy) { _, busy in
            if !busy { startReadyCheck() }
        }
        // Every finished run, so a delete synced from another device drops its stored start straight away.
        .task(id: finishedRuns.map(\.runID)) { await searchIndex.update(for: finishedRuns, pruning: true) }
        #if DEBUG
        .onAppear {
            // `-activeRunDemo` starts a free run, for simulator screenshots of the run screen.
            // `-activeRunPaused` pauses it, `-voiceMuted` mutes its voice, and `-activeRunMinimized` hides its
            // screen behind the "Return to …" pill.
            let arguments = ProcessInfo.processInfo.arguments
            if arguments.contains("-activeRunDemo"), !host.isBusy {
                host.startNow(in: modelContext) { begin($0, nil) }
                if arguments.contains("-activeRunPaused") { host.recorder?.pause() }
                if arguments.contains("-voiceMuted") { host.recorder?.setVoiceMuted(true) }
                if arguments.contains("-activeRunMinimized") { host.minimize() }
            }
            // The interval run, which has every chart, or the treadmill run.
            if RunDetailDemo.isRequested, path.isEmpty,
               let run = RunDetailDemo.showsTreadmillRun
                   ? finishedRuns.first(where: { $0.sport == .treadmill })
                   : finishedRuns.first(where: { $0.kind == .intervals }) ?? finishedRuns.first {
                path.append(run)
            }
        }
        #endif
        // What the start bubble shows, so "it says Rest Day but I have a workout" can be followed.
        .onChange(of: today.traceName, initial: true) { _, shown in
            Trace.log(.coach, "Run home coach day", ["shown": shown])
        }
    }

    /// Every finished run, in months, newest first. Rows are only built as they scroll in.
    @ViewBuilder
    private func history(_ finishedRuns: [Run]) -> some View {
        if finishedRuns.isEmpty {
            EmptyStateView(
                title: "No workouts yet",
                systemImage: "figure.run",
                description: "Start a run or ride to see it here."
            )
        } else {
            LazyVStack(alignment: .leading, spacing: LayoutMetrics.compactSpacing) {
                // "History", not "Your workouts", which is what the Workout tab calls the workouts you've saved.
                HStack(alignment: .firstTextBaseline) {
                    Text("History")
                        .font(.title3.weight(.semibold))
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    NavigationLink(value: TrendsRoute()) {
                        Label("Trends", systemImage: "chart.bar.xaxis")
                            .font(.subheadline.weight(.semibold))
                    }
                    .simultaneousGesture(TapGesture().onEnded { Trace.tap("Run", "Trends") })
                }
                ForEach(RunMonth.months(of: finishedRuns)) { month in
                    Section {
                        ForEach(month.runs) { run in
                            NavigationLink(value: run) {
                                RunRow(run: run, unit: unit, city: searchIndex.city(for: run.runID))
                            }
                            .buttonStyle(.plain)
                            .simultaneousGesture(TapGesture().onEnded {
                                Trace.tap("Run", "Recent run", ["kind": run.kind.rawValue])
                            })
                        }
                    } header: {
                        Text(month.title)
                            .font(.headline)
                            .foregroundStyle(.secondary)
                            .padding(.top, LayoutMetrics.compactSpacing)
                            .accessibilityAddTraits(.isHeader)
                    }
                }
            }
        }
    }

    /// What the coach has for today, or nil without a plan, and how the trace names it.
    private var coachDay: (today: CoachToday?, traceName: String) {
        guard let coachPlan else { return (nil, "noPlan") }
        // A plan whose state can't be read shows no bubble; the trace says why.
        guard let state = BuildService(context: modelContext).state(of: coachPlan) else { return (nil, "unreadable") }
        guard let today = CoachToday.of(coachPlan, build: state, now: .now, calendar: .current) else { return (nil, "none") }
        return (today, today.traceName)
    }

    /// Starts the chips' check while they're on screen and no run is going.
    private func startReadyCheck() {
        guard chipsShowing, !host.isBusy, scenePhase == .active, !readyCheck.isRunning else { return }
        readyCheck.start(.ready)
    }

    /// A plain run, or the coach's session when one is given. The chips' check stops first, and its workout
    /// session has ended before the run's own starts: only one can run at a time.
    private func startRun(_ workout: CoachWorkout? = nil) {
        host.start(in: modelContext) { begin($0, workout) }
    }

    private func begin(_ recorder: RunRecorder, _ workout: CoachWorkout?) -> Bool {
        if let workout {
            guard BuildRunStart.canStart(workout) else { return false }
            BuildRunStart.attachCues(to: recorder, for: workout)
            recorder.start(coachWorkout: workout, measuresHeartRate: measuresHeartRate)
        } else {
            recorder.start(measuresHeartRate: measuresHeartRate)
        }
        return true
    }
}

/// Workout trends: weekly distance and comparisons, also under Search history on the Map.
struct TrendsRoute: Hashable {}

/// One big "Start Run", and under it a slim row with the coach's day when there's a plan (the owner, 2026-12-10:
/// two big circles felt cluttered). Today's workout opens its page, where it starts; any other day opens Coach.
private struct StartButtons: View {
    let today: CoachToday?
    let unit: DistanceUnit
    let freeRun: () -> Void
    let showCoach: () -> Void

    var body: some View {
        VStack(spacing: LayoutMetrics.sectionSpacing) {
            StartBubble(title: "Start Run", systemImage: "figure.run", size: StartBubble.soloSize, isProminent: true, action: freeRun)
                .frame(maxWidth: .infinity)
            if let today { coachRow(today) }
        }
    }

    @ViewBuilder
    private func coachRow(_ today: CoachToday) -> some View {
        switch today {
        case .workout(let session):
            let target = CoachFormat.targetSummary(session.target, unit: unit)
            NavigationLink(value: session) {
                // Not the checkered flag: that's Finish on the run screen.
                CoachDayRow(
                    systemImage: "figure.run.square.stack",
                    title: target.isEmpty ? "Coach's run: \(session.title)" : "Coach's run: \(target)",
                    detail: target.isEmpty ? nil : session.title,
                    isDue: true
                )
            }
            .buttonStyle(.plain)
            .simultaneousGesture(TapGesture().onEnded { Trace.tap("Run", "Today's workout row") })
            .accessibilityHint("Opens today's workout")
        case .done(let next):
            coachButton("Done today", systemImage: "checkmark.circle.fill", detail: nextCaption(next))
        case .rest(let next):
            coachButton("Rest day", systemImage: "moon.zzz", detail: nextCaption(next))
        case .startsLater(let start, let next):
            coachButton("Plan starts soon", systemImage: "calendar", detail: next == nil ? startCaption(start) : nextCaption(next))
        case .paused:
            coachButton("Plan paused", systemImage: "pause.circle", detail: "Resume it in Coach")
        }
    }

    private func coachButton(_ title: String, systemImage: String, detail: String) -> some View {
        Button {
            Trace.tap("Run", "Coach day row", ["title": title])
            showCoach()
        } label: {
            CoachDayRow(systemImage: systemImage, title: title, detail: detail, isDue: false)
        }
        .buttonStyle(.plain)
        .accessibilityHint("Opens Coach")
    }

    /// "Starts tomorrow", "Starts Monday" or "Starts Nov 9".
    private func startCaption(_ start: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInTomorrow(start) { return "Starts tomorrow" }
        let days = calendar.wholeDays(from: .now, to: start)
        return "Starts \(days < 7 ? start.formatted(.dateTime.weekday(.wide)) : start.formatted(.dateTime.month(.abbreviated).day()))"
    }

    /// "Next: Tomorrow, Long run", "Next: Monday, Easy run", or past a week "Next: Nov 24, Easy run". Or a
    /// note that next week is still to be planned.
    private func nextCaption(_ next: CoachWorkout?) -> String {
        guard let next, let date = next.scheduledDate else { return "Next week's runs come soon" }
        let calendar = Calendar.current
        let days = calendar.wholeDays(from: .now, to: date)
        let day = if calendar.isDateInTomorrow(date) {
            "Tomorrow"
        } else if days < 7 {
            date.formatted(.dateTime.weekday(.wide))
        } else {
            date.formatted(.dateTime.month(.abbreviated).day())
        }
        return "Next: \(day), \(next.title)"
    }
}

/// The coach's day in one slim row under Start Run: what's due today, or that it's done and what's next.
private struct CoachDayRow: View {
    let systemImage: String
    let title: String
    let detail: String?
    /// A workout to run today, in the accent; other days are plain.
    let isDue: Bool

    /// Grows with the text, so the icon keeps clear of the words at the largest sizes.
    @ScaledMetric(relativeTo: .title3) private var iconWidth = 28.0

    var body: some View {
        HStack(spacing: LayoutMetrics.compactSpacing) {
            Image(systemName: systemImage)
                .font(.title3)
                .foregroundStyle(isDue ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                .frame(width: iconWidth)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                if let detail {
                    Text(detail)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(.horizontal)
        .padding(.vertical, LayoutMetrics.compactSpacing)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
        .windRunGlassCard(interactive: true)
        .accessibilityElement(children: .combine)
    }
}

/// A big round start button with a short line or two under it, here and on a saved interval workout.
struct StartBubble: View {
    static let pairSize: CGFloat = 150
    static let soloSize: CGFloat = 180

    let title: String
    let systemImage: String
    var caption: String?
    var detail: String?
    var size: CGFloat = StartBubble.pairSize
    /// Teal for a run to start, plain glass for a day with nothing to start.
    var isProminent = false
    var hint: String?
    let action: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// Bigger at the accessibility text sizes, so "Start Run" fits whole rather than as "Start…".
    private var diameter: CGFloat {
        dynamicTypeSize.isAccessibilitySize ? min(size * 1.5, 270) : size
    }

    var body: some View {
        let size = diameter
        VStack(spacing: LayoutMetrics.compactSpacing) {
            Button {
                Trace.tap("Start button", title)
                action()
            } label: {
                VStack(spacing: 4) {
                    Image(systemName: systemImage)
                        .font(.system(size: size * 0.24, weight: .semibold))
                    Text(title)
                        .font(.title3.weight(.semibold))
                        // The circle can only grow so far, so the words stop growing first.
                        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .minimumScaleFactor(0.5)
                }
                .foregroundStyle(isProminent ? Color.onAccent : Color.primary)
                .padding(LayoutMetrics.sectionSpacing)
                .frame(width: size, height: size)
                .contentShape(.circle)
            }
            .buttonStyle(.plain)
            .glassEffect(
                .regular
                    .tint(isProminent ? Color.accentColor : Color.glassSurface.opacity(VisualOpacity.heavy))
                    .interactive(),
                in: .circle
            )
            .accessibilityLabel([title, caption, detail].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", "))
            .accessibilityHint(hint ?? "")

            if caption != nil || detail != nil {
                VStack(spacing: 2) {
                    if let caption {
                        Text(caption)
                            .font(.subheadline.weight(.semibold))
                    }
                    if let detail, !detail.isEmpty {
                        Text(detail)
                            .font(.footnote.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
                .multilineTextAlignment(.center)
                // At the accessibility sizes the buttons stack, so the caption can use the screen's width
                // rather than breaking "Tomorrow" over three lines under the circle.
                .frame(width: dynamicTypeSize.isAccessibilitySize ? nil : size)
                .frame(maxWidth: dynamicTypeSize.isAccessibilitySize ? .infinity : nil)
                .accessibilityHidden(true)
            }
        }
    }
}

/// The runs of one calendar month, for the history's headers.
struct RunMonth: Identifiable {
    let id: DateComponents
    let title: String
    let runs: [Run]

    /// Months newest first, each run in the order given. "November", or "November 2025" for another year.
    static func months(of runs: [Run], now: Date = .now, calendar: Calendar = .current) -> [RunMonth] {
        var months: [RunMonth] = []
        var current: (key: DateComponents, runs: [Run])?
        for run in runs {
            let key = calendar.dateComponents([.year, .month], from: run.startDate)
            if current?.key == key {
                current?.runs.append(run)
            } else {
                if let current { months.append(month(current.key, current.runs, now: now, calendar: calendar)) }
                current = (key, [run])
            }
        }
        if let current { months.append(month(current.key, current.runs, now: now, calendar: calendar)) }
        return months
    }

    private static func month(_ key: DateComponents, _ runs: [Run], now: Date, calendar: Calendar) -> RunMonth {
        let date = calendar.date(from: key) ?? now
        let sameYear = calendar.component(.year, from: now) == key.year
        let title = sameYear ? date.formatted(.dateTime.month(.wide)) : date.formatted(.dateTime.month(.wide).year())
        return RunMonth(id: key, title: title, runs: runs)
    }
}

extension CoachToday {
    /// The case alone, for the trace: no dates or names.
    var traceName: String {
        switch self {
        case .workout: "workout"
        case .done: "done"
        case .rest: "rest"
        case .startsLater: "startsLater"
        case .paused: "paused"
        }
    }
}

#Preview("Run home - With runs") {
    RunHomeView()
        .modelContainer(WindRunSeed.containerWithRuns())
}

#Preview("Run home - Empty") {
    RunHomeView()
        .modelContainer(WindRunSchema.makeContainer(inMemory: true))
}
