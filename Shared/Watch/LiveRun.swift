//
//  LiveRun.swift
//  Wind Run
//

import Foundation
import HealthKit
import Observation
import WatchConnectivity

/// A run under way on one device, as the other device shows it: the iPhone shows a run recorded on the
/// watch, and the watch shows a run recorded on the iPhone. Only the device the run was started on records
/// it, so a run is never kept twice. It carries readings only: no route, place or time of day.
nonisolated struct LiveRunStatus: Codable, Equatable, Sendable {
    enum Device: String, Codable, Sendable {
        case watch
        case iPhone
    }

    enum State: String, Codable, Sendable {
        case running
        case paused
        /// Finished or discarded: the other device stops showing it.
        case ended
    }

    var runID: UUID
    var device: Device
    var sport: WorkoutSport
    var state: State
    /// Running time, leaving out pauses, when this was sent.
    var elapsed: TimeInterval
    var meters: Double
    /// Seconds per kilometer, nil with nothing to show.
    var currentPace: TimeInterval?
    var averagePace: TimeInterval?
    var beatsPerMinute: Double?
    /// When the recording device sent this, by its clock, so the time it took to arrive can be added back.
    /// Paired devices keep their clocks to Apple's time, so they agree closely. Nil from an older app. It
    /// only travels between the two devices and is never stored or traced.
    var sentAt: Date?
    /// Pedal turns a minute on a ride with a cadence sensor. Nil otherwise, and from an older app.
    var cyclingCadence: Double?
    /// True when a bike sensor says the wheel has stopped. Nil from an older app.
    var isWheelStopped: Bool?

    /// The running time at `date`, counting on from when this arrived while the run is going.
    func elapsed(at date: Date, receivedAt: Date) -> TimeInterval {
        guard state == .running else { return elapsed }
        return elapsed + max(0, date.timeIntervalSince(receivedAt))
    }

    /// The distance at `date`, counting on at the current pace between readings while the run is going, so
    /// it keeps up with the recording device instead of jumping once a second. It never counts on for more
    /// than `maximumGuess`, in case the runner stopped and the next reading is late.
    func meters(at date: Date, receivedAt: Date, maximumGuess: TimeInterval = 3) -> Double {
        guard state == .running, let pace = currentPace, pace > 0 else { return meters }
        let seconds = min(maximumGuess, max(0, date.timeIntervalSince(receivedAt)))
        return meters + seconds / pace * 1000
    }

    /// The moment, by this device's clock, that this reading was true: when it arrived less the time it
    /// spent on the way, which is never taken as more than `maximumTransit`, in case the clocks disagree.
    func readingTime(arrivedAt date: Date, maximumTransit: TimeInterval = 1.5) -> Date {
        guard let sentAt else { return date }
        return date.addingTimeInterval(-min(maximumTransit, max(0, date.timeIntervalSince(sentAt))))
    }

    func encoded() -> Data? { try? JSONEncoder().encode(self) }

    static func decode(_ data: Data) -> LiveRunStatus? {
        try? JSONDecoder().decode(LiveRunStatus.self, from: data)
    }
}

/// What the other device can do to the run it shows.
nonisolated enum LiveRunCommand: String, Codable, Sendable {
    case pause
    case resume
    /// Finishes and saves the run, as Finish does on the device recording it.
    case finish
}

/// Shows a run recorded on one device live on the other, and passes Pause, Resume and Finish back.
///
/// The recording device sends a status over Watch Connectivity while the other is reachable: every second
/// while the run is on screen there, every ten seconds otherwise, and once more when the run ends. Starting a run on the iPhone also opens Wind Run on the
/// watch, through Health, which is the only way an iPhone app can open its watch app.
@Observable
final class LiveRunLink {
    static let shared = LiveRunLink()

    /// The run under way on the other device, or nil.
    private(set) var remote: LiveRunStatus?
    /// When `remote` last arrived, by this device's clock.
    private(set) var receivedAt: Date?

    /// No word for this long and the other device's run is shown as out of reach.
    static let quietAfter: TimeInterval = 15
    /// No word for this long and it's dropped.
    static let dropAfter: TimeInterval = 10 * 60
    /// How often the recording device sends its status while the other device has the run on screen: once a
    /// second, as often as GPS gives a new distance. In between, the showing device counts the time and
    /// distance on itself.
    static let sendInterval: Duration = .seconds(1)
    /// How often it's sent while nobody is looking at it there, such as with the iPhone in a pocket. Often
    /// enough that the other device never shows it out of reach (`quietAfter`), without a message, and on
    /// the iPhone a wake of the app, every second of a long run that nobody sees. Pause, Resume and the end
    /// still go at once.
    static let unwatchedInterval: TimeInterval = 10
    /// The showing device says it's still looking this often, while it is.
    static let watchingRefresh: Duration = .seconds(10)
    /// With no word that the other device is still looking for this long, it's taken as not looking, in
    /// case its last word was lost.
    static let watchingLasts: TimeInterval = 25
    /// How long a Pause or Resume pressed here waits for the other device to agree before a reading that
    /// still says otherwise is believed again.
    static let commandSettle: TimeInterval = 3

    /// The run this device is recording, which the other device shows.
    @ObservationIgnored private weak var recorder: RunRecorder?
    @ObservationIgnored private var sendTask: Task<Void, Never>?
    @ObservationIgnored private var lastSent: LiveRunStatus?
    /// When the last status went, by this device's clock.
    @ObservationIgnored private var lastSentAt: Date?
    /// Until when the other device is taken as having the run on screen, or nil when it isn't.
    @ObservationIgnored private var watchedUntil: Date?
    /// The run from the other device that's on screen here, while it is, and what tells it so.
    @ObservationIgnored private var showingRunID: UUID?
    @ObservationIgnored private var showingTask: Task<Void, Never>?
    @ObservationIgnored private var dropTask: Task<Void, Never>?
    /// Pause or Resume pressed here and not yet confirmed: readings sent before it arrived are ignored, so
    /// the button doesn't flick back.
    @ObservationIgnored private var pendingState: (state: LiveRunStatus.State, until: Date)?
    /// Runs from the other device that ended, so a reading that arrives after the end doesn't show it again.
    @ObservationIgnored private var endedRunIDs: Set<UUID> = []
    /// Called on the watch after the iPhone finished a run there, so it's sent across like one finished on
    /// the watch's own screen.
    @ObservationIgnored var finishedFromOtherDevice: ((Run) -> Void)?
    #if os(watchOS)
    /// Keeps the watch app on screen with the wrist down while it shows the iPhone's run. It reads nothing
    /// and saves nothing.
    @ObservationIgnored private var companionSession: HeartRateMonitor?
    /// True while a run here is starting, so a reading from the iPhone can't open the companion session
    /// again in the moment between ending it and the run's own session starting.
    @ObservationIgnored var isStartingOwnRun = false
    #endif

    /// True while a run is being recorded here or shown from the other device.
    var isRunUnderWay: Bool { recorder?.isRecording == true || remote != nil }

    /// True when the other device's run hasn't been heard from for a while, such as out of Bluetooth range.
    func isQuiet(at date: Date) -> Bool {
        guard let receivedAt else { return true }
        return date.timeIntervalSince(receivedAt) > Self.quietAfter
    }

    // MARK: The recording device

    /// A run started recording here. The other device is told, and on the iPhone the watch app is opened.
    func started(_ recorder: RunRecorder) {
        self.recorder = recorder
        lastSent = nil
        lastSentAt = nil
        watchedUntil = nil
        // A run here replaces showing one from the other device.
        clearRemote()
        #if os(iOS)
        openWatchApp(for: recorder.run?.sport ?? .running)
        #endif
        sendTask?.cancel()
        sendTask = Task { [weak self] in
            while !Task.isCancelled {
                self?.sendStatus()
                try? await Task.sleep(for: Self.sendInterval)
            }
        }
    }

    /// The other device asked, such as the watch app just opening: the run here is sent at once.
    func sendNow() {
        sendStatus(force: true)
    }

    /// Asks the other device for a run under way there, so one started before this app opened shows
    /// straight away. Only while the other device is reachable; a run there sends again anyway.
    func askForRemote() {
        guard remote == nil, recorder == nil else { return }
        SettingsSync.shared.sendLive([SettingsSync.liveRunHelloField: true], queuedIfAway: false)
    }

    /// Paused or resumed here: sent at once rather than at the next beat.
    func changed(_ recorder: RunRecorder) {
        guard recorder === self.recorder else { return }
        sendStatus(force: true)
    }

    /// The run here was finished or discarded.
    func ended(_ recorder: RunRecorder) {
        guard recorder === self.recorder else { return }
        sendTask?.cancel()
        sendTask = nil
        if let run = recorder.run, var status = Self.status(for: run, recorder: recorder) {
            status.state = .ended
            status.sentAt = .now
            send(status, queuedIfAway: true)
        }
        self.recorder = nil
        lastSent = nil
        lastSentAt = nil
        watchedUntil = nil
    }

    /// The other device has this run on screen, or stopped having it. While it does, the run goes every
    /// second; otherwise every `unwatchedInterval`.
    func otherDeviceWatching(_ watching: Bool, runID: UUID, at date: Date = .now) {
        guard let run = recorder?.run, run.runID == runID else { return }
        let was = isWatched(at: date)
        watchedUntil = watching ? date.addingTimeInterval(Self.watchingLasts) : nil
        if watching != was {
            Trace.log(.watch, "Other device watching the live run", ["watching": watching])
        }
        // Just looked: it gets the run now rather than at the next beat.
        if watching, !was { sendStatus(force: true) }
    }

    private func isWatched(at date: Date) -> Bool {
        watchedUntil.map { date < $0 } ?? false
    }

    /// Whether a beat sends the status. Pause, Resume and asks from the other device are sent whatever this
    /// says. A paused run doesn't change, so it isn't sent again every beat; nor is a running one every
    /// second when nobody is looking at it on the other device.
    static func sendsOnBeat(_ status: LiveRunStatus, lastSent: LiveRunStatus?, lastSentAt: Date?, watched: Bool, at date: Date) -> Bool {
        if status.state == .paused, lastSent?.state == .paused, lastSent?.runID == status.runID { return false }
        // A new run, or one that paused or carried on since the last send, goes at once.
        guard !watched, let lastSentAt, lastSent?.runID == status.runID, lastSent?.state == status.state else { return true }
        // A beat is a little over or under a second apart, so half a second's grace.
        return date.timeIntervalSince(lastSentAt) >= unwatchedInterval - 0.5
    }

    private func sendStatus(force: Bool = false) {
        guard let recorder, let run = recorder.run, !run.isFinished,
              var status = Self.status(for: run, recorder: recorder) else { return }
        let now = Date.now
        if !force, !Self.sendsOnBeat(status, lastSent: lastSent, lastSentAt: lastSentAt, watched: isWatched(at: now), at: now) { return }
        lastSent = status
        lastSentAt = now
        status.sentAt = now
        // Only the end is queued for later: a reading that arrives late would show a run that's moved on.
        send(status, queuedIfAway: false)
    }

    static func status(for run: Run, recorder: RunRecorder, at date: Date = .now) -> LiveRunStatus? {
        let snapshot = recorder.snapshot(at: date, unit: .kilometers)
        #if os(watchOS)
        let device = LiveRunStatus.Device.watch
        #else
        let device = LiveRunStatus.Device.iPhone
        #endif
        return LiveRunStatus(
            runID: run.runID,
            device: device,
            sport: run.sport,
            state: run.isFinished ? .ended : (run.status == .paused ? .paused : .running),
            elapsed: run.activeDuration(at: date),
            meters: run.distanceMeters,
            currentPace: snapshot?.currentPace,
            averagePace: snapshot?.averagePace,
            beatsPerMinute: snapshot?.beatsPerMinute,
            cyclingCadence: snapshot?.cyclingCadence,
            isWheelStopped: snapshot?.isWheelStopped
        )
    }

    private func send(_ status: LiveRunStatus, queuedIfAway: Bool) {
        guard let data = status.encoded() else { return }
        SettingsSync.shared.sendLive([SettingsSync.liveRunField: data], queuedIfAway: queuedIfAway)
    }

    /// Pause, Resume or Finish pressed on the other device, for the run recorded here.
    func perform(_ command: LiveRunCommand, runID: UUID) {
        guard let recorder, let run = recorder.run, run.runID == runID, !run.isFinished else {
            Trace.log(.watch, "Live run command for no run here", ["command": command.rawValue])
            return
        }
        Trace.log(.watch, "Live run command from the other device", ["command": command.rawValue])
        switch command {
        case .pause: recorder.pause()
        case .resume: recorder.resume()
        case .finish:
            recorder.finish()
            finishedFromOtherDevice?(run)
        }
    }

    // MARK: The showing device

    /// A status from the other device.
    func receive(_ status: LiveRunStatus, at date: Date = .now) {
        // This device is recording its own run; it doesn't show the other one over it.
        if let run = recorder?.run, !run.isFinished { return }
        guard !endedRunIDs.contains(status.runID) else { return }
        if status.state == .ended {
            endedRunIDs.insert(status.runID)
            if remote?.runID == status.runID || remote == nil { clearRemote() }
            return
        }
        let readingTime = status.readingTime(arrivedAt: date)
        if let pending = pendingState, remote?.runID == status.runID {
            if status.state == pending.state || date >= pending.until {
                pendingState = nil
            } else {
                // Sent before Pause or Resume got there. It only shows the other device is still in reach.
                receivedAt = readingTime
                return
            }
        }
        if remote != status { remote = status }
        receivedAt = readingTime
        // A new run from the other device in place of the one on screen: it's the one being looked at now.
        if let showingRunID, showingRunID != status.runID { showing(true) }
        #if os(watchOS)
        keepWatchAwake(for: status)
        #endif
        dropTask?.cancel()
        dropTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.dropAfter))
            guard !Task.isCancelled else { return }
            Trace.log(.watch, "Live run from the other device went quiet")
            self?.clearRemote()
        }
    }

    /// Pause, Resume or Finish for the run shown from the other device.
    func send(_ command: LiveRunCommand) {
        guard let remote else { return }
        Trace.log(.tap, "Live run \(command.rawValue) for the other device")
        // Only Finish waits for the other device to come back in reach: a Pause or Resume delivered minutes
        // later would stop or start the run at a moment nobody chose.
        SettingsSync.shared.sendLive([
            SettingsSync.liveRunCommandField: command.rawValue,
            SettingsSync.liveRunIDField: remote.runID.uuidString,
        ], queuedIfAway: command == .finish)
        // Shown at once; the next status confirms it. The time stops, or starts again, where it is now.
        let now = Date.now
        switch command {
        case .pause, .resume:
            if let receivedAt { self.remote?.elapsed = remote.elapsed(at: now, receivedAt: receivedAt) }
            if let receivedAt { self.remote?.meters = remote.meters(at: now, receivedAt: receivedAt) }
            self.remote?.state = command == .pause ? .paused : .running
            receivedAt = now
            pendingState = (command == .pause ? .paused : .running, now.addingTimeInterval(Self.commandSettle))
        case .finish:
            endedRunIDs.insert(remote.runID)
            clearRemote()
        }
    }

    /// Stops showing the other device's run here. The run carries on there.
    func hideRemote() {
        guard let remote else { return }
        Trace.log(.tap, "Live run hidden")
        endedRunIDs.insert(remote.runID)
        clearRemote()
    }

    /// The other device's run is on screen here and someone can see it, or it stopped being. The other
    /// device is told, and told again every `watchingRefresh` while it lasts, so it sends every second only
    /// while someone is looking.
    func showing(_ isShowing: Bool) {
        let runID = isShowing ? remote?.runID : nil
        guard runID != showingRunID else { return }
        let previous = showingRunID
        showingRunID = runID
        showingTask?.cancel()
        showingTask = nil
        if let runID {
            showingTask = Task { [weak self] in
                while !Task.isCancelled {
                    self?.sendWatching(true, runID: runID)
                    try? await Task.sleep(for: Self.watchingRefresh)
                }
            }
        } else if let previous, remote?.runID == previous {
            sendWatching(false, runID: previous)
        }
    }

    private func sendWatching(_ watching: Bool, runID: UUID) {
        SettingsSync.shared.sendLive([
            SettingsSync.liveRunWatchingField: watching,
            SettingsSync.liveRunIDField: runID.uuidString,
        ], queuedIfAway: false)
    }

    private func clearRemote() {
        showingTask?.cancel()
        showingTask = nil
        showingRunID = nil
        dropTask?.cancel()
        dropTask = nil
        remote = nil
        receivedAt = nil
        pendingState = nil
        #if os(watchOS)
        companionSession?.stop()
        companionSession = nil
        #endif
    }

    #if os(iOS)
    /// Opens Wind Run on the paired watch, which then shows this run. Health does this for workout apps.
    private func openWatchApp(for sport: WorkoutSport) {
        let session = WCSession.default
        guard WCSession.isSupported(), session.activationState == .activated, session.isPaired, session.isWatchAppInstalled,
              HKHealthStore.isHealthDataAvailable() else { return }
        HKHealthStore().startWatchApp(with: sport.healthConfiguration) { opened, error in
            Trace.log(.watch, "Opened the watch app for the run", ["opened": opened, "failed": error != nil])
        }
    }
    #endif

    #if os(watchOS)
    /// The iPhone opened the watch app for its run. The run shows as soon as its first status comes.
    func openedForIPhoneRun(_ configuration: HKWorkoutConfiguration) {
        Trace.log(.watch, "Opened for a run on the iPhone")
        startCompanionSession(configuration)
        // Nothing heard after a minute: the session stops.
        dropTask?.cancel()
        dropTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(60))
            guard !Task.isCancelled, let self, self.remote == nil else { return }
            self.clearRemote()
        }
    }

    /// Ends the session kept while showing the iPhone's run, and waits until it has, so a run started here
    /// can open its own: only one workout session can run at a time.
    func releaseCompanionSession() async {
        guard let companionSession else { return }
        self.companionSession = nil
        Trace.log(.run, "Companion session released for a run here")
        await companionSession.stopAndWait()
    }

    private func keepWatchAwake(for status: LiveRunStatus) {
        guard status.device == .iPhone, companionSession == nil, !isStartingOwnRun, HealthSync.shared.access == .allowed else { return }
        startCompanionSession(status.sport.healthConfiguration)
    }

    private func startCompanionSession(_ configuration: HKWorkoutConfiguration) {
        guard companionSession == nil, recorder == nil, !isStartingOwnRun else { return }
        let monitor = HeartRateMonitor()
        let sport = WorkoutSport(configuration)
        // Ended by watchOS, such as another workout app starting: forgotten, so the next reading can start
        // another while the iPhone's run is still shown.
        monitor.onEnded = { [weak self, weak monitor] in
            guard let self, let monitor, self.companionSession === monitor else { return }
            self.companionSession = nil
        }
        if monitor.start(at: .now, readsHeartRate: false, sport: sport) {
            companionSession = monitor
        }
    }
    #endif
}
