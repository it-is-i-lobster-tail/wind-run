//
//  WorkoutsHomeView.swift
//  Wind Run
//

import SwiftData
import SwiftUI

/// Every way to start a run, as a list: runs PowerJack handed over, the coach's workout when a plan is running, a distance run, a timed
/// run, a free run, then the runner's own workouts, each a warm-up, a main part and a cooldown. Picking one
/// asks what it needs (how far, how long), then "When you're ready…" with Start, then the run screen.
struct WorkoutsHomeView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(DistanceUnit.storageKey) private var unit = DistanceUnit.kilometers
    @AppStorage(HeartRateMonitor.storageKey) private var measuresHeartRate = false

    @Query private var coachPlans: [CoachPlan]
    @Query(filter: IntervalPlan.onIntervalsPage) private var savedPlans: [IntervalPlan]

    @State private var path: [WorkoutRoute] = []
    @State private var editing: WorkoutEditing?
    @State private var openingPart: WorkoutPart?
    /// The run under way, kept by the app so its screen outlives this page.
    private let host = ActiveRunHost.shared
    /// Runs PowerJack's workouts handed over, waiting to be run.
    private let powerJack = PowerJackRunLink.shared
    @State private var deleting: IntervalPlan?
    #if DEBUG
    @State private var openedDemo = false
    #endif
    /// When the coach row was last worked out. Moved on at midnight and when the app comes back, so a page
    /// left open overnight doesn't offer yesterday's session.
    @State private var now = Date.now

    /// Switches to the Coach section, for a rest day or a paused plan.
    private let showCoach: () -> Void

    init(showCoach: @escaping () -> Void = {}) {
        self.showCoach = showCoach
    }

    private var coachPlan: CoachPlan? {
        guard TermsAcceptance.isCurrent() else { return nil }
        return coachPlans.active
    }

    /// What the coach has for today, or nil without a running plan.
    private var coachToday: CoachToday? {
        guard let coachPlan, let state = BuildService(context: modelContext).state(of: coachPlan) else { return nil }
        return CoachToday.of(coachPlan, build: state, now: now, calendar: .current)
    }

    var body: some View {
        NavigationStack(path: $path) {
            List {
                let (hike, custom) = savedPlans.workoutPagePlans
                if !powerJack.waiting.isEmpty {
                    Section("PowerJack Run") {
                        ForEach(powerJack.waiting) { powerJackRow($0) }
                    }
                }
                Section {
                    if let coachToday {
                        coachRow(coachToday)
                    }
                    ForEach(WorkoutChoice.builtIn, id: \.name) { choice in
                        if choice == .hike, let hike {
                            savedRow(hike)
                        } else {
                            choiceRow(choice, detail: detail(for: choice))
                        }
                    }
                }

                Section {
                    // The last one run first, so the usual workout is at the top.
                    ForEach(custom) { plan in
                        savedRow(plan)
                            .swipeActions(edge: .trailing) {
                                Button("Delete", systemImage: "trash", role: .destructive) {
                                    Trace.tap("Workouts", "Swipe: Delete")
                                    deleting = plan
                                }
                                Button("Edit", systemImage: "pencil") {
                                    Trace.tap("Workouts", "Swipe: Edit")
                                    editing = .saved(plan)
                                }
                                // The app's teal rather than the system grey, beside Delete's red.
                                .tint(Color.accentColor)
                            }
                            .contextMenu {
                                Button("Edit", systemImage: "pencil") {
                                    Trace.tap("Workouts", "Menu: Edit")
                                    editing = .saved(plan)
                                }
                                Button("Delete", systemImage: "trash", role: .destructive) {
                                    Trace.tap("Workouts", "Menu: Delete")
                                    deleting = plan
                                }
                            }
                    }
                    Button {
                        Trace.tap("Workouts", "New workout")
                        editing = .new
                    } label: {
                        Label("New Workout", systemImage: "plus")
                    }
                } header: {
                    Text("Your workouts")
                } footer: {
                    Text(custom.isEmpty
                        ? "Build your own: an optional warm-up, then a time, a distance, a free run or intervals, then an optional cooldown."
                        : "Swipe a workout to edit or delete it.")
                }
            }
            .navigationTitle("Workout")
            .traceScreen("Workouts")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Menu("More", systemImage: "ellipsis") {
                        Button("New Workout", systemImage: "plus") {
                            Trace.tap("Workouts", "Menu: New Workout")
                            editing = .new
                        }
                        Button("Displays", systemImage: "rectangle.grid.2x2") {
                            Trace.tap("Workouts", "Menu: Displays")
                            path.append(.displays)
                        }
                    }
                    .accessibilityLabel("More")
                }
            }
            .navigationDestination(for: WorkoutRoute.self) { destination($0) }
        }
        // A link from PowerJack lands on its run's "When you're ready" page.
        .onChange(of: powerJack.opening, initial: true) { _, id in
            guard let id, !host.isBusy else { return }
            powerJack.opening = nil
            editing = nil
            path = [.powerJack(id)]
        }
        .sheet(item: $editing, onDismiss: { openingPart = nil }) { workout in
            NavigationStack {
                WorkoutBuilderView(editing: workout, opening: openingPart) { saved in
                    editing = nil
                    switch workout {
                    case .new:
                        path.append(.ready(.saved(saved)))
                    case .saved(let original):
                        if path.last == .ready(.saved(original)) {
                            path[path.count - 1] = .ready(.saved(saved))
                        }
                    }
                }
            }
        }
        .alert(
            "Delete “\(deleting?.name ?? "workout")”?",
            isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
            presenting: deleting
        ) { plan in
            Button("Delete", role: .destructive) {
                Trace.tap("Workouts", "Delete workout?: Delete Workout")
                plan.remove()
                modelContext.saveQuietly()
                IntervalPlan.deleteRemoved(in: modelContext)
            }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("Runs you've done with it keep their steps.")
        }
        .onAppear {
            now = .now
            // Back on this page, nothing shows a deleted workout any more, so it can go.
            IntervalPlan.deleteRemoved(in: modelContext)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { now = .now }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in now = .now }
        #if DEBUG
        .task { openDemoPage() }
        #endif
    }

    #if DEBUG
    /// Opens the page `-workoutsDemo` names, for screenshots.
    private func openDemoPage() {
        guard !openedDemo, path.isEmpty, let page = WorkoutsDemo.page else { return }
        openedDemo = true
        // The target pace page opens on a workout that has one.
        let plan = page.hasPrefix("edit-pace")
            ? savedPlans.savedWorkouts.first { $0.targetPace != nil }
            : savedPlans.savedWorkouts.first
        if let builder = WorkoutsDemo.builder(for: page, plan: plan) {
            openingPart = builder.part
            editing = builder.editing
            return
        }
        var session: CoachWorkout?
        if case .workout(let today) = coachToday { session = today }
        path = WorkoutsDemo.path(for: page, plan: plan, coach: session)
    }
    #endif

    // MARK: - Rows

    private func choiceRow(_ choice: WorkoutChoice, detail: String?) -> some View {
        NavigationLink(value: choice.firstStep) {
            WorkoutListRow(title: choice.name, detail: detail, systemImage: choice.systemImage)
        }
    }

    /// One of the runner's own workouts: its name, a line for each part, and its main part's icon.
    private func savedRow(_ plan: IntervalPlan) -> some View {
        let draft = WorkoutDraft(plan, preferred: unit)
        return NavigationLink(value: WorkoutRoute.ready(.saved(plan))) {
            if let route = draft.waypointRoute {
                WorkoutListRow(title: plan.name, detail: "\(route.points.count) waypoints", systemImage: "map")
            } else {
            WorkoutListRow(title: plan.name, detail: nil, systemImage: plan.workoutSymbol ?? plan.sport.systemImage, parts: WorkoutSummary.parts(draft))
            }
        }
    }

    /// A run PowerJack handed over: its name, such as "20 min run", and for a saved workout its parts.
    private func powerJackRow(_ entry: PowerJackRun) -> some View {
        let plan = entry.windRunWorkoutID.flatMap { id in savedPlans.first { $0.planIDValue == id } }
        return NavigationLink(value: WorkoutRoute.powerJack(entry.id)) {
            WorkoutListRow(
                title: entry.title,
                detail: nil,
                systemImage: plan?.workoutSymbol ?? "dumbbell.fill",
                parts: plan.map { WorkoutSummary.parts(WorkoutDraft($0, preferred: unit)) } ?? []
            )
        }
    }

    /// The coach's run for today, ready to start, or what the plan is doing instead, which opens Coach.
    @ViewBuilder
    private func coachRow(_ today: CoachToday) -> some View {
        if case .workout(let session) = today {
            NavigationLink(value: WorkoutRoute.ready(.coach(session))) {
                WorkoutListRow(
                    title: "Coach's Workout",
                    detail: [session.title, CoachFormat.targetSummary(session.target, unit: unit)].filter { !$0.isEmpty }.joined(separator: " · "),
                    systemImage: "flag.checkered"
                )
            }
        } else {
            Button {
                Trace.tap("Workouts", "Coach's Workout (no run today)")
                showCoach()
            } label: {
                // The chevron says it goes somewhere, as a link would; the hint says where.
                WorkoutListRow(title: "Coach's Workout", detail: Self.coachNote(today), systemImage: "flag.checkered", isDimmed: true, showsChevron: true)
            }
            .accessibilityHint("Opens Coach")
        }
    }

    /// "Rest day", "Done today", "Plan starts soon" or "Plan paused".
    static func coachNote(_ today: CoachToday) -> String {
        switch today {
        case .workout(let session): session.title
        case .done: "Done today"
        case .rest: "Rest day"
        case .startsLater: "Plan starts soon"
        case .paused: "Plan paused"
        }
    }

    private func detail(for choice: WorkoutChoice) -> String {
        switch choice.type {
        case .distance:
            lastPicked(choice) ?? "Pick how far"
        case .time:
            lastPicked(choice) ?? "Pick how long"
        case .intervals, .waypoint, .free:
            switch choice.sport {
            case .running: "Just run"
            case .treadmill: "Distance from your steps"
            case .indoorCycling: "Stationary bike or trainer, no GPS"
            default: "Open \(choice.sport.noun)"
            }
        }
    }

    /// "Last picked 5 km": what the picker opens on next, as it will show it, since Next keeps it even
    /// when the run isn't started.
    private func lastPicked(_ choice: WorkoutChoice) -> String? {
        guard let last = choice.lastGoal() else { return nil }
        switch choice.type {
        case .distance:
            return "Last picked \(WorkoutFormat.distance(DistanceGoalOptions.startingMeters(lastMeters: last, unit: unit), unit: unit))"
        case .time:
            return "Last picked \(WorkoutFormat.time(TimeGoalOptions.startingSeconds(last: last)))"
        case .intervals, .waypoint, .free:
            return nil
        }
    }

    // MARK: - Pages

    @ViewBuilder
    private func destination(_ route: WorkoutRoute) -> some View {
        switch route {
        case .distance(let choice):
            DistanceGoalView(choice: choice, unit: unit) { meters in
                path.append(.ready(.distance(name: choice.name, meters: meters)))
            }
        case .time(let choice):
            TimeGoalView(choice: choice) { seconds in
                path.append(.ready(.time(name: choice.name, seconds: seconds)))
            }
        case .ready(.saved(let plan)):
            SavedWorkoutView(plan: plan, unit: unit, start: { start(.saved(plan)) }, edit: {
                editing = .saved(plan)
            })
        case .ready(let ready):
            WorkoutReadyView(ready: ready, unit: unit) { start(ready) }
        case .displays:
            DisplaysView { id in path.append(.editDisplay(id)) }
        case .editDisplay(let id):
            #if DEBUG
            EditDisplayView(screenID: id, picking: WorkoutsDemo.page == "edit-display-picker" ? .tile(0) : nil, device: WorkoutsDemo.editDisplayDevice)
            #else
            EditDisplayView(screenID: id)
            #endif
        case .powerJack(let id):
            powerJackPage(id)
        }
    }

    /// "When you're ready" for a PowerJack Run: its Wind Run workout, or a plain run by time or distance.
    @ViewBuilder
    private func powerJackPage(_ id: UUID) -> some View {
        if let entry = powerJack.waitingEntry(id) {
            if let planID = entry.windRunWorkoutID, let plan = savedPlans.first(where: { $0.planIDValue == planID }) {
                SavedWorkoutView(plan: plan, unit: unit, start: { start(.saved(plan), powerJackRunID: id) }, edit: {
                    editing = .saved(plan)
                })
            } else {
                WorkoutReadyView(ready: entry.ready, unit: unit) { start(entry.ready, powerJackRunID: id) }
            }
        } else {
            ContentUnavailableView(
                "Nothing to Run",
                systemImage: "checkmark.circle",
                description: Text("This PowerJack Run was already run or skipped.")
            )
            .traceScreen("PowerJack Run gone")
        }
    }

    // MARK: - Running

    /// Starts the run; one from a PowerJack Run carries its entry, so saving it marks the step done.
    private func start(_ ready: ReadyWorkout, powerJackRunID: UUID? = nil) {
        Trace.tap("Workout ready", "Start", ["kind": ready.traceKind, "powerJack": powerJackRunID != nil])
        host.start(in: modelContext, onClose: runFinished) { begin($0, ready, powerJackRunID: powerJackRunID) }
    }

    private func begin(_ recorder: RunRecorder, _ ready: ReadyWorkout, powerJackRunID: UUID?) -> Bool {
        switch ready {
        case .free(_, let sport):
            recorder.start(sport: sport, powerJackRunID: powerJackRunID, measuresHeartRate: measuresHeartRate)
        case .distance(_, let meters):
            recorder.start(goal: .distance(meters: meters), powerJackRunID: powerJackRunID, measuresHeartRate: measuresHeartRate)
        case .time(_, let seconds):
            recorder.start(goal: .time(seconds: seconds), powerJackRunID: powerJackRunID, measuresHeartRate: measuresHeartRate)
        case .saved(let plan):
            recorder.start(kind: .intervals, intervalPlan: plan, powerJackRunID: powerJackRunID, measuresHeartRate: measuresHeartRate)
        case .coach(let workout):
            guard BuildRunStart.canStart(workout) else { return false }
            BuildRunStart.attachCues(to: recorder, for: workout)
            recorder.start(coachWorkout: workout, measuresHeartRate: measuresHeartRate)
        }
        return true
    }

    /// Back to the list once the run screen closes. The coach hears about a finished run from the host.
    private func runFinished() {
        path = []
        now = .now
    }
}

/// One workout in the list: an icon, its name and a line about it.
struct WorkoutListRow: View {
    let title: String
    let detail: String?
    let systemImage: String
    var isDimmed = false
    /// For a button that opens another page, as a link's chevron does.
    var showsChevron = false
    /// A saved workout's parts, a line each under the name: "Warm-up: 10 min".
    var parts: [WorkoutSummary.Part] = []

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        HStack(spacing: LayoutMetrics.sectionSpacing) {
            // At the accessibility text sizes the words get the whole width, as on first-open setup, rather than
            // breaking "Distance" mid-word beside the icon.
            if !dynamicTypeSize.isAccessibilitySize {
                WorkoutGlyph(value: systemImage)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(isDimmed ? Color.secondary : Color.onAccent)
                    .frame(width: 36, height: 36)
                    .background(isDimmed ? Color.secondary.opacity(VisualOpacity.light) : Color.accentColor, in: .circle)
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.headline)
                    .foregroundStyle(.primary)
                if let detail, !detail.isEmpty {
                    Text(detail)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                if !parts.isEmpty {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        ForEach(parts, id: \.self) { part in
                            HStack(spacing: 0) {
                                // One text, so a long line wraps under its label. Two lines keep a target
                                // pace whole on a small phone ("Intervals @ 4:30–4:40 min/km").
                                Text("\(Text("\(part.label):").fontWeight(.semibold)) \(part.value)")
                                    .foregroundStyle(.secondary)
                            }
                            .font(.subheadline)
                            .lineLimit(2)
                        }
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(WorkoutSummary.spoken(parts))
                }
            }
            Spacer(minLength: 0)
            if showsChevron {
                Image(systemName: "chevron.forward")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}

#Preview("Workouts") {
    let container = WindRunSchema.makeContainer(inMemory: true)
    WorkoutDraft.starter().save(replacing: nil, in: container.mainContext)
    return WorkoutsHomeView()
        .modelContainer(container)
}
