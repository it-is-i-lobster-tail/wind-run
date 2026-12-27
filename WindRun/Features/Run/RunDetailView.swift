//
//  RunDetailView.swift
//  Wind Run
//

import MapKit
import SwiftData
import SwiftUI

/// A run's page. Only passes on what it was given, so that a screen redrawing behind the page hands it the
/// same values and the page isn't rebuilt. Without this, the page's own queries and navigation destinations
/// made the list that opened it redraw, which rebuilt the page, over and over, and the app froze.
struct RunDetailView: View {
    let run: Run
    /// Closes the recording flow after finishing.
    var done: (() -> Void)?
    var closeAfterDeletion: (() -> Void)?
    var asksTreadmillDistance = false

    var body: some View {
        RunDetailPage(run: run, done: done, closeAfterDeletion: closeAfterDeletion, asksTreadmillDistance: asksTreadmillDistance)
    }

    /// "Start 52 ft  +120 ft  −118 ft": the height the run started at, then its climb and drop. A run with only
    /// the barometer's climb doesn't know its height, so it shows just the climb and drop.
    static func elevationDetail(_ elevation: ElevationSummary, unit: DistanceUnit) -> String {
        let change = "\(RunFormat.elevation(elevation.gain, unit: unit, sign: .plus))  \(RunFormat.elevation(elevation.loss, unit: unit, sign: .minus))"
        guard !elevation.isRelative, let start = elevation.profile.first?.meters else { return change }
        return "Start \(RunFormat.elevation(start, unit: unit))  \(change)"
    }
}

private struct RunDetailPage: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @AppStorage(DistanceUnit.storageKey) private var unit = DistanceUnit.kilometers
    @AppStorage(WindRunStore.iCloudSyncKey) private var syncsWithICloud = false
    @AppStorage(BodyWeight.storageKey) private var bodyWeight: Double = 0
    @AppStorage(RunWeatherFetcher.enabledKey) private var addsWeather = false
    @Query private var coachPlans: [CoachPlan]

    let run: Run
    /// Closes the recording flow after finishing.
    var done: (() -> Void)?

    var closeAfterDeletion: (() -> Void)?
    /// The newest few finished runs, enough to tell whether there's another to compare with. The whole
    /// history is only fetched when Compare is tapped, so opening a run doesn't load every run there is.
    @Query(Self.newestEndedDescriptor) private var newestEnded: [Run]
    @State private var completedRuns: [Run] = []
    @State private var comparableRuns: [Run] = []
    @State private var capture = SummaryImageCapture()
    @State private var shared: SharedSummaryImage?
    @State private var shareFailed = false
    @State private var comparing = false
    @State private var choosingSessions = false
    @State private var suggestions: ComparisonSuggestions?
    @State private var comparisonSeries: [ComparisonSeries] = []
    @State private var wideToolbar = false
    @State private var isConfirmingDelete = false
    @State private var isReportingInjury = false
    /// Set once the run is deleted, so nothing reads it while the screen closes.
    @State private var isDeleted = false
    /// Worked out once from the route, which can hold thousands of fixes.
    @State private var summary: Summary?
    @State private var isCheckingSensors = false
    @State private var findingSimilar = false
    /// The treadmill distance sheet, at the end of a treadmill run or to change its distance later.
    @State private var treadmillAsk: TreadmillDistanceAsk?
    /// Just finished without GPS: the machine's own distance is still to be asked for, over the summary.
    @State private var isTreadmillAskDue: Bool
    /// Where the page's visible part ends, above the bottom bar and its fade, and where Recording details
    /// ends, both in screen points, so opening the details can bring all of it into view.
    @State private var visibleBottom: CGFloat = .infinity
    @State private var recordingDetailsBottom: CGFloat = 0
    /// Moves the page by a measured amount when Recording details opens.
    @State private var scrollPosition = ScrollPosition()
    /// How far down the page is scrolled from the top of its content, and how far it can go.
    @State private var scrollOffset: CGFloat = 0
    @State private var maxScrollOffset: CGFloat = 0
    @State private var isShowingWeather = false

    init(run: Run, done: (() -> Void)?, closeAfterDeletion: (() -> Void)?, asksTreadmillDistance: Bool) {
        self.run = run
        self.done = done
        self.closeAfterDeletion = closeAfterDeletion
        _isTreadmillAskDue = State(initialValue: asksTreadmillDistance)
    }

    private static var newestEndedDescriptor: FetchDescriptor<Run> {
        var descriptor = FetchDescriptor<Run>(
            predicate: #Predicate { $0.endDateValue != nil },
            sortBy: [SortDescriptor(\.startDateValue, order: .reverse)]
        )
        descriptor.fetchLimit = 3
        return descriptor
    }

    /// The runner's coach plan, once the terms are accepted.
    private var coachPlan: CoachPlan? {
        TermsAcceptance.isCurrent() ? coachPlans.active : nil
    }

    /// What the page draws, worked out from the run's route, steps and heart rate.
    private struct Summary {
        let startLocation: CLLocation?
        let sections: [RunSection]
        let routes: [ColoredRoute]
        let pace: [PacePoint]
        let cadence: [CadencePoint]
        let elevation: ElevationSummary?
        let calories: CalorieEstimate?
        let heartRate: [HeartRatePoint]
        let heartRateStats: HeartRateStats?
        /// Steps and steps a minute, decoded once rather than on every redraw.
        let steps: Double?
        let meanCadence: Double?
        /// How many fixes were taken while running, for the trace.
        let fixCount: Int

        /// Walks the route once: the map, the pace chart, the climb and the calories all share its fixes
        /// and heights.
        init(_ run: Run) {
            // Every fix read out of the store once and shared by everything below.
            let readings = run.routeReadings
            startLocation = Run.startLocation(in: readings)
            let fixes = Run.activeRoute(readings, clock: run.pauseClock, usesEstimator: run.usesDistanceEstimator, sport: run.sport, wheelMeters: run.wheelMeters)
            let track = run.altitudeTrack(for: fixes)
            let buffers = run.chartPauseBuffers
            let cadenceSeries = run.cadenceSeries(buffers: buffers)
            fixCount = fixes.count
            sections = run.sections
            routes = Run.coloredRoutes(fixes: fixes, track: track, cadence: cadenceSeries.map)
            pace = Run.paceTimeline(fixes, buffers: buffers)
            cadence = cadenceSeries.chart
            elevation = Run.elevation(track)
            calories = CalorieEstimator.estimate(Run.energyLegs(fixes: fixes, track: track), sport: run.sport)
            (heartRate, heartRateStats) = run.heartRateChart(buffers: buffers)
            steps = run.stepTotal
            meanCadence = Run.meanCadence(steps: steps, seconds: run.activeDuration())
        }
    }

    var body: some View {
        if isDeleted {
            Color.clear
        } else {
            details
                // The page slides in with its numbers first, and the map and charts fill in right after: from
                // the cache for a run opened before, or worked out from the route. Drawing a long run's map and
                // charts takes a few hundred milliseconds, which would otherwise hold up the slide.
                .task {
                    guard summary == nil else { return }
                    // Lets the page's first frame go up first.
                    try? await Task.sleep(for: .milliseconds(16))
                    guard summary == nil, !isDeleted else { return }
                    if let cached: Summary = RunDerivedCache.shared.cached(Self.summaryKind, for: run) {
                        summary = cached
                    } else {
                        buildSummary()
                    }
                }
                // Once the map knows where the run started, and again if Weather for Runs is turned on here.
                .task(id: "\(summary != nil) \(addsWeather)") {
                    #if DEBUG
                    // `-runDetailDemo weather` opens the weather page, for screenshots.
                    if summary != nil, RunDetailDemo.opens(chart: "weather"), run.weather != nil { isShowingWeather = true }
                    #endif
                    guard addsWeather, !isDeleted, let start = summary?.startLocation else { return }
                    await RunWeatherFetcher.fillIn(run, start: start, context: modelContext)
                }
        }
    }

    /// "Run summary" straight after finishing, "Run detail" when opened from the list, so a trace tells the
    /// two apart.
    private var screen: String {
        done == nil ? "Run detail" : "Run summary"
    }

    private static let summaryKind = "run summary"

    private func buildSummary() {
        let started = ContinuousClock.now
        let built = Summary(run)
        RunDerivedCache.shared.store(built, Self.summaryKind, for: run)
        withAnimation(.easeOut(duration: 0.2)) { summary = built }
        // Counts and time only: no places or heart rates.
        Trace.log(.screen, "Run summary built", [
            "screen": screen,
            "ms": Int((ContinuousClock.now - started) / .milliseconds(1)),
            "fixes": built.fixCount,
            "routes": built.routes.count,
            "segments": built.routes.map { $0.segments.count }.max() ?? 0,
            "pacePoints": built.pace.count,
            "cadencePoints": built.cadence.count,
            "heartRatePoints": built.heartRate.count,
            "sections": built.sections.count,
            "hasElevation": built.elevation != nil,
            "hasCalories": built.calories != nil,
        ])
    }

    /// The run's weather over the map's corner, opening the rest of it, once Apple Weather has given it.
    @ViewBuilder private var weatherPill: some View {
        if let weather = run.weather {
            Button {
                Trace.tap(screen, "Weather")
                isShowingWeather = true
            } label: {
                WeatherPill(weather: weather, unit: unit)
            }
            .buttonStyle(.plain)
            .padding(LayoutMetrics.compactSpacing)
            .accessibilityLabel("Weather")
            .accessibilityValue(weather.spoken(unit: unit))
            .accessibilityHint("Double tap for humidity, cloud cover and gusts.")
        }
    }

    /// "Intervals · 4 × 4 min", "Coach · Long run" or "Run".
    private var caption: String {
        let name = run.coachWorkout?.title ?? run.intervalPlan?.name
        return [run.sport != .running ? run.sport.name : run.kind.name, name].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    private var demoAnchor: UnitPoint? {
        #if DEBUG
        SensorCheckDemo.showsRunSensors ? .bottom : nil
        #else
        nil
        #endif
    }

    private var details: some View {
        scrollingDetails
    }

    /// Opened at the foot of the page, Recording details would unfold under the bottom bar's fade. Scrolls
    /// just far enough that all of it, plus a little room, sits above the fade. Left alone when it already
    /// fits.
    private func revealRecordingDetails() {
        Task { @MainActor in
            // Waits for the opening animation, so the section has its full height.
            try? await Task.sleep(for: .milliseconds(400))
            guard let target = RecordingDetailsLayout.scrollTarget(
                sectionBottom: recordingDetailsBottom, visibleBottom: visibleBottom,
                offset: scrollOffset, maxOffset: maxScrollOffset
            ) else { return }
            withAnimation(.easeInOut(duration: 0.3)) {
                scrollPosition.scrollTo(y: target)
            }
        }
    }

    private var scrollingDetails: some View {
        ScrollView {
            VStack(spacing: LayoutMetrics.sectionSpacing) {
                Text(caption)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)

                if let routes = summary?.routes, !routes.isEmpty {
                    RouteMapCard(routes: routes, screen: screen)
                        .overlay(alignment: .topTrailing) { weatherPill }

                    if run.status == .complete, run.startDate >= RunWeather.earliestHistory {
                        RunWeatherOffer(screen: screen, hasWeather: run.weather != nil)
                    }
                }

                statGrid

                if let summary {
                    charts(summary)
                } else {
                    ProgressView("Loading map and charts")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, minHeight: 120)
                }

                if run.sport.isRun, coachPlan != nil, run.status == .complete {
                    Button("Report injury", systemImage: "bandage") {
                        Trace.tap(screen, "Report injury")
                        isReportingInjury = true
                    }
                        .buttonStyle(.glass)
                        .frame(maxWidth: .infinity)
                }

                if run.healthWorkoutID != nil {
                    Label("Saved to Apple Health", systemImage: "heart")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                RecordingDetails(run: run, unit: unit, screen: screen) {
                    revealRecordingDetails()
                }
                .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).maxY } action: {
                    recordingDetailsBottom = $0
                }

                if run.status == .complete {
                    RunSensorsSection(run: run, screen: screen) {
                        isCheckingSensors = true
                    }
                    .id(RunSensorsSection.anchor)
                }
            }
            .padding()
            // Extra room at the foot, so the last lines clear the bottom bar's fade.
            .padding(.bottom, RecordingDetailsLayout.room)
            .background(SummaryCaptureMarker(capture: capture).allowsHitTesting(false))
        }
        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).maxY - $0.safeAreaInsets.bottom } action: {
            visibleBottom = $0
        }
        .scrollPosition($scrollPosition)
        .onScrollGeometryChange(for: [CGFloat].self) { geometry in
            // From the top of the content, as `ScrollPosition` counts, rather than from under the top bar.
            let insets = geometry.contentInsets
            let most = geometry.contentSize.height + insets.top + insets.bottom - geometry.containerSize.height
            return [geometry.contentOffset.y + insets.top, max(most, 0)]
        } action: { _, values in
            scrollOffset = values[0]
            maxScrollOffset = values[1]
        }
        #if DEBUG
        // `-runDetailDemo recording` scrolls Recording details to the foot of the screen, then opens it.
        .task {
            guard RunDetailDemo.chart == "recording" else { return }
            // Counted from when the charts are in, so the page has its full length.
            while summary == nil, !Task.isCancelled { try? await Task.sleep(for: .milliseconds(50)) }
            try? await Task.sleep(for: .seconds(1.5))
            // Closed, down in the bar's fade just above the bar, as when scrolled down to it by hand.
            let target = min(scrollOffset + recordingDetailsBottom - visibleBottom - 60, maxScrollOffset)
            scrollPosition.scrollTo(y: target)
            try? await Task.sleep(for: .seconds(0.5))
            NotificationCenter.default.post(name: RecordingDetailsLayout.demoOpen, object: nil)
        }
        #endif
        // `-runDetailDemo sensors` opens at the bottom, on the Sensors section.
        .defaultScrollAnchor(demoAnchor)
        .defaultScrollAnchor(demoAnchor, for: .sizeChanges)
        .onGeometryChange(for: Bool.self) { $0.size.width >= 580 } action: { wideToolbar = $0 }
        .navigationTitle(RunFormat.titleDateAndTime(run.startDate, in: run.recordedTimeZone))
        .navigationBarTitleDisplayMode(.inline)
        // Straight after a run PowerJack handed over, a way back to the workout.
        .safeAreaInset(edge: .bottom) {
            if done != nil, let id = run.powerJackRunIDValue {
                BackToPowerJackButton(entryID: id, screen: screen)
            }
        }
        .traceScreen(screen)
        // Turned sideways, the charts get the whole width of the screen.
        .allowsLandscape()
        .toolbar {
            if let done {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        Trace.tap(screen, "Done")
                        done()
                    }
                }
            }
            ToolbarItemGroup(placement: .topBarTrailing) {
                if wideToolbar && hasOtherSessions { compareButton }
                Button("Share", systemImage: "square.and.arrow.up") {
                    if let image = capture.image(title: RunFormat.startDateAndTime(run.startDate, in: run.recordedTimeZone)),
                       let export = SharedSummaryImage(image) {
                        shared = export
                    } else { shareFailed = true }
                }
                Menu {
                    if !run.sport.usesGPS, run.status == .complete {
                        Button("Edit Distance", systemImage: "pencil") {
                            Trace.tap(screen, "Edit treadmill distance")
                            treadmillAsk = .edit
                        }
                    }
                    if !wideToolbar && hasOtherSessions { compareButton }
                    if hasOtherSessions {
                        Button("Find Similar \(run.sport.noun.capitalized)s", systemImage: "point.bottomleft.forward.to.point.topright.scurvepath") {
                            Trace.tap(screen, "Find similar")
                            findingSimilar = true
                        }
                    }
                    if let location = summary?.startLocation {
                        Button("Open in Maps", systemImage: "map") {
                            let item = MKMapItem(location: location, address: nil)
                            item.name = "Workout start"
                            item.openInMaps()
                        }
                    }
                    Button("Delete \(run.sport.noun.capitalized)", systemImage: "trash", role: .destructive) {
                        isConfirmingDelete = true
                    }
                } label: { Label("More actions", systemImage: "ellipsis") }
            }
        }
        .sheet(item: $shared) { ShareSheet(items: [$0.url]) }
        .sheet(item: $treadmillAsk) { TreadmillDistanceSheet(run: run, ask: $0) }
        // Asked once the "Finish this run?" alert has gone: a sheet put up while it's still closing never shows.
        .task {
            guard isTreadmillAskDue else { return }
            try? await Task.sleep(for: .milliseconds(700))
            guard !Task.isCancelled else { return }
            isTreadmillAskDue = false
            treadmillAsk = .atFinish
        }
        #if DEBUG
        // `-runDetailDemo treadmill` asks as if the sample treadmill run had just finished, once the push is done.
        .task {
            guard RunDetailDemo.asksTreadmillDistance, run.sport == .treadmill, treadmillAsk == nil else { return }
            try? await Task.sleep(for: .seconds(1))
            treadmillAsk = .atFinish
        }
        #endif
        .sheet(isPresented: $findingSimilar) {
            // Workouts that went the same way, ranked by how much of the route they share.
            NavigationStack {
                HistorySearchView(initial: .similar(run.runID, "Like this \(run.sport.noun)")) { findingSimilar = false }
            }
        }
        .alert("Couldn’t create the summary image", isPresented: $shareFailed) { Button("OK") {} }
        .fullScreenCover(isPresented: $choosingSessions) {
            let completed = completedRuns
            SessionPicker(runs: completed, unit: unit, role: { suggestions?.role($0) ?? "" },
                          initial: [run.runID]) { ids in
                comparisonSeries = ids.compactMap { id in completed.first { $0.runID == id } }.map { ComparisonSeries.cached($0) }
                var transaction = Transaction()
                transaction.disablesAnimations = true
                withTransaction(transaction) { comparing = true }
            }
        }
        .sheet(isPresented: $isShowingWeather) {
            if let weather = run.weather {
                RunWeatherSheet(weather: weather, unit: unit)
                    .presentationDetents([.medium, .large])
            }
        }
        .navigationDestination(isPresented: $isCheckingSensors) {
            SensorCheckView()
        }
        .navigationDestination(isPresented: $comparing) {
            ProgressComparison(group: comparisonGroup, runs: comparableRuns, suggestions: suggestions, initialSeries: comparisonSeries)
        }
        .alert("Delete This \(run.sport.noun.capitalized)?", isPresented: $isConfirmingDelete) {
            if canDeleteFromHealth {
                Button("Delete from Wind Run and Health", role: .destructive) {
                    delete(fromHealth: true)
                }
                Button("Delete from Wind Run only", role: .destructive) {
                    delete(fromHealth: false)
                }
            } else {
                Button("Delete", role: .destructive) {
                    delete(fromHealth: false)
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(deleteMessage)
        }
        .sheet(isPresented: $isReportingInjury) {
            if let coachPlan {
                BuildReportInjuryView(perform: { call in
                    _ = BuildService(context: modelContext).perform(on: coachPlan, call)
                }, runID: run.runID)
            }
        }
    }

    /// Distance and pace, moving and paused time, the climb and calories, then steps when the run counted them.
    private var statGrid: some View {
        let active = run.activeDuration()
        let paused = run.pausedDuration()
        return StatGrid(rows: [
            [
                Stat(title: "Distance", value: RunFormat.distance(run.distanceMeters, unit: unit)),
                Stat(
                    title: run.sport.isRide ? "Avg speed" : "Avg pace",
                    value: run.sport.isRide ? RunFormat.speed(run.pace(), unit: unit) : RunFormat.pace(run.pace(), unit: unit),
                    spoken: (run.sport.isRide ? SpokenFormat.speed(run.pace(), unit: unit) : SpokenFormat.pace(run.pace(), unit: unit)) ?? "none"
                ),
            ],
            [
                // Running time; stops at lights and the like are in Time paused.
                Stat(
                    title: "Moving time",
                    value: RunFormat.duration(active),
                    detail: paused >= 1 ? "Total \(RunFormat.duration(active + paused))" : nil,
                    spoken: SpokenFormat.duration(active)
                ),
                Stat(
                    title: "Time paused",
                    value: RunFormat.duration(paused),
                    spoken: SpokenFormat.duration(paused)
                ),
            ],
            [elevationStat, caloriesStat],
        ] + stepRows)
    }

    /// Each step's pace, then the pace, elevation, cadence and heart rate charts the run has data for.
    @ViewBuilder
    private func charts(_ summary: Summary) -> some View {
        let active = run.activeDuration()

        if summary.sections.count > 1 {
            SectionPaceBars(sections: summary.sections, unit: unit)
        }

        if summary.pace.count > 1 {
            RunMetricCard(metric: .pace, samples: summary.pace.map(\.secondsPerKilometer), legend: workLegend, height: 180) {
                PaceChart(
                    points: summary.pace,
                    average: run.pace(),
                    duration: active,
                    sections: summary.sections,
                    unit: unit
                )
            }
        }

        if let elevation = summary.elevation, elevation.profile.count > 1 {
            RunMetricCard(
                metric: .elevation, samples: elevation.profile.map(\.meters),
                // Without a GPS level the barometer only knows the climb, so 0 is the start, not the sea.
                name: elevation.isRelative ? "Height from start" : "Elevation",
                detail: RunDetailView.elevationDetail(elevation, unit: unit),
                legend: workLegend,
                height: 120
            ) {
                ElevationChart(
                    points: elevation.profile,
                    duration: active,
                    sections: summary.sections,
                    unit: unit
                )
            }
        }

        if summary.cadence.count > 1 {
            RunMetricCard(metric: .cadence, samples: summary.cadence.map(\.stepsPerMinute), legend: workLegend, height: 140) {
                CadenceChart(
                    points: summary.cadence,
                    mean: summary.meanCadence,
                    duration: active,
                    sections: summary.sections
                )
            }
        }

        if let heartRate = summary.heartRateStats {
            HeartRateSummary(
                timeline: summary.heartRate,
                stats: heartRate,
                duration: active,
                sections: summary.sections
            )
        }
    }

    /// The key under each chart, naming the work bands when the run had hard steps.
    private var workLegend: [ChartLegend.Item] {
        ChartLegend.Item.work(in: summary?.sections ?? [])
    }

    /// Steps and mean cadence, when the run counted steps.
    private var stepRows: [[Stat]] {
        guard let summary, let steps = summary.steps else { return [] }
        return [[
            Stat(title: "Steps", value: RunFormat.steps(steps)),
            Stat(title: "Cadence", value: RunFormat.cadence(summary.meanCadence)),
        ]]
    }

    /// The climb, with the drop under it, or a dash when the route has no good altitude.
    private var elevationStat: Stat {
        if summary == nil { return Stat(title: "Elevation", value: "+000", isLoading: true) }
        guard let elevation = summary?.elevation else { return Stat(title: "Elevation", value: "–") }
        return Stat(
            title: "Elevation",
            value: RunFormat.elevation(elevation.gain, unit: unit, sign: .plus),
            detail: RunFormat.elevation(elevation.loss, unit: unit, sign: .minus)
        )
    }

    /// Calories with what the hills added or the downhills saved, or a nudge to give a weight. A run that
    /// finished before a weight was given uses the weight given since.
    private var caloriesStat: Stat {
        if summary == nil, run.activeCalories == nil { return Stat(title: "Calories", value: "000", isLoading: true) }
        let estimate = summary?.calories
        let weight = BodyWeight.range.contains(bodyWeight) ? bodyWeight : nil
        guard let calories = run.activeCalories ?? weight.flatMap({ estimate?.kilocalories(bodyMass: $0) }) else {
            return Stat(title: "Calories", value: "–", detail: estimate == nil ? nil : "Add your weight in Settings")
        }
        return Stat(
            title: "Calories",
            value: RunFormat.calories(calories),
            detail: run.sport.isRide ? (run.sport.usesGPS ? "Estimated from riding speed" : "Estimated from riding time") : estimate.flatMap { RunFormat.hillCalories(calories * $0.hillShare) }
        )
    }

    /// Health lets Wind Run delete the workouts it saved, but only while it may still write workouts.
    private var comparisonGroup: ProgressGroup {
        ProgressGroup(run) ?? .open(for: run.sport)
    }

    private var hasOtherSessions: Bool { newestEnded.contains { $0.status == .complete && $0.runID != run.runID } }

    private var compareButton: some View {
        Button("Compare", systemImage: "chart.bar.xaxis") {
            let history = (try? modelContext.fetch(FetchDescriptor<Run>(sortBy: [SortDescriptor(\.startDateValue, order: .reverse)]))) ?? []
            let group = comparisonGroup
            completedRuns = Run.completedSessions(in: history)
            comparableRuns = completedRuns.filter { $0.sport == run.sport && (ProgressGroup($0) ?? .open(for: $0.sport)) == group }
            // Ranks come from the cache once a run has been ranked, so only new runs walk their routes.
            suggestions = ComparisonSuggestions(group: group, runs: comparableRuns, startingRunID: run.runID)
            choosingSessions = true
        }
    }

    private var canDeleteFromHealth: Bool {
        run.healthWorkoutID != nil && HealthSync.shared.access == .allowed
    }

    private var deleteMessage: String {
        var lines = ["This can't be undone."]
        if syncsWithICloud {
            lines.append("It's also deleted from iCloud and your other devices.")
        }
        if run.sport.isRun, coachPlan != nil {
            lines.append("Your coach will plan as if you hadn't run it.")
        }
        if run.healthWorkoutID != nil, !canDeleteFromHealth {
            lines.append("Its workout stays in Apple Health.")
        }
        return lines.joined(separator: " ")
    }

    private func delete(fromHealth: Bool) {
        Trace.tap(screen, "Delete this run?: Delete", ["fromHealth": fromHealth])
        isDeleted = true
        if let closeAfterDeletion { closeAfterDeletion() } else { dismiss() }
        RunDeletion(context: modelContext).delete(run, fromHealth: fromHealth)
    }
}

/// Adapts a recorded timeline and its existing legend to the same chart pages as session comparisons.
private struct RunMetricCard<Content: View>: View {
    @AppStorage(DistanceUnit.storageKey) private var unit = DistanceUnit.kilometers
    @AppStorage(RunChartColor.colorBlindKey) private var colorBlind = false
    let metric: RunChartMetric
    let samples: [Double]
    var name: String? = nil
    var detail: String? = nil
    var legend: [ChartLegend.Item] = []
    let height: CGFloat
    @ViewBuilder let content: Content

    private var color: Color {
        let palette = RunChartColor.palette(colorBlind: colorBlind)
        switch metric {
        case .pace: return palette.pace
        case .heart: return palette.heartRate
        case .cadence: return palette.cadence
        case .elevation: return palette.elevation
        }
    }

    var body: some View {
        MetricChartCard(metric: metric, unit: unit, name: name ?? metric.rawValue, axis: .time,
                        detail: detail, demoName: name ?? metric.rawValue, plotHeight: height,
                        distributions: {
            [DistributionSeries(name: "This run", rawValues: samples, metric: metric, unit: unit, color: color)]
        }, legend: { EmptyView() }) { expanded in
            content.frame(height: expanded ? nil : height)
            if !legend.isEmpty { ChartLegend(items: legend) }
        }
    }
}

struct ExpandChartButton: View {
    let title: String
    let expand: () -> Void

    var body: some View {
        Button(action: expand) {
            Label("Open \(title.lowercased()) chart full screen", systemImage: "arrow.up.left.and.arrow.down.right")
                .labelStyle(.iconOnly)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondary)
                // A 44 pt target around the small icon, without moving the card's header.
                .frame(width: 44, height: 44)
                .contentShape(.rect)
                .padding(-14)
        }
        .buttonStyle(.plain)
    }
}

/// "Pace (min/mi)", with the unit in grey.
private struct ChartTitle: View {
    let title: String
    let unit: String?

    var body: some View {
        if let unit {
            Text("\(title) \(Text("(\(unit))").foregroundStyle(.secondary))")
                .font(.headline)
        } else {
            Text(title)
                .font(.headline)
        }
    }
}

/// One of the run's charts filling the screen. It turns sideways with the phone, for the most room across.
struct FullScreenChart<Content: View>: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    let title: String
    let unit: String?
    let detail: String?
    var showsZoomHint = true
    @ViewBuilder let content: Content

    /// The chart's height, for how many value labels it has room for.
    @State private var chartHeight: CGFloat = 0

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: LayoutMetrics.compactSpacing) {
                if let detail {
                    Text(detail)
                        .font(.footnote.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                content
                    // A label about every 50 points, and at least five, a few more than the card's, even in the
                    // short height of landscape.
                    .environment(\.runChartValueLabels, max(5, Int(chartHeight / 50)))
                    .environment(\.expandRunChart, nil)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { chartHeight = $0 }
                if showsZoomHint { footer }
            }
            .padding()
            .toolbar {
                ToolbarItem(placement: .principal) {
                    ChartTitle(title: title, unit: unit)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        Trace.tap("Full screen chart", "Done")
                        dismiss()
                    }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .traceScreen("Full screen chart")
        }
        .allowsLandscape()
    }

    private var footer: some View {
        Label("Pinch to zoom, then drag to pan",
              systemImage: verticalSizeClass == .compact ? "arrow.left.and.right" : "rotate.right")
            .font(.caption).foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The run's heart rate over time, then its lowest, highest, mean and spread after the first minutes.
private struct HeartRateSummary: View {
    let timeline: [HeartRatePoint]
    let stats: HeartRateStats
    let duration: TimeInterval
    var sections: [RunSection] = []

    private var legend: [ChartLegend.Item] {
        ChartLegend.Item.work(in: sections)
            + (HeartRateChart.hasSettlingStretch(timeline) ? [.heartRateSettling] : [])
    }

    var body: some View {
        VStack(spacing: LayoutMetrics.compactSpacing) {
            // A line needs two readings.
            if timeline.count > 1 {
                RunMetricCard(metric: .heart, samples: timeline.map(\.beatsPerMinute), legend: legend, height: 200) {
                    HeartRateChart(points: timeline, mean: stats.mean, duration: duration, sections: sections)
                }
            }

            StatGrid(rows: [
                [
                    Stat(title: "Avg heart rate", value: RunFormat.heartRate(stats.mean)),
                    Stat(title: "Max heart rate", value: RunFormat.heartRate(stats.maximum)),
                ],
                [
                    Stat(title: "Min heart rate", value: RunFormat.heartRate(stats.minimum)),
                    Stat(
                        title: "Variance",
                        value: RunFormat.heartRateVariance(stats.variance),
                        spoken: "\(Int(stats.variance.rounded())) beats per minute squared"
                    ),
                ],
            ])
        }
    }
}

/// Stats two to a row, or one to a row at accessibility text sizes so words don't break.
private struct StatGrid: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let rows: [[Stat]]

    var body: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(spacing: LayoutMetrics.compactSpacing) {
                ForEach(rows.flatMap { $0 }, id: \.title) { $0 }
            }
        } else {
            Grid(horizontalSpacing: LayoutMetrics.compactSpacing, verticalSpacing: LayoutMetrics.compactSpacing) {
                ForEach(rows.indices, id: \.self) { row in
                    GridRow {
                        // A stat on its own takes the whole row.
                        ForEach(rows[row], id: \.title) { $0.gridCellColumns(rows[row].count == 1 ? 2 : 1) }
                    }
                }
            }
        }
    }
}

private struct Stat: View {
    let title: String
    let value: String
    var detail: String? = nil
    /// The value as VoiceOver should say it, where the screen's form reads badly: "32:10" can sound like
    /// a time of day, and "/km" like a fraction.
    var spoken: String? = nil
    /// Still being worked out from the route: the value is drawn as a placeholder.
    var isLoading = false

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.title3.weight(.semibold).monospacedDigit())
                .redacted(reason: isLoading ? .placeholder : [])
            if let detail {
                Text(detail)
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
        // Fill the row, so a card with a detail line doesn't stand taller than its neighbor.
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding()
        .windRunGlassCard()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(isLoading ? "Loading" : [spoken ?? value, detail].compactMap { $0 }.joined(separator: ", "))
    }
}

#Preview("Run detail") {
    let container = WindRunSeed.containerWithRuns()
    let run = try! container.mainContext.fetch(FetchDescriptor<Run>()).first { $0.kind == .free }!
    return NavigationStack {
        RunDetailView(run: run)
    }
    .modelContainer(container)
}

#Preview("Interval run summary") {
    let container = WindRunSchema.makeContainer(inMemory: true)
    let run = WindRunSeed.intervalRun(in: container.mainContext)
    return NavigationStack {
        RunDetailView(run: run, done: {})
    }
    .modelContainer(container)
}

/// Keeps opened Recording details clear of the bottom bar's soft fade.
enum RecordingDetailsLayout {
    /// Room left between the section's last line and the bar's fade.
    static let room: CGFloat = 24
    #if DEBUG
    static let demoOpen = Notification.Name("RecordingDetailsDemoOpen")
    #endif

    /// Whether the section, plus its room, runs past the visible part of the page.
    static func needsScroll(sectionBottom: CGFloat, visibleBottom: CGFloat) -> Bool {
        sectionBottom + room > visibleBottom + 0.5
    }

    /// The scroll offset that brings the section, plus its room, just above the fade, or nil when it already
    /// fits. Never past the end of the page.
    static func scrollTarget(sectionBottom: CGFloat, visibleBottom: CGFloat, offset: CGFloat, maxOffset: CGFloat) -> CGFloat? {
        guard needsScroll(sectionBottom: sectionBottom, visibleBottom: visibleBottom) else { return nil }
        return min(offset + sectionBottom + room - visibleBottom, max(maxOffset, offset))
    }
}

/// Which devices made the run, with their versions, and Apple's own distance when a workout session gave one.
/// Folded away, since it's mostly for checking a recording rather than the run itself.
private struct RecordingDetails: View {
    let run: Run
    let unit: DistanceUnit
    /// The screen it's on, for the trace: "Run summary" or "Run detail".
    let screen: String
    /// Called when it opens, so the page can scroll it into view.
    var opened: () -> Void = {}

    @State private var isExpanded = false

    var body: some View {
        // Decoded once for the whole section.
        let devices = run.devices
        let apple = run.appleDistanceMeters.flatMap { $0 > 0 ? $0 : nil }
        if devices != nil || apple != nil {
            DisclosureGroup(isExpanded: $isExpanded) {
                VStack(alignment: .leading, spacing: 4) {
                    if let devices {
                        Text("Recorded on \(Self.describe(devices.recorder))")
                        ForEach(devices.heartRate, id: \.self) { device in
                            Text("Heart rate from \(Self.describe(device))")
                        }
                        if let receiver = devices.receivedBy {
                            Text("Sent to \(Self.describe(receiver))")
                        }
                    }
                    if let apple {
                        Text("\(devices?.recorder.kind.name ?? "Apple's workout") measured \(RunFormat.distance(apple, unit: unit)).\(run.sport == .indoorCycling ? "" : run.usesWheelDistance ? " The distance above comes from your bike sensor, with GPS wherever it was silent." : " The distance above is Wind Run's own GPS measure.")")
                    }
                }
                .font(.footnote)
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 4)
            } label: {
                Text("Recording details")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .onChange(of: isExpanded) { _, open in
                Trace.changed(screen, "Recording details", to: open)
                if open { opened() }
            }
            #if DEBUG
            .onReceive(NotificationCenter.default.publisher(for: RecordingDetailsLayout.demoOpen)) { _ in
                withAnimation { isExpanded = true }
            }
            #endif
        }
    }

    /// "iPhone (iPhone17,1, iOS 26.1.0, Wind Run 0.2.0 (57))".
    static func describe(_ device: DeviceInfo) -> String {
        let parts = [device.manufacturer, device.model, device.system, device.firmware.map { "firmware \($0)" }, device.app.map { "Wind Run \($0)" }]
            .compactMap { $0 }
        return parts.isEmpty ? device.kind.name : "\(device.kind.name) (\(parts.joined(separator: ", ")))"
    }
}

/// What each sensor recorded on the run and, when something's missing, why and what to change for next
/// time. Older runs, from before the run kept what was set up, only say what they recorded.
private struct RunSensorsSection: View {
    static let anchor = "sensors"

    let run: Run
    /// The screen it's on, for the trace: "Run summary" or "Run detail".
    let screen: String
    let openCheck: () -> Void

    @Environment(\.scenePhase) private var scenePhase
    /// Counts and kinds from the run, read once.
    @State private var facts: RunSensorFacts?
    /// Today's switches, so a fix already made isn't offered again.
    @State private var now = SensorSetup.current()

    var body: some View {
        VStack(alignment: .leading, spacing: LayoutMetrics.compactSpacing) {
            Text("Sensors")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            if let facts {
                VStack(spacing: 12) {
                    ForEach(RunSensorRules.rows(facts, now: now)) { row in
                        SensorRowView(row: row, screen: screen)
                    }
                }
                .windRunCard()
            }
            Button("Check Sensors Now", systemImage: "stethoscope") {
                Trace.tap(screen, "Check Sensors Now")
                openCheck()
            }
            .buttonStyle(.glass)
            .frame(maxWidth: .infinity)
            .padding(.top, 4)
        }
        .sensorFixes { now = .current() }
        .task {
            guard facts == nil else { return }
            let read = run.sensorFacts
            facts = read
            // Which rows show and how, never their readings.
            Trace.log(.screen, "Run sensors", [
                "screen": screen,
                "report": read.report != nil,
                "rows": RunSensorRules.rows(read, now: now).map { "\($0.id.rawValue):\($0.state.rawValue)" }.joined(separator: ","),
            ])
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { now = .current() }
        }
    }
}

/// Opens PowerJack, which picks up the run's time and distance and moves on to the next exercise.
private struct BackToPowerJackButton: View {
    @Environment(\.openURL) private var openURL
    let entryID: UUID
    let screen: String

    var body: some View {
        Button {
            Trace.tap(screen, "Back to PowerJack")
            openURL(PowerJackRun.powerJackURL(id: entryID))
        } label: {
            Label("Back to PowerJack", systemImage: "arrow.uturn.backward")
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
        }
        .buttonStyle(.glassProminent)
        .padding(.horizontal)
        .padding(.bottom, 8)
    }
}
