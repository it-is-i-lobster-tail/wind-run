//
//  ActiveRunHost.swift
//  Wind Run
//
//  Holds the run under way on the iPhone and shows its screen from the app's root.
//

import SwiftData
import SwiftUI

/// The run being recorded on this iPhone. It belongs to the app, not to the page it was started from, so
/// the run screen stays up whatever happens to that page mid-run: a coach session replanned away, the plan
/// finishing on its last run, or a tab rebuilt when iCloud sync swaps the store.
@Observable
final class ActiveRunHost {
    static let shared = ActiveRunHost()

    private(set) var recorder: RunRecorder?
    /// True while a start waits for the sensor check to let go of its workout session.
    private(set) var isStarting = false
    /// True while the runner has gone back to the app with the run still going. The run screen is
    /// hidden and a "Return to …" pill at the top of the app brings it back.
    private(set) var isMinimized = false

    @ObservationIgnored private var finishedRun: Run?
    @ObservationIgnored private var context: ModelContext?
    @ObservationIgnored private var onClose: (() -> Void)?

    /// Whether a run is going or about to start, so a second tap doesn't start a second one.
    var isBusy: Bool { recorder != nil || isStarting }

    /// Starts a run once the sensor check's workout session has ended, since only one can run at a time.
    /// `begin` starts the recorder it's given, and returns false if the run can't start after all.
    /// `onClose` runs when the run screen closes.
    func start(in context: ModelContext, onClose: (() -> Void)? = nil, _ begin: @escaping (RunRecorder) -> Bool) {
        // A run already going behind the pill: Start takes the runner back to it rather than doing nothing.
        if isMinimized, recorder?.run != nil { returnToRun(); return }
        guard !isBusy else { return }
        isStarting = true
        Task {
            await SensorCheck.stopAllAndWait()
            isStarting = false
            startNow(in: context, onClose: onClose, begin)
        }
    }

    /// Starts a run straight away, for a start that has already waited, or a demo.
    func startNow(in context: ModelContext, onClose: (() -> Void)? = nil, _ begin: (RunRecorder) -> Bool) {
        guard recorder == nil else { return }
        let recorder = RunRecorder(modelContext: context)
        guard begin(recorder) else { return }
        self.context = context
        self.onClose = onClose
        self.recorder = recorder
    }

    /// The run under way while its screen is hidden, for the "Return to …" pill.
    var minimizedRun: Run? {
        guard isMinimized else { return nil }
        return recorder?.run
    }

    /// Hides the run screen and leaves the run going, as Back does on the run screen.
    func minimize() {
        guard recorder?.run != nil, !isMinimized else { return }
        Trace.log(.screen, "Run screen hidden, run still going")
        isMinimized = true
    }

    /// Shows the hidden run screen again.
    func returnToRun() {
        guard isMinimized else { return }
        Trace.log(.screen, "Run screen shown again")
        isMinimized = false
    }

    /// The run behind the pill was discarded from the Watch: nothing is left to go back to.
    func minimizedRunEnded() {
        guard isMinimized, recorder?.run == nil else { return }
        isMinimized = false
        recorder = nil
        context = nil
        onClose = nil
        Trace.log(.screen, "Hidden run ended")
    }

    /// Shows the run screen while the recorder has a run, unless the runner has stepped away from it.
    var isPresented: Binding<Bool> {
        Binding(
            get: { self.recorder?.run != nil && !self.isMinimized },
            set: { isPresented in
                // Hiding the screen leaves the run going.
                guard !self.isMinimized else { return }
                // Dismissing can set this more than once, so keep the run from the first time.
                guard !isPresented, let recorder = self.recorder else { return }
                self.finishedRun = recorder.run
                self.recorder = nil
            }
        )
    }

    /// The run screen closed. With a coach plan, a finished run counts toward the week straight away.
    func screenClosed() {
        // Hidden, not closed: the run is still going behind the pill.
        if isMinimized, recorder?.run != nil { return }
        isMinimized = false
        let run = finishedRun
        let context = context
        let onClose = onClose
        finishedRun = nil
        // A discarded run's screen closes with nothing left to show.
        if recorder?.run == nil { recorder = nil }
        self.context = nil
        self.onClose = nil
        Trace.log(.screen, "Run screen closed", ["status": run?.status.rawValue ?? "none"])
        onClose?()
        guard let context, TermsAcceptance.isCurrent(), let run, !run.isGone,
              run.status == .complete, run.sport.isRun else { return }
        BuildRunStart.runFinished(in: context)
    }
}

extension View {
    /// Shows the iPhone's run screen over everything while a run is going.
    /// Back on the run screen hides it and leaves the run going, with a "Return to …" pill at the top.
    func showsActiveRun(_ host: ActiveRunHost = .shared) -> some View {
        fullScreenCover(isPresented: host.isPresented, onDismiss: host.screenClosed) {
            if let recorder = host.recorder {
                ActiveRunView(recorder: recorder, minimize: host.minimize)
            }
        }
        // Pushes every page down to make room, like PowerJack's rest timer, so nothing hides under it.
        .safeAreaInset(edge: .top, spacing: 0) {
            if let run = host.minimizedRun {
                ReturnToRunPill(run: run, open: host.returnToRun)
                    .padding(.horizontal)
                    .padding(.bottom, LayoutMetrics.compactSpacing)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.snappy, value: host.minimizedRun != nil)
        // Discarded from the Watch while hidden: the pill goes. Finished there: the summary comes up.
        .onChange(of: host.minimizedRun?.status) { _, status in
            if status == nil {
                host.minimizedRunEnded()
            } else if status == .complete {
                host.returnToRun()
            }
        }
    }
}

/// The pill at the top of the app while a run goes on behind it: "Return to Hike" and the running time.
/// Tapping it brings the run screen back.
struct ReturnToRunPill: View {
    let run: Run
    let open: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static func title(for sport: WorkoutSport) -> String {
        "Return to \(sport.noun.capitalized)"
    }

    var body: some View {
        Button {
            Trace.tap("App", "Return to run pill")
            open()
        } label: {
            // Ticks as each second of running time turns over, in step with the run screen.
            TimelineView(.periodic(from: run.clockStart(), by: 1)) { context in
                let isPaused = run.status == .paused
                HStack(spacing: 10) {
                    Image(systemName: run.sport.systemImage)
                        .font(.title3.weight(.semibold))
                        .symbolEffect(.pulse, options: .repeating, isActive: !reduceMotion && !isPaused)
                    Text(Self.title(for: run.sport))
                        .font(.headline.weight(.bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    // A gap between the name and the time, as on PowerJack's rest timer, which fits its words.
                    Color.clear.frame(width: 12, height: 1)
                    if isPaused {
                        Text("Paused")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                    Text(RunFormat.duration(run.activeDuration(at: context.date)))
                        .font(.title3.weight(.bold).monospacedDigit())
                        .foregroundStyle(isPaused ? AnyShapeStyle(.secondary) : AnyShapeStyle(.tint))
                        .contentTransition(.numericText())
                }
                .foregroundStyle(.tint)
                .padding(.horizontal, 18)
                .frame(minHeight: 44)
                .background(.black, in: .capsule)
                .overlay(Capsule().strokeBorder(.white.opacity(0.12)))
                .shadow(color: .black.opacity(0.25), radius: 10, y: 4)
                .environment(\.colorScheme, .dark)
            }
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Self.title(for: run.sport))
        .accessibilityValue(run.status == .paused ? "Paused" : "")
        .accessibilityHint("Shows the \(run.sport.noun) screen.")
        .accessibilityAddTraits(.isButton)
    }
}
