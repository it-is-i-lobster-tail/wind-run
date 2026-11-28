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

    @ObservationIgnored private var finishedRun: Run?
    @ObservationIgnored private var context: ModelContext?
    @ObservationIgnored private var onClose: (() -> Void)?

    /// Whether a run is going or about to start, so a second tap doesn't start a second one.
    var isBusy: Bool { recorder != nil || isStarting }

    /// Starts a run once the sensor check's workout session has ended, since only one can run at a time.
    /// `begin` starts the recorder it's given, and returns false if the run can't start after all.
    /// `onClose` runs when the run screen closes.
    func start(in context: ModelContext, onClose: (() -> Void)? = nil, _ begin: @escaping (RunRecorder) -> Bool) {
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

    /// Shows the run screen while the recorder has a run.
    var isPresented: Binding<Bool> {
        Binding(
            get: { self.recorder?.run != nil },
            set: { isPresented in
                // Dismissing can set this more than once, so keep the run from the first time.
                guard !isPresented, let recorder = self.recorder else { return }
                self.finishedRun = recorder.run
                self.recorder = nil
            }
        )
    }

    /// The run screen closed. With a coach plan, a finished run counts toward the week straight away.
    func screenClosed() {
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
              run.status == .complete, run.sport == .running else { return }
        BuildRunStart.runFinished(in: context)
    }
}

extension View {
    /// Shows the iPhone's run screen over everything while a run is going.
    func showsActiveRun(_ host: ActiveRunHost = .shared) -> some View {
        fullScreenCover(isPresented: host.isPresented, onDismiss: host.screenClosed) {
            if let recorder = host.recorder {
                ActiveRunView(recorder: recorder)
            }
        }
    }
}
