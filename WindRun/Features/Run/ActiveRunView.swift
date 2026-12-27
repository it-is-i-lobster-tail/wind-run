//
//  ActiveRunView.swift
//  Wind Run
//

import SwiftData
import SwiftUI

/// The screen you look at mid-run: big numbers and very little else.
struct ActiveRunView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(DistanceUnit.storageKey) private var unit = DistanceUnit.kilometers

    let recorder: RunRecorder
    /// Back: hides the run screen and leaves the run going, with a "Return to …" pill to come back.
    var minimize: (() -> Void)?

    /// The question on screen: discard, finish, or finish a run that looks started by mistake.
    @State private var confirmation = Confirmation.discard
    @State private var isConfirming = false
    /// Set on Finish: the run's summary takes over this screen until Done.
    @State private var isShowingSummary = false
    /// Read once as the run finishes: a treadmill run or an indoor ride asks for the machine's distance until three runs in a
    /// row are close (`TreadmillDistanceCheck`).
    @State private var asksTreadmillDistance = false
    /// The heart rate notice tapped, which opens Check Sensors over the run without stopping it.
    @State private var checkedNotice: RunNotice?

    var body: some View {
        Group { screen }
            // Finished from the watch: the summary shows, as after Finish here.
            .onChange(of: recorder.run?.status) { _, status in
                if status == .complete, !isShowingSummary {
                    showSummary()
                }
            }
            // Finished from the watch while this screen was hidden: the summary shows on the way back.
            .onAppear {
                if recorder.run?.status == .complete, !isShowingSummary {
                    showSummary()
                }
            }
    }

    @ViewBuilder private var screen: some View {
        if isShowingSummary, let run = recorder.run, run.status == .complete {
            NavigationStack {
                RunDetailView(run: run, done: { dismiss() }, closeAfterDeletion: {
                    recorder.releaseCompletedRun()
                    dismiss()
                }, asksTreadmillDistance: asksTreadmillDistance)
            }
            .transition(reduceMotion ? .opacity : .move(edge: .bottom))
        } else if let run = recorder.run {
            NavigationStack {
                runScreen(for: run)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar { toolbar(for: run) }
            }
        }
    }

    private func runScreen(for run: Run) -> some View {
        VStack(spacing: 0) {
            // Ticks as each second of running time turns over, so the clock keeps step with the Lock Screen
            // and the Watch, which count from the same start.
            TimelineView(.periodic(from: run.clockStart(), by: 1)) { context in
                let notices = notices(for: run, at: context.date)
                // Fits the screen when it can, with the numbers in the middle. A workout with steps on a small
                // phone tries smaller numbers next. At a large text size it scrolls instead.
                ViewThatFits(in: .vertical) {
                    content(for: run, notices: notices, at: context.date, fills: true)
                    // A workout's steps on a small phone: smaller numbers keep the step's time or distance
                    // left above the controls rather than scrolled under them.
                    if recorder.steps != nil {
                        content(for: run, notices: notices, at: context.date, fills: true, compact: true)
                    }
                    ScrollView {
                        content(for: run, notices: notices, at: context.date, fills: false)
                    }
                    .scrollBounceBehavior(.basedOnSize)
                }
                .animation(.snappy, value: notices)
                .sensoryFeedback(.warning, trigger: notices.contains(where: \.meansNoDistance)) { _, now in now }
                .onChange(of: notices, initial: true) { _, now in
                    Trace.changed("Active run", "Notices", to: now.isEmpty ? "none" : now.map(\.rawValue).joined(separator: ","))
                }
            }
            .clipped()
            controls(for: run)
        }
        // Centered over the whole screen, not pinned to a button with an arrow, so it reads the same from
        // Finish, Discard and the "…" menu.
        .alert(confirmation.title(for: run.sport), isPresented: $isConfirming) {
            confirmationActions(for: run)
        } message: {
            if let message = confirmation.message(for: run, unit: displayUnit(for: run)) {
                Text(message)
            }
        }
        .traceScreen("Active run")
        // Setup only: the run's workout session is the one reading heart rate, so no live test here.
        .sheet(item: $checkedNotice) { _ in
            NavigationStack {
                SensorCheckView(allowsLiveTest: false, showsDone: true)
            }
            .presentationDetents([.medium, .large])
        }
        #if DEBUG
        .onAppear {
            if SensorCheckDemo.opensRunNotice {
                checkedNotice = notices(for: run, at: .now).first(where: \.opensSensorCheck) ?? .noHeartRate
            }
        }
        #endif
    }

    /// Back on the left and a "…" menu on the right, as ordinary navigation bar buttons, so they get the
    /// system's 44 pt glass.
    @ToolbarContentBuilder
    private func toolbar(for run: Run) -> some ToolbarContent {
        if let minimize {
            ToolbarItem(placement: .topBarLeading) {
                Button("Back", systemImage: "chevron.backward") {
                    Trace.tap("Active run", "Back")
                    minimize()
                }
                .labelStyle(.iconOnly)
                .accessibilityHint("Goes back to the app. The \(run.sport.noun) keeps going.")
            }
        }
        // Between the two buttons, as tall as they are.
        ToolbarItem(placement: .principal) {
            // Paused, or still finding GPS, in the same spot. With both, the GPS pill wins: Resume at the
            // bottom and the greyed clock already say the run is paused.
            TimelineView(.periodic(from: run.clockStart(), by: 1)) { context in
                if !recorder.locationDenied, !recorder.locationApproximate,
                   recorder.gpsSignal(at: context.date) == .searching {
                    FindingGPSBadge()
                } else if run.status == .paused {
                    PausedBadge(isAutoPaused: recorder.isAutoPaused)
                }
            }
        }
        .sharedBackgroundVisibility(.hidden)
        ToolbarItem(placement: .topBarTrailing) {
            Menu("More", systemImage: "ellipsis") {
                if recorder.speaksAloud {
                    Button(
                        recorder.isVoiceMuted ? "Unmute voice" : "Mute voice",
                        systemImage: recorder.isVoiceMuted ? "speaker.wave.2.fill" : "speaker.slash.fill"
                    ) {
                        Trace.tap("Active run", recorder.isVoiceMuted ? "Menu: Unmute voice" : "Menu: Mute voice")
                        recorder.setVoiceMuted(!recorder.isVoiceMuted)
                    }
                }
                if run.status == .paused, let steps = skippableSteps {
                    Button("Skip step", systemImage: "forward.end.fill") {
                        advanceStep(at: steps.index)
                    }
                }
                Button("Finish \(run.sport.noun)", systemImage: "flag.checkered") {
                    Trace.tap("Active run", "Menu: Finish")
                    askToFinish(run)
                }
                Button("Discard \(run.sport.noun)", systemImage: "trash", role: .destructive) {
                    Trace.tap("Active run", "Menu: Discard")
                    ask(.discard)
                }
            }
            .accessibilityLabel("More")
        }
    }

    private func content(for run: Run, notices: [RunNotice], at date: Date, fills: Bool, compact: Bool = false) -> some View {
        let runUnit = displayUnit(for: run)
        return VStack(spacing: LayoutMetrics.sectionSpacing) {
            if run.status == .paused, recorder.isAutoPaused {
                Text("Starts again when you move.")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
                    .transition(.opacity)
            }
            // Finding GPS has its own pill in the navigation bar, where Paused shows.
            ForEach(notices.filter { $0 != .findingGPS }) { notice in
                NoticeRow(notice: notice, openCheck: notice.opensSensorCheck ? {
                    Trace.tap("Active run", "Notice", ["notice": notice.rawValue])
                    checkedNotice = notice
                } : nil)
            }
            if let workout = run.coachWorkout {
                CoachSessionBanner(target: workout.target, unit: runUnit, compact: true)
            }

            if fills { Spacer(minLength: 0) }

            VStack(spacing: LayoutMetrics.sectionSpacing * 1.5) {
                // The runner's display screen, the same six readings as the Watch and the Lock Screen.
                if let snapshot = recorder.snapshot(at: date, unit: runUnit) {
                    RunDisplayScreenView(
                        readings: recorder.displayScreen.readings(snapshot),
                        compact: compact || recorder.waypointProgress?.target != nil
                    )
                }
                if let steps = recorder.steps {
                    VStack(spacing: LayoutMetrics.compactSpacing) {
                        if !steps.isFinished {
                            StepPreviewStrip(steps: steps, route: recorder.waypointProgress, unit: runUnit)
                        }
                        if let route = recorder.waypointProgress {
                            ActiveWaypointLeg(progress: route)
                        } else {
                            StepPanel(steps: steps, elapsed: run.activeDuration(at: date), meters: run.distanceMeters, unit: runUnit)
                        }
                    }
                }
            }

            if fills { Spacer(minLength: 0) }
        }
        .padding([.horizontal, .top])
        .animation(.snappy, value: run.status)
    }

    /// A saved workout runs in its own unit, as on its ready screen and the Watch; any other run in the
    /// runner's.
    private func displayUnit(for run: Run) -> DistanceUnit {
        run.intervalPlan?.distanceUnit ?? unit
    }

    /// What the screen has to say beside the numbers, most important first.
    private func notices(for run: Run, at date: Date) -> [RunNotice] {
        Self.notices(
            locationDenied: recorder.locationDenied,
            locationApproximate: recorder.locationApproximate,
            status: run.status,
            gps: recorder.gpsSignal(at: date),
            noStepDistance: recorder.hasNoStepDistance,
            heartRateStopped: recorder.heartRateStopped,
            heartRateBlocked: recorder.heartRateBlocked,
            heartRateSilent: recorder.heartRateSilent(at: date),
            goalReached: recorder.goalReached,
            wheelIsMeasuring: recorder.wheelIsMeasuring(at: date),
            // Indoors that's all most bikes can give, and there's no GPS to fall back on.
            bikeSensorIsCadenceOnly: run.sport.usesGPS && recorder.bikeSensorIsCadenceOnly
        )
    }

    private func advanceStep(at index: Int) {
        guard recorder.steps?.index == index else { return }
        Trace.tap("Active run", "Step button", ["step": index + 1])
        recorder.nextStep()
    }

    /// The notices, most important first: location off, then Precise Location off, then GPS while running,
    /// with heart rate that stopped, never started or isn't coming in, and a goal reached, after any of them.
    /// `gps` is only read while running with location on. While a bike sensor's wheel measures the distance,
    /// nothing is said about GPS.
    static func notices(
        locationDenied: Bool,
        locationApproximate: Bool,
        status: RunStatus,
        gps: @autoclosure () -> GPSSignal,
        noStepDistance: Bool = false,
        heartRateStopped: Bool,
        heartRateBlocked: HeartRateBlock? = nil,
        heartRateSilent: Bool = false,
        goalReached: Bool,
        wheelIsMeasuring: Bool = false,
        bikeSensorIsCadenceOnly: Bool = false
    ) -> [RunNotice] {
        var notices: [RunNotice] = []
        if wheelIsMeasuring {
            // The notices below are all about distance, which doesn't need GPS now.
        } else if locationDenied {
            notices.append(.locationOff)
        } else if locationApproximate {
            notices.append(.preciseLocationOff)
        } else if status == .active {
            switch gps() {
            case .searching: notices.append(.findingGPS)
            case .weak: notices.append(.weakGPS)
            case .good: break
            }
        }
        if bikeSensorIsCadenceOnly {
            notices.append(.bikeSensorCadenceOnly)
        }
        if noStepDistance {
            notices.append(.noStepCounter)
        }
        if heartRateStopped {
            notices.append(.heartRateStopped)
        } else if let heartRateBlocked {
            switch heartRateBlocked {
            case .healthNotAllowed: notices.append(.heartRateHealthOff)
            case .couldNotStart: notices.append(.heartRateCouldNotStart)
            }
        } else if heartRateSilent {
            notices.append(.noHeartRate)
        }
        if goalReached {
            notices.append(.goalReached)
        }
        return notices
    }

    private var skippableSteps: StepTracker? {
        guard let steps = recorder.steps, !steps.isFinished, !steps.isOnLastStep else { return nil }
        return steps
    }

    /// While running, only Pause, centered (with Skip beside it when a workout's step can be skipped);
    /// Finish lives in the "…" menu. Paused, it splits into Discard (red), Resume and Finish (green).
    private func controls(for run: Run) -> some View {
        let isPaused = run.status == .paused
        let steps = isPaused ? nil : skippableSteps
        let layout = isPaused
            ? AnyLayout(HStackLayout(alignment: .bottom, spacing: LayoutMetrics.sectionSpacing))
            : AnyLayout(ZStackLayout(alignment: .bottomTrailing))
        return GlassEffectContainer(spacing: LayoutMetrics.sectionSpacing) {
            layout {
                if isPaused {
                    RoundControl(title: "Discard", systemImage: "trash", tint: .discardFill) {
                        ask(.discard)
                    }
                }
                RoundControl(title: isPaused ? "Resume" : "Pause",
                             systemImage: isPaused ? "play.fill" : "pause.fill",
                             prominent: true) {
                    if isPaused { recorder.resume() } else { recorder.pause() }
                }
                .frame(maxWidth: isPaused ? nil : .infinity)

                if let steps {
                    RoundControl(title: "Skip", systemImage: "forward.end.fill") {
                        advanceStep(at: steps.index)
                    }
                } else if isPaused {
                    RoundControl(title: "Finish", systemImage: "flag.checkered", tint: .finishFill) {
                        askToFinish(run)
                    }
                }
            }
        }
        .animation(reduceMotion ? nil : .smooth(duration: 0.4), value: steps != nil)
        .animation(.snappy, value: run.status)
        .frame(maxWidth: .infinity)
        .padding(.horizontal)
        .padding(.top, LayoutMetrics.compactSpacing)
        .padding(.bottom)
    }

    private func askToFinish(_ run: Run) {
        ask(Self.looksStartedByMistake(run) ? .finishShort : .finish)
    }

    private func ask(_ question: Confirmation) {
        confirmation = question
        isConfirming = true
    }

    @ViewBuilder
    private func confirmationActions(for run: Run) -> some View {
        switch confirmation {
        case .discard:
            Button("Discard \(run.sport.noun)", role: .destructive) {
                Trace.tap("Active run", "Discard this run?: Discard run")
                discard()
            }
            Button("Cancel", role: .cancel) {
                Trace.tap("Active run", "Discard this run?: Cancel")
            }
        case .finish:
            Button("Finish \(run.sport.noun)") {
                Trace.tap("Active run", "Finish this run?: Finish run")
                finish()
            }
            Button("Not yet", role: .cancel) {
                Trace.tap("Active run", "Finish this run?: Not yet")
            }
        case .finishShort:
            Button("Discard \(run.sport.noun)", role: .destructive) {
                Trace.tap("Active run", "Save this short run?: Discard run", Self.shortRunDetails(run))
                discard()
            }
            Button("Save \(run.sport.noun)") {
                Trace.tap("Active run", "Save this short run?: Save run", Self.shortRunDetails(run))
                finish()
            }
            Button("Not yet", role: .cancel) {
                Trace.tap("Active run", "Save this short run?: Not yet")
            }
        }
    }

    private func discard() {
        recorder.discard()
        dismiss()
    }

    private func finish() {
        recorder.finish()
        showSummary()
    }

    private func showSummary() {
        asksTreadmillDistance = recorder.run.map { TreadmillDistanceCheck.asks(after: $0) } ?? false
        withAnimation(.snappy) { isShowingSummary = true }
    }

    /// Under 30 seconds of running, or a few minutes that barely moved: most likely a tap by mistake, which
    /// would otherwise land in history, Health and the coach's week.
    static func looksStartedByMistake(_ run: Run, at date: Date = .now) -> Bool {
        let active = run.activeDuration(at: date)
        // An indoor ride with no sensor has no distance to go by.
        guard run.sport != .indoorCycling else { return active < 30 }
        return active < 30 || (run.distanceMeters < 50 && active < 5 * 60)
    }

    private static func shortRunDetails(_ run: Run) -> KeyValuePairs<String, Any> {
        ["seconds": Int(run.activeDuration()), "meters": Int(run.distanceMeters)]
    }

    /// The questions the run screen asks.
    enum Confirmation {
        case discard
        case finish
        case finishShort

        func title(for sport: WorkoutSport) -> String {
            switch self {
            case .discard: "Discard this \(sport.noun)?"
            case .finish: "Finish this \(sport.noun)?"
            case .finishShort: "Save this short \(sport.noun)?"
            }
        }

        func message(for run: Run, unit: DistanceUnit) -> String? {
            switch self {
            case .discard: nil
            case .finish: "A finished \(run.sport.noun) can't be carried on."
            case .finishShort:
                "It's \(RunFormat.distance(run.distanceMeters, unit: unit)) in \(RunFormat.duration(run.activeDuration())), so it may have started by mistake."
            }
        }
    }
}

/// Something the run screen says beside the numbers.
enum RunNotice: String, Identifiable, Equatable {
    case locationOff
    case preciseLocationOff
    case findingGPS
    case weakGPS
    case heartRateStopped
    case heartRateHealthOff
    case heartRateCouldNotStart
    case noHeartRate
    case noStepCounter
    case bikeSensorCadenceOnly
    case goalReached

    var id: Self { self }

    var text: String {
        switch self {
        case .locationOff: "Location is off, so this run can't measure distance."
        case .preciseLocationOff: "Precise Location is off, so this run can't measure distance."
        case .findingGPS: "Finding GPS…"
        case .weakGPS: "GPS is weak here, so distance may come up short."
        case .heartRateStopped: "Heart rate stopped. Another workout app may have taken over."
        case .heartRateHealthOff: "No heart rate: Health doesn't let Wind Run record workouts. Allow it in the Health app, in its settings for Wind Run."
        case .heartRateCouldNotStart: "Heart rate couldn't start for this run."
        case .noHeartRate: "No heart rate coming in. Check your AirPods are in, or your watch or strap is on."
        case .noStepCounter: "Motion & Fitness is off, so this treadmill run can't count steps for distance."
        case .bikeSensorCadenceOnly: "Your bike sensor is sending cadence only, so GPS measures your speed."
        case .goalReached: "Goal reached. Finish when you're ready."
        }
    }

    var symbol: String {
        switch self {
        case .locationOff, .preciseLocationOff: "location.slash.fill"
        case .findingGPS, .weakGPS: "location"
        case .heartRateStopped, .heartRateHealthOff, .heartRateCouldNotStart, .noHeartRate: "heart.slash"
        case .noStepCounter: "shoeprints.fill"
        case .bikeSensorCadenceOnly: "sensor.tag.radiowaves.forward"
        case .goalReached: "checkmark.circle.fill"
        }
    }

    /// Heart rate that never started or isn't coming in: tapping opens Check Sensors.
    var opensSensorCheck: Bool {
        self == .heartRateHealthOff || self == .heartRateCouldNotStart || self == .noHeartRate
    }

    /// Distance can't be measured at all this run until it's fixed in Settings.
    var meansNoDistance: Bool {
        self == .locationOff || self == .preciseLocationOff || self == .noStepCounter
    }
}

/// A notice as a glass capsule: a warning tint for what needs fixing, with a way to fix it.
private struct NoticeRow: View {
    let notice: RunNotice
    /// Opens Check Sensors, for the heart rate notices.
    var openCheck: (() -> Void)?

    @Environment(\.openURL) private var openURL
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        if let openCheck {
            Button(action: openCheck) { row }
                .buttonStyle(.plain)
                .accessibilityHint("Opens Check Sensors. The run keeps going.")
        } else {
            row
        }
    }

    private var row: some View {
        HStack(spacing: 12) {
            // At the accessibility text sizes the words get the whole width.
            if !dynamicTypeSize.isAccessibilitySize {
                Image(systemName: notice.symbol)
                    .font(.headline)
                    .foregroundStyle(tint)
                    .symbolEffect(.pulse, options: .repeating, isActive: notice == .findingGPS)
                    .accessibilityHidden(true)
            }
            Text(notice.text)
                .font(notice.meansNoDistance ? .subheadline.weight(.semibold) : .subheadline)
                // The time and distance matter more mid-run, so a notice never takes over the screen at the
                // largest text sizes: it stops growing at the first accessibility size and keeps to a few
                // lines. VoiceOver still reads all of it, and the heart rate ones open Check Sensors.
                .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? 3 : nil)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: !dynamicTypeSize.isAccessibilitySize)
            if notice.meansNoDistance, let settings = URL(string: UIApplication.openSettingsURLString) {
                Button("Turn On") {
                    Trace.tap("Active run", "Turn On location", ["notice": notice.rawValue])
                    openURL(settings)
                }
                .buttonStyle(.glassProminent)
                .tint(.orange)
                .foregroundStyle(.black)
                .accessibilityHint("Opens Wind Run's settings, where Location can be turned on")
            }
            if openCheck != nil {
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity)
        .glassEffect(.regular.tint(background), in: .rect(cornerRadius: LayoutMetrics.curvedCornerRadius))
        .accessibilityElement(children: .combine)
    }

    private var tint: Color {
        switch notice {
        case .locationOff, .preciseLocationOff, .noStepCounter, .bikeSensorCadenceOnly, .weakGPS, .heartRateStopped, .heartRateHealthOff, .heartRateCouldNotStart, .noHeartRate: .orange
        case .findingGPS: .secondary
        case .goalReached: .accentColor
        }
    }

    private var background: Color {
        notice.meansNoDistance ? .orange.opacity(0.25) : .clear
    }
}

/// "Finding GPS…" in warning yellow, the same size as the Paused pill, until the first fix counts.
private struct FindingGPSBadge: View {
    var body: some View {
        Label("Finding GPS…", systemImage: "location.fill")
            // Toolbars show a Label as its icon alone by default.
            .labelStyle(.titleAndIcon)
            .font(.headline.weight(.bold))
            .lineLimit(1)
            .foregroundStyle(.black)
            .padding(.horizontal, 16)
            .frame(minHeight: 44)
            .glassEffect(.regular.tint(.yellow), in: .capsule)
            .accessibilityElement(children: .combine)
    }
}

/// "Paused" or "Auto-paused", big and plain enough to read at a glance from arm's length.
private struct PausedBadge: View {
    let isAutoPaused: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Label(isAutoPaused ? "Auto-paused" : "Paused", systemImage: isAutoPaused ? "figure.stand" : "pause.fill")
            .labelStyle(.titleAndIcon)
            .font(.headline.weight(.bold))
            .symbolEffect(.pulse, options: .repeating, isActive: !reduceMotion)
            .lineLimit(1)
            .foregroundStyle(.onAccent)
            .padding(.horizontal, 16)
            // The same height as the round buttons on either side, which are 44 pt.
            .frame(minHeight: 44)
            .glassEffect(.regular.tint(.accentColor), in: .capsule)
            .accessibilityElement(children: .combine)
    }
}

/// The runner's display screen on the iPhone: the two headlines, then the 2×2 grid. The Watch and the Lock
/// Screen show the same six readings, laid out to fit.
struct RunDisplayScreenView: View {
    let readings: DisplayScreenReadings
    var compact = false

    static let style = DisplaySizes.iPhone

    var body: some View {
        let style = compact ? Self.style.scaled(by: 0.8) : Self.style
        VStack(spacing: compact ? LayoutMetrics.compactSpacing : LayoutMetrics.sectionSpacing) {
            DisplayHeadline(reading: readings.primary, size: style.primarySize, labelSize: style.labelSize, numeralLineHeight: style.numeralLineHeight)
            DisplayHeadline(reading: readings.secondary, size: style.secondarySize, labelSize: style.labelSize, numeralLineHeight: style.numeralLineHeight)
            DisplayTileGrid(tiles: readings.tiles, style: style)
                .padding(.top, compact ? 0 : LayoutMetrics.compactSpacing)
        }
    }
}

/// Browse the workout in order while the accent card follows the step under way.
private struct StepPreviewStrip: View {
    let steps: StepTracker
    let route: WaypointProgress?
    let unit: DistanceUnit
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .subheadline) private var preferredCardWidth: CGFloat = 126
    @State private var viewportWidth: CGFloat = 0

    private var cardWidth: CGFloat {
        guard viewportWidth > 0 else { return preferredCardWidth }
        let available = dynamicTypeSize.isAccessibilitySize
            ? viewportWidth * 0.7
            : (viewportWidth - 2 * LayoutMetrics.compactSpacing) / 3
        return min(preferredCardWidth, max(1, available))
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                LazyHStack(spacing: LayoutMetrics.compactSpacing) {
                    ForEach(steps.timeline.indices, id: \.self) { index in
                        card(at: index)
                    }
                }
                .scrollTargetLayout()
            }
            .contentMargins(.horizontal, max(0, (viewportWidth - cardWidth) / 2), for: .scrollContent)
            .scrollIndicators(.hidden)
            .scrollTargetBehavior(.viewAligned(anchor: .center))
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { viewportWidth = $0 }
            .task(id: viewportWidth) {
                guard viewportWidth > 0 else { return }
                proxy.scrollTo(steps.index, anchor: .center)
            }
            .onChange(of: steps.index) { _, index in
                withAnimation(.snappy) { proxy.scrollTo(index, anchor: .center) }
            }
        }
        .accessibilityLabel("Workout steps")
    }

    private func card(at index: Int) -> some View {
        let step = steps.timeline[index]
        let isCurrent = index == steps.index
        let detail = detail(for: step, at: index)
        return VStack(spacing: 3) {
            Text("\(index + 1). \(step.name)")
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
            Text(detail)
                .font(.caption)
                .lineLimit(1)
                .foregroundStyle(isCurrent ? AnyShapeStyle(Color.onAccent) : AnyShapeStyle(.secondary))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(width: cardWidth)
        .foregroundStyle(isCurrent ? Color.onAccent : Color.primary)
        .background {
            RoundedRectangle(cornerRadius: 12)
                .fill(isCurrent ? Color.accentColor : Color.secondary.opacity(0.12))
        }
        .scaleEffect(isCurrent ? 1 : 0.84)
        .accessibilityElement(children: .combine)
        .accessibilityValue(isCurrent ? "Current step" : index < steps.index ? "Completed" : "Upcoming")
        .id(index)
    }

    private func detail(for step: PlannedIntervalStep, at index: Int) -> String {
        if let route, route.workout.points.indices.contains(index), case .open = step.goal {
            return route.workout.points[index].name
        }
        if case .open = step.goal, index == steps.timeline.count - 1, !step.isWalk {
            return route?.workout.returnsToStart == true ? "Starting point" : "Until finish"
        }
        return RunFormat.goal(step.goal, unit: unit)
    }
}

/// The current step and its remaining time, distance, or destination.
private struct StepPanel: View {
    let steps: StepTracker
    let elapsed: TimeInterval
    let meters: Double
    let unit: DistanceUnit

    var body: some View {
        if let step = steps.current {
            VStack(spacing: LayoutMetrics.compactSpacing) {
                Text(step.name)
                    .font(.title2.weight(.semibold))
                if let remaining = remainingText {
                    Text(remaining)
                        .font(.title3.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .contentTransition(.numericText(countsDown: true))
                }
                if steps.runsUntilFinish {
                    Text("Finish the run when you're done.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .accessibilityElement(children: .contain)
        } else {
            Text("All steps done")
                .font(.headline)
                .foregroundStyle(.secondary)
        }
    }

    private var remainingText: String? {
        switch steps.remaining(elapsed: elapsed, meters: meters) {
        // Rounded up, as the 3-2-1 taps are, so it reads 0:00 as the step ends rather than a moment before.
        case .time(let seconds): "\(RunFormat.duration(seconds.rounded(.up))) left"
        case .distance(let left): "\(RunFormat.distance(left, unit: unit, rounding: .up)) left"
        // An open step counts up, so it says so.
        case .waypoint(let end): end.name
        case .open: "\(RunFormat.duration(steps.elapsedInStep(elapsed))) so far"
        case nil: nil
        }
    }

}

/// A round run control with its name under it, so the symbol isn't left to explain itself.
private struct RoundControl: View {
    let title: String
    let systemImage: String
    var prominent = false
    /// A colored button that isn't the main one: red Discard and green Finish while paused.
    var tint: Color?
    let action: () -> Void

    private var size: CGFloat { prominent ? 96 : 72 }

    private var glass: Glass {
        if prominent { return .regular.tint(.accentColor).interactive() }
        if let tint { return .regular.tint(tint).interactive() }
        return .regular.interactive()
    }

    var body: some View {
        VStack(spacing: 6) {
            Button {
                Trace.tap("Active run", title)
                action()
            } label: {
                Image(systemName: systemImage)
                    .font(prominent ? .largeTitle : .title2)
                    .foregroundStyle(prominent || tint != nil ? .onAccent : .primary)
                    .frame(width: size, height: size)
                    .contentShape(.circle)
            }
            .buttonStyle(.plain)
            .glassEffect(glass, in: .circle)
            .accessibilityLabel(title)

            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .accessibilityHidden(true)
        }
    }
}

#Preview("Active run") {
    let container = WindRunSchema.makeContainer(inMemory: true)
    let recorder = RunRecorder(modelContext: container.mainContext)
    recorder.start()
    return ActiveRunView(recorder: recorder)
        .modelContainer(container)
}
