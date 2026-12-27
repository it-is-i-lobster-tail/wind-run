//
//  WatchRootView.swift
//  Wind Run Watch
//

import SwiftData
import SwiftUI

private enum WatchRoute: Hashable {
    case goal(RunGoal)
    case summary(Run)
    case settings
}

struct WatchRootView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(DistanceUnit.storageKey) private var unit = DistanceUnit.kilometers
    @AppStorage(HeartRateMonitor.storageKey) private var measuresHeartRate = false
    @AppStorage(WorkoutGoalMemory.distanceKey) private var lastDistance: Double?
    @AppStorage(WorkoutGoalMemory.timeKey) private var lastTime: Double?
    @AppStorage(WatchRunHistory.receiptsKey) private var runReceipts: Data?
    @Query(filter: #Predicate<Run> { $0.endDateValue != nil }, sort: \Run.startDateValue, order: .reverse)
    private var endedRuns: [Run]
    /// Today's finished runs on this watch. The coached ones drop their session off the list.
    @Query private var todaysRuns: [Run]
    /// Today's coach sessions as the iPhone last sent them.
    @AppStorage(SettingsSync.coachTodayKey) private var coachToday: Data?
    /// The iPhone's saved interval workouts, the last one run first.
    @AppStorage(SettingsSync.savedWorkoutsKey) private var savedWorkouts: Data?
    /// The PowerJack Runs waiting on the iPhone, as it last sent them.
    @AppStorage(SettingsSync.powerJackRunsKey) private var powerJackRunsData: Data?
    /// The same, as iCloud has them, when the iPhone syncs them there.
    @AppStorage(WatchPowerJackRuns.iCloudKey) private var iCloudPowerJackRunsData: Data?
    /// The lists above, read once each time the iPhone sends them rather than on every redraw.
    @State private var sessions: [WatchCoachSession] = []
    @State private var workouts: [WatchSavedWorkout] = []
    @State private var powerJackRuns: [PowerJackRun] = []

    @State private var recorder: RunRecorder?
    /// A treadmill run just finished, waiting for the run screen to close before its distance is asked for.
    @State private var finishedTreadmillRun: Run?
    /// The treadmill run whose distance is being asked for.
    @State private var treadmillRun: Run?
    @State private var path: [WatchRoute] = []
    /// Any other run just finished on this watch, whose summary opens as the run screen closes.
    @State private var finishedRun: Run?
    /// True at launch while a run the app was closed in waits to carry on with its workout session.
    @State private var isPickingUpRun = RunRecovery.recordingRunID() != nil
    /// True while Health asks about workouts before the first run.
    @State private var isAskingHealth = false

    init() {
        let today = Calendar.current.startOfDay(for: .now)
        // A relationship can't be compared with nil in a predicate, so the coached runs are picked out below.
        _todaysRuns = Query(filter: #Predicate<Run> { $0.startDateValue >= today && $0.endDateValue != nil })
    }

    var body: some View {
        let today = todaysSessions
        let confirmed = WatchRunHistory.receipts(from: runReceipts)
        let recentRuns = WatchRunHistory.visibleRuns(endedRuns, confirmed: confirmed)
        NavigationStack(path: $path) {
            List {
                if isPickingUpRun {
                    HStack {
                        ProgressView()
                        Text("Picking up your run…")
                            .font(.footnote)
                    }
                }

                if WindRunWatchApp.storeOpenFailed {
                    Text("Wind Run couldn't open the runs saved on this watch. New runs still go to your iPhone.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                let powerJack = waitingPowerJackRuns
                if !powerJack.isEmpty {
                    Section("PowerJack Run") {
                        ForEach(powerJack) { entry in
                            Button { startRun(entry) } label: {
                                WatchWorkoutLabel(
                                    title: entry.title,
                                    detail: powerJackDetail(entry),
                                    symbol: savedWorkout(for: entry).flatMap { WorkoutIcon.supported($0.icon) } ?? "dumbbell.fill",
                                    actionSymbol: "play.fill"
                                )
                            }
                            .accessibilityHint("Starts this run immediately")
                        }
                    }
                }

                if !today.isEmpty {
                    Section("Today's Workout") {
                        ForEach(today) { session in
                            Button { startRun(session) } label: {
                                WatchWorkoutLabel(
                                    title: session.title,
                                    detail: session.summary(unit: unit),
                                    symbol: "flag.checkered",
                                    actionSymbol: "play.fill"
                                )
                            }
                            .accessibilityHint("Starts this workout immediately")
                        }
                    }
                }

                Section {
                    Button { startRun() } label: {
                        WatchWorkoutLabel(title: WorkoutChoice.freeRun.name, symbol: WorkoutType.free.systemImage, actionSymbol: "play.fill")
                    }
                    .accessibilityHint("Starts a free run immediately")

                    Button { startRun(sport: .treadmill) } label: {
                        WatchWorkoutLabel(title: WorkoutChoice.treadmill.name, symbol: WorkoutChoice.treadmill.systemImage, actionSymbol: "play.fill")
                    }
                    .accessibilityHint("Starts a treadmill run immediately. Distance comes from your steps.")

                    Button { startRun(sport: .cycling) } label: {
                        WatchWorkoutLabel(title: WorkoutChoice.cycling.name, symbol: WorkoutChoice.cycling.systemImage, actionSymbol: "play.fill")
                    }

                    Button { startRun(sport: .indoorCycling) } label: {
                        WatchWorkoutLabel(title: WorkoutChoice.indoorCycling.name, symbol: WorkoutChoice.indoorCycling.systemImage, actionSymbol: "play.fill")
                    }
                    .accessibilityHint("Starts an indoor ride immediately. Set the bike's distance when you finish.")

                    Button {
                        if let savedHike { startRun(savedHike) }
                        else { startRun(sport: .hiking) }
                    } label: {
                        WatchWorkoutLabel(title: WorkoutChoice.hike.name, symbol: WorkoutChoice.hike.systemImage, actionSymbol: "play.fill")
                    }

                    let meters = DistanceGoalOptions.startingMeters(lastMeters: lastDistance, unit: unit)
                    goalLink(.distanceRun, goal: .distance(meters: meters), detail: WorkoutFormat.distance(meters, unit: unit))

                    let seconds = TimeGoalOptions.startingSeconds(last: lastTime)
                    goalLink(.timedRun, goal: .time(seconds: seconds), detail: WorkoutFormat.time(seconds))
                }

                if !sessions.isEmpty, !WatchCoachSession.anyPlanned(sessions) {
                    Section("Coach") {
                        Text("Open Wind Run on iPhone to refresh Coach.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }

                Section("Saved Workouts") {
                    ForEach(customWorkouts) { workout in
                        Button { startRun(workout) } label: {
                            WatchWorkoutLabel(
                                title: workout.name,
                                detail: workout.summary(defaultUnit: unit),
                                symbol: WorkoutIcon.supported(workout.icon) ?? workout.sport.systemImage,
                                actionSymbol: "play.fill"
                            )
                        }
                        .accessibilityHint("Starts this workout immediately")
                    }
                    if savedWorkouts == nil {
                        Text("Open Wind Run on iPhone to sync workouts.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    } else if customWorkouts.isEmpty {
                        Text("Create workouts in the iPhone app.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }

                if !recentRuns.isEmpty {
                    Section("Recent Runs") {
                        ForEach(recentRuns) { run in
                            NavigationLink(value: WatchRoute.summary(run)) {
                                WatchRunHistoryRow(run: run, unit: unit, isSynced: confirmed.contains(run.runID))
                            }
                        }
                    }
                }

                NavigationLink(value: WatchRoute.settings) {
                    Label("Settings", systemImage: "gearshape")
                }
            }
            .navigationTitle("Workouts")
            // A run started on the iPhone shows here live, with its controls.
            .showsLiveRunFromOtherDevice()
            .navigationDestination(for: WatchRoute.self) { route in
                switch route {
                case .goal(let goal):
                    WatchWorkoutGoalView(goal: goal, unit: unit) { startRun(goal: $0) }
                case .summary(let run):
                    WatchRunSummaryView(run: run, unit: unit, isSynced: confirmed.contains(run.runID))
                case .settings:
                    WatchSettingsView()
                }
            }
        }
        .disabled(isPickingUpRun || isAskingHealth)
        .fullScreenCover(isPresented: isRecording, onDismiss: {
            // After Finish, the run's summary, as the iPhone shows one; Back goes to the list. A discarded
            // run, or one finished from the iPhone, goes straight back to the list.
            if let run = finishedRun, run.status == .complete {
                path = [.summary(run)]
            } else {
                path.removeAll()
            }
            finishedRun = nil
            treadmillRun = finishedTreadmillRun
            finishedTreadmillRun = nil
        }) {
            if let recorder {
                WatchActiveRunView(
                    recorder: recorder,
                    asksTreadmillDistance: { finishedTreadmillRun = $0 },
                    finished: { finishedRun = $0 }
                )
            }
        }
        // A treadmill run just finished: its distance is checked against the treadmill's, then it goes to the iPhone.
        .sheet(item: $treadmillRun) { run in
            WatchTreadmillDistanceView(run: run, unit: unit)
                .interactiveDismissDisabled()
        }
        // First open: ask about settings that stay off until the runner says yes, like heart rate.
        .presentsPrompts()
        // Heart rate turned on before Wind Run kept Apple's distance: Health asks about it once.
        .task {
            await HeartRateMonitor.askForNewAccessIfOn()
            await HealthSync.shared.askForNewAccessIfOn()
        }
        // A run the app was closed in carries on, if watchOS kept its workout going.
        .task {
            guard isPickingUpRun else { return }
            if let carriedOn = await WorkoutRecovery.shared.carryOnOrFinish(in: modelContext, measuresHeartRate: measuresHeartRate) {
                recorder = carriedOn
            }
            isPickingUpRun = false
        }
        .onChange(of: scenePhase, initial: true) { _, phase in
            if phase == .active {
                SettingsSync.shared.sendPendingRuns()
                // A run already going on the iPhone shows at once.
                LiveRunLink.shared.askForRemote()
            }
        }
        #if DEBUG
        // `-watchScreenDemo goal`, `settings` or `controls` opens that screen, for simulator screenshots.
        .onAppear {
            switch WatchScreenDemo.page {
            case "goal":
                let meters = DistanceGoalOptions.startingMeters(lastMeters: lastDistance, unit: unit)
                path = [.goal(.distance(meters: meters))]
            case "settings":
                path = [.settings]
            case "controls":
                startRun()
            default:
                break
            }
        }
        #endif
        .onChange(of: coachToday, initial: true) { sessions = WatchCoachSession.decode(coachToday) }
        .onChange(of: savedWorkouts, initial: true) { workouts = WatchSavedWorkout.decode(savedWorkouts) }
        .onChange(of: [powerJackRunsData, iCloudPowerJackRunsData], initial: true) {
            powerJackRuns = PowerJackRunList.merged(fromIPhone: powerJackRunsData, fromICloud: iCloudPowerJackRunsData)
            WatchPowerJackRuns.start()
        }
    }

    /// The iPhone's waiting PowerJack Runs, less the ones already run on this watch and on their way to it.
    private var waitingPowerJackRuns: [PowerJackRun] {
        let ranHere = Set(endedRuns.compactMap(\.powerJackRunIDValue))
        return powerJackRuns.filter { !ranHere.contains($0.id) }
    }

    /// The Wind Run workout a PowerJack Run names, if the iPhone sent it.
    private func savedWorkout(for entry: PowerJackRun) -> WatchSavedWorkout? {
        entry.windRunWorkoutID.flatMap { id in workouts.first { $0.planID == id } }
    }

    private func powerJackDetail(_ entry: PowerJackRun) -> String {
        if let workout = savedWorkout(for: entry) { return workout.summary(defaultUnit: unit) }
        switch entry.goal {
        case .time(let seconds): return WorkoutFormat.time(seconds)
        case .distance(let meters): return WorkoutFormat.distance(meters, unit: unit)
        case nil: return "Just run"
        }
    }

    /// A PowerJack Run, started in one tap: its Wind Run workout, or a plain run. Saving it marks the step
    /// done once it reaches the iPhone.
    private func startRun(_ entry: PowerJackRun) {
        if let workout = savedWorkout(for: entry) {
            startRun(workout, powerJackRunID: entry.id)
        } else {
            startRun(goal: entry.goal, powerJackRunID: entry.id, remembersGoal: false)
        }
    }

    private var savedHike: WatchSavedWorkout? {
        workouts.first { WorkoutSport.isHikeName($0.name) && $0.sport == .hiking }
    }

    private var customWorkouts: [WatchSavedWorkout] {
        let adoptedID = savedHike?.id
        return workouts.filter { $0.id != adoptedID }
    }

    private func goalLink(_ choice: WorkoutChoice, goal: RunGoal, detail: String) -> some View {
        NavigationLink(value: WatchRoute.goal(goal)) {
            WatchWorkoutLabel(title: choice.name, detail: detail, symbol: choice.type.systemImage, actionSymbol: "chevron.forward")
        }
        .accessibilityHint("Opens goal and start controls")
    }

    private var isRecording: Binding<Bool> {
        Binding(
            // A run finished from the iPhone closes the run screen too.
            get: { recorder?.isRecording == true },
            set: { isPresented in
                if !isPresented { recorder = nil }
            }
        )
    }

    /// Sessions planned for today that haven't been run on this watch. The iPhone drops the ones run there.
    private var todaysSessions: [WatchCoachSession] {
        // The query's day was set when this screen was made, so after midnight it also has yesterday's runs.
        let runs = todaysRuns.filter { Calendar.current.isDateInToday($0.startDate) }
        return WatchCoachSession.toDo(sessions, doneSessionIDs: Set(runs.compactMap { $0.coachWorkout?.sessionID }))
    }

    /// A free run, a run with a goal, or one of today's coach sessions.
    private func startRun(
        _ session: WatchCoachSession? = nil,
        goal: RunGoal? = nil,
        sport: WorkoutSport = .running,
        powerJackRunID: UUID? = nil,
        remembersGoal: Bool = true
    ) {
        whenHealthHasAsked {
            let recorder = RunRecorder(modelContext: modelContext)
            if let session {
                recorder.start(coachWorkout: session.makeWorkout(in: modelContext), measuresHeartRate: measuresHeartRate)
            } else {
                if remembersGoal {
                    switch goal {
                    case .distance(let meters): lastDistance = meters
                    case .time(let seconds): lastTime = seconds
                    case nil: break
                    }
                }
                recorder.start(sport: sport, goal: goal, powerJackRunID: powerJackRunID, measuresHeartRate: measuresHeartRate)
            }
            self.recorder = recorder
        }
    }

    /// One of the iPhone's saved interval workouts, started in one tap.
    private func startRun(_ workout: WatchSavedWorkout, powerJackRunID: UUID? = nil) {
        whenHealthHasAsked {
            let recorder = RunRecorder(modelContext: modelContext)
            recorder.start(kind: .intervals, intervalPlan: workout.makePlan(in: modelContext), powerJackRunID: powerJackRunID, measuresHeartRate: measuresHeartRate)
            self.recorder = recorder
        }
    }

    /// Only a workout session keeps the run going with the wrist down, and it needs workouts allowed in
    /// Health. The first run asks, even with heart rate off; after that the run starts at once.
    /// A demo's run starts without Health asking first, so screenshots show the run, not the prompt.
    private static var skipsHealthAsk: Bool {
        #if DEBUG
        WatchScreenDemo.page != nil
        #else
        false
        #endif
    }

    private func whenHealthHasAsked(_ start: @escaping () -> Void) {
        guard recorder == nil, !isPickingUpRun, !isAskingHealth else { return }
        // Buttons stay off until the run starts, so a second tap can't start a second run.
        isAskingHealth = true
        Task {
            if HealthSync.shared.isAvailable, HealthSync.shared.access == .notDetermined, !Self.skipsHealthAsk {
                let access = await HeartRateMonitor.requestSessionAccess()
                Trace.log(.health, "Workout access asked before the first run", ["allowed": access == .allowed])
            }
            // The session kept while showing the iPhone's run ends first: only one can run at a time. Until
            // the run's own session has started, a reading from the iPhone can't open it again.
            LiveRunLink.shared.isStartingOwnRun = true
            await LiveRunLink.shared.releaseCompanionSession()
            isAskingHealth = false
            start()
            LiveRunLink.shared.isStartingOwnRun = false
        }
    }
}

/// A workout's name, optional target, and an icon for starting or opening it.
private struct WatchWorkoutLabel: View {
    let title: String
    var detail: String? = nil
    let symbol: String
    let actionSymbol: String

    var body: some View {
        HStack(spacing: 6) {
            WorkoutGlyph(value: symbol)
                .font(.headline)
                .foregroundStyle(.tint)
                .frame(width: 20)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                WatchRowTitle(title)
                if let detail {
                    Text(detail)
                        .font(.footnote.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
            Image(systemName: actionSymbol)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
        }
        .accessibilityElement(children: .combine)
    }
}

/// A row's name on one line where it fits, a size or two smaller when that keeps it on one line on a small
/// watch ("Distance Run" on 40 mm), and wrapped only when it's longer than that.
struct WatchRowTitle: View {
    let title: String

    init(_ title: String) {
        self.title = title
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            Text(title)
                .font(.headline)
                .fixedSize(horizontal: true, vertical: false)
            Text(title)
                .font(.subheadline.weight(.semibold))
                .fixedSize(horizontal: true, vertical: false)
            Text(title)
                .font(.footnote.weight(.semibold))
                .fixedSize(horizontal: true, vertical: false)
            Text(title)
                .font(.headline)
        }
    }
}

#Preview {
    WatchRootView()
        .modelContainer(WindRunSchema.makeContainer(inMemory: true))
}
