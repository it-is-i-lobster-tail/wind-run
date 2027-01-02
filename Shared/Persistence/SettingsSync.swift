//
//  SettingsSync.swift
//  Wind Run
//

import Foundation
import OSLog
import WatchConnectivity
#if os(watchOS)
import SwiftData
#endif

/// Keeps units, pace call-outs and haptics the same on iPhone and Apple Watch, whichever one they were changed on.
/// Today's coach sessions, saved workouts and waiting PowerJack Runs go to the watch. Finished watch runs go back to the paired
/// iPhone, which confirms each save. Its existing iCloud setting controls whether they sync onward.
///
/// Each setting carries when it last changed, so a change on each device merges key by key: units changed
/// on the iPhone and haptics changed on the watch both stay.
final class SettingsSync: NSObject {
    static let shared = SettingsSync()

    /// The settings that follow the runner between devices.
    static let keys = [
        DistanceUnit.storageKey,
        HapticDevices.storageKey,
        HapticPattern.storageKey,
        DisplayScreen.storageKey,
        // The saved displays and which one each kind of run shows; a saved workout's pick goes with it.
        DisplayLibrary.screensKey,
        DisplayLibrary.defaultKey,
        // For calories on the watch's run screen. It goes straight to the paired watch, never through a server.
        BodyWeight.storageKey,
        // Only the iPhone can ask Apple whether the person is 18 or older; the watch follows its yes or no.
        AgeCheck.storageKey,
        // So the watch and the iPhone ask for the treadmill's distance, or stop asking, together.
        TreadmillDistanceCheck.storageKey,
        TreadmillDistanceCheck.indoorRideKey,
    ] + DisplayRunKind.storageKeys + PaceCalloutSettings.syncedKeys
    private static let changedAtKey = "settingsChangedAt"
    /// When each synced setting last changed, on this device or the other. Kept on the device only.
    private static let keyChangedAtKey = "settingsKeyChangedAt"
    /// The synced settings stored as numbers, which travel as text like the rest.
    static let numberKeys: Set<String> = Set(PaceCalloutSettings.numericKeys + [BodyWeight.storageKey] + TreadmillDistanceCheck.storageKeys)
    // Read from WatchConnectivity's own queue, so they can't be main-actor isolated.
    private nonisolated static let settingsField = "settings"
    private nonisolated static let changedAtField = "changedAt"
    private nonisolated static let keyChangedAtField = "keyChangedAt"
    private nonisolated static let removedField = "removed"
    private nonisolated static let coachTodayField = "coachToday"
    /// Today's coach sessions as JSON: the ones last sent on the iPhone, the ones last received on the watch.
    /// Kept on the device only.
    static let coachTodayKey = "watchCoachToday"
    private nonisolated static let savedWorkoutsField = "savedWorkouts"
    private nonisolated static let runReceiptSupportField = "supportsRunReceipts"
    private nonisolated static let receivedRunField = "savedRunID"
    private nonisolated static let runIDField = "runID"
    /// A watch run's Health workout, saved after the run itself may have gone: [run ID, workout ID].
    private nonisolated static let runHealthIDField = "runHealthID"
    /// Health workouts that came before their run, kept on the iPhone until the run comes.
    static let pendingHealthIDsKey = "pendingWatchHealthIDs"
    /// A run under way on this device, for the other one to show (`LiveRunStatus` as JSON).
    nonisolated static let liveRunField = "liveRun"
    /// Pause, Resume or Finish from the device showing a run, with the run's id.
    nonisolated static let liveRunCommandField = "liveRunCommand"
    nonisolated static let liveRunIDField = "liveRunID"
    /// Asks the other device for its live run, such as when the watch app has just opened.
    nonisolated static let liveRunHelloField = "liveRunHello"
    /// The watch asking the iPhone for its settings, such as a newly paired watch still waiting for the age
    /// check's answer. Asking wakes the iPhone app, so it answers even when nobody opens it.
    nonisolated static let settingsHelloField = "settingsHello"
    /// Sent by the device showing the other's run while it's on screen there, true, and when it stops, false.
    nonisolated static let liveRunWatchingField = "liveRunWatching"
    /// Marks a message that carries the whole application context, sent as well while the other device is
    /// awake, so a change shows there at once instead of whenever the system passes the context on.
    nonisolated static let contextNowField = "contextNow"
    /// The largest context also sent as a message. Watch Connectivity takes messages up to about 64 KB;
    /// anything bigger, such as many saved routes, waits for the context alone.
    static let contextMessageLimit = 48_000
    /// The Intervals page's saved workouts as JSON: the ones last sent on the iPhone, the ones last received
    /// on the watch. Kept on the device only; the workouts themselves sync through iCloud with the runs.
    static let savedWorkoutsKey = "watchSavedWorkouts"
    nonisolated static let powerJackRunsField = "powerJackRuns"
    /// The PowerJack Runs waiting to be run, as JSON: the ones last sent on the iPhone, the ones last received
    /// on the watch. Kept on the device only. An iPhone that never had one sends nothing, as before.
    static let powerJackRunsKey = "watchPowerJackRuns"

    private let defaults: UserDefaults
    /// The values last sent or received, so applying a received change doesn't echo it back.
    private var lastSynced: [String: String] = [:]
    /// True while writing values that came from the other device, which aren't a local change.
    private var isApplyingReceived = false
    private var observer: NSObjectProtocol?
    /// What the live run link last found, traced only when it changes.
    private var lastLiveReach: String?
    #if os(iOS)
    /// Commits a run received from the watch and returns the ID to acknowledge.
    var runReceived: ((Data) -> UUID?)?
    /// Gives a watch run its Health workout. Returns false when the run isn't here yet.
    var healthIDReceived: ((_ healthID: UUID, _ runID: UUID) -> Bool)?
    #elseif os(watchOS)
    var watchRunContext: ModelContext?
    private var runAttempts: [UUID: ContinuousClock.Instant] = [:]
    private var runRetry: Task<Void, Never>?
    private static let runRetryInterval: Duration = .seconds(30)
    private nonisolated static let expectsReceiptField = "expectsRunReceipt"
    /// Runs not to send yet, such as a treadmill run whose distance the runner hasn't confirmed.
    private var heldRunIDs: Set<UUID> = []
    /// Health workouts for runs that couldn't be told to the iPhone yet: run ID → workout ID. Kept on the
    /// watch until Watch Connectivity has taken them.
    static let unsentHealthIDsKey = "unsentWatchHealthIDs"
    #endif

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func start() {
        guard WCSession.isSupported(), observer == nil else { return }
        observeDefaults()
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    /// Starts treating changes to the synced keys as the runner's own, to send to the other device.
    func observeDefaults() {
        lastSynced = snapshot()
        observer = NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification,
            object: defaults,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.localSettingsChanged() }
        }
    }

    /// The synced values as strings, which property lists and comparisons both handle simply.
    private func snapshot() -> [String: String] {
        var values: [String: String] = [:]
        for key in Self.keys {
            if let value = defaults.object(forKey: key) {
                values[key] = "\(value)"
            }
        }
        return values
    }

    var changedAt: Date {
        defaults.object(forKey: Self.changedAtKey) as? Date ?? .distantPast
    }

    /// When each synced setting last changed. Empty for settings that never changed since this came in.
    var keyChangedAt: [String: Date] {
        get { (defaults.dictionary(forKey: Self.keyChangedAtKey) as? [String: Date]) ?? [:] }
        set { defaults.set(newValue, forKey: Self.keyChangedAtKey) }
    }

    private func localSettingsChanged() {
        guard !isApplyingReceived else { return }
        let current = snapshot()
        guard current != lastSynced else { return }
        let now = Date.now
        var dates = keyChangedAt
        for key in Self.keys where current[key] != lastSynced[key] {
            dates[key] = now
        }
        lastSynced = current
        keyChangedAt = dates
        defaults.set(now, forKey: Self.changedAtKey)
        send()
    }

    /// Sends everything again, such as after the link test put a try in the last context.
    func resend() { send() }

    fileprivate func send() {
        let session = WCSession.default
        guard session.activationState == .activated else { return }
        #if os(iOS)
        guard session.isPaired, session.isWatchAppInstalled else { return }
        #else
        guard session.isCompanionAppInstalled else { return }
        #endif
        let context = applicationContext()
        guard !context.isEmpty else { return }
        Trace.log(.watch, "Sending settings and workouts to the other device", ["parts": context.keys.sorted().joined(separator: "+")])
        do {
            try session.updateApplicationContext(context)
        } catch {
            Logger.settings.error("Couldn't send settings to the other device: \(error)")
            Trace.error("Couldn't send settings to the other device", error)
        }
        sendContextNow(context, over: session)
    }

    /// The context also goes as a message while the other device is awake, which gets there in a fraction
    /// of a second. The context itself still goes too, for when the message doesn't.
    private func sendContextNow(_ context: [String: Any], over session: WCSession) {
        guard session.isReachable else { return }
        var message = context
        message[Self.contextNowField] = true
        guard let size = try? PropertyListSerialization.data(fromPropertyList: message, format: .binary, options: 0).count,
              size <= Self.contextMessageLimit else {
            Trace.log(.watch, "Settings too big to send at once; left to the context")
            return
        }
        session.sendMessage(message, replyHandler: nil) { error in
            Trace.error("Couldn't send settings at once; left to the context", error)
        }
    }

    /// What goes to the other device. The context replaces the last one, so it always carries everything.
    func applicationContext() -> [String: Any] {
        var context = settingsContext()
        #if os(iOS)
        context[Self.runReceiptSupportField] = true
        if let coachToday = defaults.data(forKey: Self.coachTodayKey) {
            context[Self.coachTodayField] = coachToday
        }
        if let savedWorkouts = defaults.data(forKey: Self.savedWorkoutsKey) {
            context[Self.savedWorkoutsField] = savedWorkouts
        }
        if let powerJackRuns = defaults.data(forKey: Self.powerJackRunsKey) {
            context[Self.powerJackRunsField] = powerJackRuns
        }
        #endif
        return context
    }

    /// Just the settings, small enough to answer a message with. Sent once anything was set, even if it was
    /// set before this device started watching for changes, such as an age check passed at first launch.
    func settingsContext() -> [String: Any] {
        var context: [String: Any] = [:]
        if changedAt > .distantPast || !lastSynced.isEmpty {
            context[Self.settingsField] = lastSynced
            context[Self.changedAtField] = changedAt
            let dates = keyChangedAt.filter { Self.keys.contains($0.key) }
            context[Self.keyChangedAtField] = dates
            // Settings changed back to nothing, so the other device drops them too.
            let removed = dates.keys.filter { lastSynced[$0] == nil }.sorted()
            if !removed.isEmpty {
                context[Self.removedField] = removed
            }
        }
        return context
    }

    /// Sends a live run's status or a command for it to the other device: straight away while it's
    /// reachable, otherwise queued for when it is, if `queuedIfAway`. Never sent through a server.
    func sendLive(_ message: [String: Any], queuedIfAway: Bool) {
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        #if os(iOS)
        let blocked: String? = session.activationState != .activated ? "not connected"
            : !session.isPaired ? "no watch paired"
            : !session.isWatchAppInstalled ? "watch app not installed" : nil
        #else
        let blocked: String? = session.activationState != .activated ? "not connected"
            : !session.isCompanionAppInstalled ? "iPhone app not installed" : nil
        #endif
        // Traced when it changes, so a run that never shows on the other device says why.
        let reach = blocked ?? (session.isReachable ? "reachable" : "out of reach")
        if reach != lastLiveReach {
            lastLiveReach = reach
            Trace.log(.watch, "Live run link", ["state": reach])
        }
        guard blocked == nil else { return }
        if session.isReachable {
            session.sendMessage(message, replyHandler: nil) { error in
                Trace.error("Couldn't send the live run to the other device", error)
                if queuedIfAway {
                    session.transferUserInfo(message)
                }
            }
        } else if queuedIfAway {
            session.transferUserInfo(message)
        }
    }

    /// A live run's status or command from the other device.
    nonisolated private func receiveLive(_ message: [String: Any]) -> Bool {
        if let data = message[Self.liveRunField] as? Data {
            guard let status = LiveRunStatus.decode(data) else { return true }
            Task { @MainActor in LiveRunLink.shared.receive(status) }
            return true
        }
        if let value = message[Self.liveRunCommandField] as? String {
            guard let command = LiveRunCommand(rawValue: value),
                  let id = (message[Self.liveRunIDField] as? String).flatMap(UUID.init(uuidString:)) else { return true }
            Task { @MainActor in LiveRunLink.shared.perform(command, runID: id) }
            return true
        }
        if let watching = message[Self.liveRunWatchingField] as? Bool {
            guard let id = (message[Self.liveRunIDField] as? String).flatMap(UUID.init(uuidString:)) else { return true }
            Task { @MainActor in LiveRunLink.shared.otherDeviceWatching(watching, runID: id) }
            return true
        }
        if message[Self.liveRunHelloField] != nil {
            Task { @MainActor in LiveRunLink.shared.sendNow() }
            return true
        }
        return false
    }

    #if os(iOS)
    /// Hands today's coach sessions to the watch, when they changed.
    func sendCoachToday(_ sessions: [WatchCoachSession]) {
        guard let data = WatchCoachSession.encode(sessions), data != defaults.data(forKey: Self.coachTodayKey) else { return }
        defaults.set(data, forKey: Self.coachTodayKey)
        send()
    }

    /// Hands the Intervals page's saved workouts to the watch, when they changed.
    func sendSavedWorkouts(_ workouts: [WatchSavedWorkout]) {
        guard let data = WatchSavedWorkout.encode(workouts), data != defaults.data(forKey: Self.savedWorkoutsKey) else { return }
        defaults.set(data, forKey: Self.savedWorkoutsKey)
        send()
    }

    /// Hands the waiting PowerJack Runs to the watch, when they changed. Nothing is sent until there's been one.
    func sendPowerJackRuns(_ runs: [PowerJackRun]) {
        guard !runs.isEmpty || defaults.data(forKey: Self.powerJackRunsKey) != nil,
              let data = PowerJackRunList.encode(runs), data != defaults.data(forKey: Self.powerJackRunsKey) else { return }
        defaults.set(data, forKey: Self.powerJackRunsKey)
        send()
    }
    #endif

    #if os(watchOS)
    fileprivate func receive(_ parts: WorkoutParts) {
        if let data = parts.coachToday { receiveCoachToday(data) }
        if let data = parts.savedWorkouts { receiveSavedWorkouts(data) }
        if let data = parts.powerJackRuns { receivePowerJackRuns(data) }
    }

    fileprivate func receiveCoachToday(_ data: Data) {
        // Unchanged, it isn't written again, so screens showing it don't redraw for nothing.
        guard defaults.data(forKey: Self.coachTodayKey) != data else { return }
        defaults.set(data, forKey: Self.coachTodayKey)
    }

    fileprivate func receiveSavedWorkouts(_ data: Data) {
        // Unchanged, it isn't written again, so screens showing it don't redraw for nothing.
        guard defaults.data(forKey: Self.savedWorkoutsKey) != data else { return }
        defaults.set(data, forKey: Self.savedWorkoutsKey)
    }

    fileprivate func receivePowerJackRuns(_ data: Data) {
        // Unchanged, it isn't written again, so screens showing it don't redraw for nothing.
        guard defaults.data(forKey: Self.powerJackRunsKey) != data else { return }
        defaults.set(data, forKey: Self.powerJackRunsKey)
    }
    #endif

    /// The coach sessions, saved workouts and PowerJack Runs in an application context, each nil when it
    /// didn't come, such as from an older iPhone app.
    nonisolated struct WorkoutParts: Sendable {
        var coachToday: Data?
        var savedWorkouts: Data?
        var powerJackRuns: Data?

        init(_ context: [String: Any]) {
            coachToday = context[SettingsSync.coachTodayField] as? Data
            savedWorkouts = context[SettingsSync.savedWorkoutsField] as? Data
            powerJackRuns = context[SettingsSync.powerJackRunsField] as? Data
        }
    }

    #if os(iOS)
    /// A watch run's Health workout. Kept for later when the run hasn't come yet.
    fileprivate func receiveHealthID(_ healthID: UUID, ofRun runID: UUID) {
        if healthIDReceived?(healthID, runID) == true { return }
        var pending = defaults.dictionary(forKey: Self.pendingHealthIDsKey) as? [String: String] ?? [:]
        pending[runID.uuidString] = healthID.uuidString
        // Only a handful are ever waiting; an old one whose run never came isn't worth keeping.
        if pending.count > 50 { pending = [runID.uuidString: healthID.uuidString] }
        defaults.set(pending, forKey: Self.pendingHealthIDsKey)
    }

    /// Gives a run that just came from the watch the Health workout that came before it.
    fileprivate func applyPendingHealthID(toRun runID: UUID) {
        var pending = defaults.dictionary(forKey: Self.pendingHealthIDsKey) as? [String: String] ?? [:]
        guard let value = pending[runID.uuidString], let healthID = UUID(uuidString: value) else { return }
        if healthIDReceived?(healthID, runID) == true {
            pending[runID.uuidString] = nil
            defaults.set(pending, forKey: Self.pendingHealthIDsKey)
        }
    }
    #elseif os(watchOS)
    /// Tells the iPhone which Health workout a watch run was saved as, since the run may have gone first.
    /// Kept until Watch Connectivity is ready to take it, so one saved before it started isn't lost.
    func sendHealthID(_ healthID: UUID, ofRun runID: UUID) {
        var unsent = defaults.dictionary(forKey: Self.unsentHealthIDsKey) as? [String: String] ?? [:]
        unsent[runID.uuidString] = healthID.uuidString
        defaults.set(unsent, forKey: Self.unsentHealthIDsKey)
        sendUnsentHealthIDs()
    }

    /// Hands the kept Health workouts to Watch Connectivity, which delivers them even after the app closes.
    func sendUnsentHealthIDs() {
        let session = WCSession.default
        guard session.activationState == .activated, session.isCompanionAppInstalled,
              let unsent = defaults.dictionary(forKey: Self.unsentHealthIDsKey) as? [String: String], !unsent.isEmpty
        else { return }
        for (runID, healthID) in unsent {
            session.transferUserInfo([Self.runHealthIDField: [runID, healthID]])
        }
        defaults.removeObject(forKey: Self.unsentHealthIDsKey)
    }
    #endif

    #if os(watchOS)
    /// Asks the iPhone for its settings while the watch has no age check answer, such as just after it was
    /// paired, when the iPhone may not have sent anything to it yet. The answer is merged like a context.
    func askForSettingsIfWaiting() {
        guard AgeCheck.status(in: defaults) == nil else { return }
        let session = WCSession.default
        guard session.activationState == .activated, session.isCompanionAppInstalled, session.isReachable else { return }
        Trace.log(.watch, "Asking the iPhone for settings")
        session.sendMessage([Self.settingsHelloField: true], replyHandler: { [weak self] reply in
            self?.receiveContext(reply)
        }, errorHandler: { error in
            Trace.error("Couldn't ask the iPhone for settings", error)
        })
    }

    /// Keeps a finished run back from the iPhone until `sendRun`, such as while the runner checks a
    /// treadmill run's distance, so the iPhone doesn't get it with the distance before it was fixed.
    func holdRun(_ id: UUID) {
        heldRunIDs.insert(id)
    }

    /// Stages a finished run, including one finished during recovery, even while the phone is offline.
    func sendRun(_ run: Run) {
        heldRunIDs.remove(run.runID)
        let confirmed = WatchRunHistory.receipts(from: defaults.data(forKey: WatchRunHistory.receiptsKey))
        guard !confirmed.contains(run.runID), let record = WatchRunRecord(run) else { return }
        _ = stage(record)
        sendPendingRuns()
    }

    private func stage(_ record: WatchRunRecord) -> URL? {
        guard let data = record.encoded(), let url = Self.pendingRunURL(for: record.runID) else {
            Logger.settings.error("Couldn't prepare a watch run for transfer.")
            return nil
        }
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: url, options: .atomic)
            return url
        } catch {
            Logger.settings.error("Couldn't stage a watch run: \(error)")
            return nil
        }
    }

    /// Retries runs awaiting a receipt and stages completed runs from before this version of the app.
    func sendPendingRuns() {
        let session = WCSession.default
        guard session.activationState == .activated, session.isCompanionAppInstalled else { return }
        let canConfirm = session.receivedApplicationContext[Self.runReceiptSupportField] as? Bool == true
        let confirmed = WatchRunHistory.receipts(from: defaults.data(forKey: WatchRunHistory.receiptsKey))
        var pending = Self.pendingRuns().filter { !confirmed.contains($0.key) }
        if canConfirm, let watchRunContext {
            do {
                let ended = try watchRunContext.fetch(FetchDescriptor<Run>(predicate: #Predicate { $0.endDateValue != nil }))
                for run in ended where pending[run.runID] == nil && !confirmed.contains(run.runID) {
                    guard let record = WatchRunRecord(run), let url = stage(record) else { continue }
                    pending[run.runID] = url
                }
            } catch {
                Trace.error("Couldn't look up watch runs to sync", error)
            }
        }

        let underway = Set(session.outstandingFileTransfers.compactMap {
            ($0.file.metadata?[Self.runIDField] as? String).flatMap(UUID.init(uuidString:))
        })
        let now = ContinuousClock.now
        for (id, url) in pending where !underway.contains(id) && !heldRunIDs.contains(id) {
            // Older phone apps can still receive coached runs. Other workouts wait for the full importer.
            if !canConfirm {
                guard let data = try? Data(contentsOf: url), WatchRunRecord.decode(data)?.kind == .coached else { continue }
            }
            if let last = runAttempts[id], now - last < Self.runRetryInterval {
                scheduleRunRetry(after: Self.runRetryInterval - (now - last))
                continue
            }
            runAttempts[id] = now
            session.transferFile(url, metadata: [Self.runIDField: id.uuidString, Self.expectsReceiptField: canConfirm])
        }
    }

    private func scheduleRunRetry(after delay: Duration) {
        guard runRetry == nil else { return }
        runRetry = Task {
            try? await Task.sleep(for: delay)
            runRetry = nil
            sendPendingRuns()
        }
    }

    fileprivate func confirmRun(_ id: UUID) {
        WatchRunHistory.recordReceipt(for: id, in: defaults)
        removeStagedRun(id)
    }

    fileprivate func removeStagedRun(_ id: UUID) {
        runAttempts.removeValue(forKey: id)
        if let url = Self.pendingRunURL(for: id) {
            try? FileManager.default.removeItem(at: url)
        }
    }

    /// Gives Watch Connectivity time to deliver queued receipts while the scene wakes in the background.
    func finishBackgroundDelivery() async {
        let session = WCSession.default
        let deadline = ContinuousClock.now + .seconds(5)
        while ContinuousClock.now < deadline, session.activationState != .activated || session.hasContentPending {
            do {
                try await Task.sleep(for: .milliseconds(100))
            } catch {
                return
            }
        }
    }

    private nonisolated static var pendingRunsFolder: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("PendingRuns", isDirectory: true)
    }

    private nonisolated static func pendingRunURL(for id: UUID) -> URL? {
        pendingRunsFolder?.appendingPathComponent("\(pendingRunPrefix)\(id.uuidString).json")
    }

    private static func pendingRuns() -> [UUID: URL] {
        guard let folder = pendingRunsFolder,
              let files = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        else { return [:] }
        return files.reduce(into: [:]) { result, url in
            guard url.pathExtension == "json",
                  let name = runID(fromPendingFileName: url.deletingPathExtension().lastPathComponent),
                  let id = UUID(uuidString: name) else { return }
            result[id] = url
        }
    }
    #endif

    /// A waiting run's file is named for its run id after this, such as "run-<id>.json".
    private nonisolated static let pendingRunPrefix = "run-"

    /// The run id in a waiting run's file name without its extension, or nil for any other file.
    nonisolated static func runID(fromPendingFileName name: String) -> String? {
        name.hasPrefix(pendingRunPrefix) ? String(name.dropFirst(pendingRunPrefix.count)) : nil
    }

    /// Applies the other device's settings, each one only if it changed there after it last changed here.
    /// `keyChangedAt` is nil from an older app, which only says when anything last changed; each setting then
    /// goes with that.
    func receive(_ values: [String: String], changedAt received: Date, keyChangedAt theirDates: [String: Date]? = nil, removed: Set<String> = []) {
        let ourDates = keyChangedAt
        let ourChangedAt = changedAt
        var merged = ourDates
        var applied = 0
        isApplyingReceived = true
        defer { isApplyingReceived = false }
        for key in Self.keys {
            #if os(iOS)
            // Only the iPhone asks Apple for the age; it never takes the watch's copy of the answer.
            if key == AgeCheck.storageKey { continue }
            #endif
            let theirs = Self.theirChangeDate(for: key, theirDates: theirDates, ourDates: ourDates, received: received)
            let hasOurs = ourDates[key] != nil || defaults.object(forKey: key) != nil
            guard Self.theirsWins(theirs: theirs, ours: ourDates[key] ?? ourChangedAt, hasOurs: hasOurs, theyHaveIt: values[key] != nil)
            else { continue }
            if removed.contains(key) {
                defaults.removeObject(forKey: key)
            } else if let value = values[key] {
                if Self.numberKeys.contains(key) {
                    guard let number = Double(value) else { continue }
                    defaults.set(number, forKey: key)
                } else {
                    defaults.set(value, forKey: key)
                }
            } else {
                continue
            }
            merged[key] = theirs
            applied += 1
        }
        if theirDates != nil {
            keyChangedAt = merged
        }
        if received > ourChangedAt {
            defaults.set(received, forKey: Self.changedAtKey)
        }
        lastSynced = snapshot()
        // How old the settings are, never the time they changed.
        Trace.log(.watch, "Settings from the other device", [
            "applied": applied,
            "keys": values.count,
            "ageSeconds": max(0, Date.now.timeIntervalSince(received)),
        ])
    }

    /// Whether the other device's value for a setting replaces this one's. A setting this device has never had
    /// always takes theirs: otherwise any change here, such as on a newly paired watch, would make every older
    /// setting from the iPhone lose, the age check's answer included.
    static func theirsWins(theirs: Date, ours: Date, hasOurs: Bool, theyHaveIt: Bool) -> Bool {
        if !hasOurs && theyHaveIt { return true }
        return theirs > ours
    }

    /// When the other device last changed `key`, to weigh against when it last changed here.
    static func theirChangeDate(for key: String, theirDates: [String: Date]?, ourDates: [String: Date], received: Date) -> Date {
        // An older app only says when anything last changed.
        guard let theirDates else { return received }
        if let date = theirDates[key] { return date }
        // A setting the other device never changed loses to one changed here.
        return ourDates[key] == nil ? received : .distantPast
    }

    fileprivate func activated(with received: ReceivedSettings?, parts: WorkoutParts, failed: Bool) {
        if failed {
            Logger.settings.error("Watch connection didn't start")
        }
        if let received {
            receive(received.values, changedAt: received.changedAt, keyChangedAt: received.keyChangedAt, removed: received.removed)
        }
        #if os(watchOS)
        receive(parts)
        sendPendingRuns()
        sendUnsentHealthIDs()
        askForSettingsIfWaiting()
        #endif
        // A run already going on the other device shows at once, rather than at its next reading.
        LiveRunLink.shared.askForRemote()
        send()
    }

    /// The settings part of an application context.
    fileprivate struct ReceivedSettings: Sendable {
        var values: [String: String]
        var changedAt: Date
        var keyChangedAt: [String: Date]?
        var removed: Set<String>

        nonisolated init?(_ context: [String: Any]) {
            guard let values = context[SettingsSync.settingsField] as? [String: String],
                  let changedAt = context[SettingsSync.changedAtField] as? Date
            else { return nil }
            self.values = values
            self.changedAt = changedAt
            keyChangedAt = context[SettingsSync.keyChangedAtField] as? [String: Date]
            removed = Set(context[SettingsSync.removedField] as? [String] ?? [])
        }
    }
}

extension SettingsSync: WCSessionDelegate {
    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        Trace.log(.watch, "Connection started", ["state": activationState.rawValue, "failed": error != nil])
        if let error {
            Trace.error("Watch connection didn't start", error)
        }
        let context = session.receivedApplicationContext
        let received = ReceivedSettings(context)
        let parts = WorkoutParts(context)
        let failed = error != nil
        Task { @MainActor in
            self.activated(with: received, parts: parts, failed: failed)
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        Trace.log(.watch, "Received settings and workouts", ["parts": applicationContext.keys.sorted().joined(separator: "+")])
        _ = LinkProbe.receive(applicationContext)
        receiveContext(applicationContext)
    }

    /// Settings and workouts, from the context or from a message sent at once alongside it. Receiving the
    /// same ones twice changes nothing the second time.
    nonisolated private func receiveContext(_ applicationContext: [String: Any]) {
        #if os(watchOS)
        let parts = WorkoutParts(applicationContext)
        Task { @MainActor in self.receive(parts) }
        if applicationContext[Self.runReceiptSupportField] as? Bool == true {
            Task { @MainActor in self.sendPendingRuns() }
        }
        #endif
        guard let received = ReceivedSettings(applicationContext) else { return }
        Task { @MainActor in
            self.receive(received.values, changedAt: received.changedAt, keyChangedAt: received.keyChangedAt, removed: received.removed)
        }
    }

    #if os(iOS)
    /// The received file goes away when this returns, so read it before moving to the main actor.
    nonisolated func session(_ session: WCSession, didReceive file: WCSessionFile) {
        guard let data = try? Data(contentsOf: file.fileURL) else {
            Logger.settings.error("Couldn't read a run sent from the watch.")
            return
        }
        Task { @MainActor in
            guard let id = self.runReceived?(data) else { return }
            self.applyPendingHealthID(toRun: id)
            let session = WCSession.default
            guard session.activationState == .activated, session.isPaired, session.isWatchAppInstalled else { return }
            let receipt = id.uuidString
            guard !session.outstandingUserInfoTransfers.contains(where: { $0.userInfo[Self.receivedRunField] as? String == receipt })
            else { return }
            session.transferUserInfo([Self.receivedRunField: receipt])
        }
    }
    #elseif os(watchOS)
    nonisolated func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any]) {
        if LinkProbe.receive(userInfo) || receiveLive(userInfo) { return }
        guard let value = userInfo[Self.receivedRunField] as? String, let id = UUID(uuidString: value) else { return }
        Task { @MainActor in self.confirmRun(id) }
    }

    nonisolated func session(_ session: WCSession, didFinish fileTransfer: WCSessionFileTransfer, error: Error?) {
        if let error {
            Trace.error("A watch run transfer failed", error)
            Task { @MainActor in self.sendPendingRuns() }
            return
        }
        let metadata = fileTransfer.file.metadata
        // Legacy deliveries leave the original run visible. Only a save receipt confirms sync.
        if metadata?[Self.expectsReceiptField] as? Bool != true,
           let value = metadata?[Self.runIDField] as? String, let id = UUID(uuidString: value) {
            Task { @MainActor in self.removeStagedRun(id) }
        }
    }

    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        guard session.isReachable else { return }
        Task { @MainActor in
            self.sendPendingRuns()
            self.askForSettingsIfWaiting()
            LiveRunLink.shared.askForRemote()
        }
    }
    #endif

    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        if LinkProbe.receive(message) { return }
        if message[Self.contextNowField] != nil {
            Trace.log(.watch, "Received settings and workouts at once", ["parts": message.keys.sorted().joined(separator: "+")])
            receiveContext(message)
            return
        }
        _ = receiveLive(message)
    }

    /// A message that waits for an answer, such as a link test's try.
    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any], replyHandler: @escaping ([String: Any]) -> Void) {
        if LinkProbe.receive(message, replyHandler: replyHandler) { return }
        #if os(iOS)
        if message[Self.settingsHelloField] != nil {
            nonisolated(unsafe) let reply = replyHandler
            Task { @MainActor in
                Trace.log(.watch, "Watch asked for settings")
                reply(self.settingsContext())
                // The rest, such as today's coach sessions, follows in the context.
                self.send()
            }
            return
        }
        #endif
        _ = receiveLive(message)
        replyHandler([:])
    }

    #if os(iOS)
    nonisolated func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any]) {
        if LinkProbe.receive(userInfo) { return }
        if let ids = userInfo[Self.runHealthIDField] as? [String], ids.count == 2,
           let runID = UUID(uuidString: ids[0]), let healthID = UUID(uuidString: ids[1]) {
            Task { @MainActor in self.receiveHealthID(healthID, ofRun: runID) }
            return
        }
        _ = receiveLive(userInfo)
    }

    /// The watch app came on screen: it gets the run under way here at once, not at the next beat.
    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        guard session.isReachable else { return }
        Task { @MainActor in
            LiveRunLink.shared.sendNow()
            LiveRunLink.shared.askForRemote()
        }
    }

    /// The watch app was just installed, or the runner paired a watch. Catch it up.
    nonisolated func sessionWatchStateDidChange(_ session: WCSession) {
        Trace.log(.watch, "Watch state changed", ["paired": session.isPaired, "appInstalled": session.isWatchAppInstalled])
        Task { @MainActor in self.send() }
    }

    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {
        Trace.log(.watch, "Connection inactive")
    }

    nonisolated func sessionDidDeactivate(_ session: WCSession) {
        Trace.log(.watch, "Connection deactivated")
        // The runner switched to another watch. Start again so this one gets settings too.
        session.activate()
    }
    #endif
}
