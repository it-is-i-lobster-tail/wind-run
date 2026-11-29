//
//  PowerJackRunTests.swift
//  Wind Run Tests
//

import Foundation
import SwiftData
import Testing
@testable import WindRun

/// PowerJack Run: the entry both apps share, its merge rule, the App Group files, the watch's copy, and a
/// saved run marking its step done. Also that the iPhone and watch sync is unchanged without one.
@MainActor
struct PowerJackRunTests {
    private let day = Date(timeIntervalSince1970: 1_800_000_000)
    // Kept for the whole test: a context whose container has gone can't be used.
    private let phone = WindRunSchema.makeContainer(inMemory: true)
    private let watch = WindRunSchema.makeContainer(inMemory: true)

    private func temporaryStore() -> PowerJackRunStore {
        PowerJackRunStore(folder: FileManager.default.temporaryDirectory.appendingPathComponent("PowerJackRunTests-\(UUID().uuidString)"))
    }

    private func entry(minutes: Int? = 20, createdAt: Date? = nil) -> PowerJackRun {
        PowerJackRun(title: "Run", minutes: minutes, createdAt: createdAt ?? day)
    }

    // MARK: The entry

    @Test func anEntryReadsBackAsItWasWritten() throws {
        let original = entry().finished(seconds: 1_234, meters: 4_321.5, at: day.addingTimeInterval(1_300))
        let data = try JSONEncoder().encode(original)
        #expect(try JSONDecoder().decode(PowerJackRun.self, from: data) == original)
    }

    @Test func anEntryFromANewerAppStillReads() throws {
        let id = UUID()
        let json = """
        {"id":"\(id.uuidString)","title":"Hills","createdAt":0,"updatedAt":0,"status":"paused","version":7,"someNewField":[1,2]}
        """
        let read = try JSONDecoder().decode(PowerJackRun.self, from: Data(json.utf8))
        #expect(read.id == id)
        #expect(read.minutes == nil && read.meters == nil && read.windRunWorkoutID == nil)
        // A status this version doesn't know is final, so it never shows as waiting.
        #expect(read.status == .skipped)
        #expect(read.version == 7)
    }

    @Test func doneAndSkippedAreFinalAndTheFirstResultWins() {
        let waiting = entry()
        let first = waiting.finished(seconds: 600, meters: 2_000, at: day.addingTimeInterval(700))
        let second = waiting.finished(seconds: 900, meters: 3_000, at: day.addingTimeInterval(1_000))
        let skipped = waiting.skipped(at: day.addingTimeInterval(800))

        #expect(PowerJackRun.merged(waiting, first) == first)
        #expect(PowerJackRun.merged(first, waiting) == first)
        #expect(PowerJackRun.merged(first, second) == first)
        #expect(PowerJackRun.merged(second, first) == first)
        #expect(PowerJackRun.merged(first, skipped) == first)
        #expect(PowerJackRun.merged(skipped, second) == skipped)
        #expect(first.finished(seconds: 1, meters: 1, at: .now) == first)
        #expect(skipped.finished(seconds: 1, meters: 1, at: .now) == skipped)
    }

    @Test func betweenTwoWaitingCopiesTheLaterChangeWins() {
        let older = entry()
        var newer = older
        newer.title = "Long Run"
        newer.updatedAt = day.addingTimeInterval(60)
        #expect(PowerJackRun.merged(older, newer) == newer)
        #expect(PowerJackRun.merged(newer, older) == newer)
        #expect(PowerJackRun.merged(nil, older) == older)
    }

    @Test func linksCarryTheEntryID() {
        let id = UUID()
        let windRun = PowerJackRun.windRunURL(id: id)
        #expect(windRun.scheme == "windrun")
        #expect(PowerJackRun.id(in: windRun) == id)
        #expect(PowerJackRun.powerJackURL(id: id).scheme == "powerjack")
        #expect(PowerJackRun.id(in: URL(string: "windrun://elsewhere?id=\(id.uuidString)")!) == nil)
    }

    @Test func aPlainRunStartsWithItsTimeOrDistance() {
        #expect(entry(minutes: 20).ready == .time(name: "Run", seconds: 1_200))
        var byDistance = entry(minutes: nil)
        byDistance.meters = 5_000
        #expect(byDistance.ready == .distance(name: "Run", meters: 5_000))
        #expect(entry(minutes: nil).ready == .free(name: "Run"))
    }

    // MARK: The App Group files

    @Test func theStoreKeepsOneFilePerEntryAndMergesWrites() {
        let store = temporaryStore()
        let waiting = entry()
        store.save(waiting)
        #expect(store.entries() == [waiting])

        let done = waiting.finished(seconds: 1_200, meters: 4_000, at: day.addingTimeInterval(1_300))
        store.save(done)
        // A late waiting copy, such as from a device that hadn't heard, doesn't undo done.
        #expect(store.save(waiting) == done)
        #expect(store.entry(waiting.id) == done)

        let other = entry(minutes: 30, createdAt: day.addingTimeInterval(10))
        store.save(other)
        #expect(store.entries().map(\.id) == [waiting.id, other.id])
        store.remove(waiting.id)
        #expect(store.entries() == [other])
    }

    @Test func waitingEntriesGoAfterAWeek() {
        let store = temporaryStore()
        let old = entry(createdAt: day)
        let recent = entry(createdAt: day.addingTimeInterval(6 * 24 * 60 * 60))
        store.save(old)
        store.save(recent)
        store.removeStale(now: day.addingTimeInterval(7 * 24 * 60 * 60 + 1))
        #expect(store.entries() == [recent])
    }

    @Test func theStoreKeepsWindRunsWorkouts() {
        let store = temporaryStore()
        #expect(store.windRunWorkouts().isEmpty)
        let workouts = [WindRunWorkout(id: UUID(), name: "Hills", icon: "mountain.2")]
        store.saveWindRunWorkouts(workouts)
        #expect(store.windRunWorkouts() == workouts)
    }

    // MARK: A saved run marks its step done

    private func finishedRun(in context: ModelContext, entryID: UUID?, seconds: TimeInterval = 1_250) -> Run {
        let run = Run(startDate: day)
        context.insert(run)
        run.powerJackRunIDValue = entryID
        for second in stride(from: 0, through: Int(seconds), by: 50) {
            let time = day.addingTimeInterval(TimeInterval(second))
            run.record(RouteSample(timestamp: time, latitude: 51.5 + Double(second) * 0.00003, longitude: -0.12, horizontalAccuracy: 5))
        }
        run.finish(at: day.addingTimeInterval(seconds))
        return run
    }

    @Test func aSavedRunMarksItsEntryDoneAndDeletingTheRunLeavesItDone() throws {
        let store = temporaryStore()
        let link = PowerJackRunLink(store: store, sync: nil)
        let waiting = entry()
        store.save(waiting)
        link.refresh(now: day)
        #expect(link.waiting == [waiting])

        let context = phone.mainContext
        let run = finishedRun(in: context, entryID: waiting.id)
        link.runSaved(run)

        let done = try #require(store.entry(waiting.id))
        #expect(done.status == .done)
        #expect(done.durationSeconds == 1_250)
        #expect(abs((done.distanceMeters ?? 0) - run.distanceMeters) < 0.001)
        #expect(done.finishedAt == run.endDate)
        #expect(link.waiting.isEmpty)

        context.delete(run)
        try context.save()
        link.refresh(now: day)
        #expect(store.entry(waiting.id)?.status == .done)
    }

    @Test func aRunNotFromPowerJackOrNotSavedChangesNothing() throws {
        let store = temporaryStore()
        let link = PowerJackRunLink(store: store, sync: nil)
        let waiting = entry()
        store.save(waiting)
        let context = phone.mainContext

        link.runSaved(finishedRun(in: context, entryID: nil))
        let going = Run(startDate: day)
        context.insert(going)
        going.powerJackRunIDValue = waiting.id
        link.runSaved(going)
        #expect(store.entry(waiting.id) == waiting)
    }

    @Test func aSkippedEntryStaysSkippedWhenItsRunIsSaved() throws {
        let store = temporaryStore()
        let link = PowerJackRunLink(store: store, sync: nil)
        let skipped = entry().skipped(at: day)
        store.save(skipped)
        link.runSaved(finishedRun(in: phone.mainContext, entryID: skipped.id))
        #expect(store.entry(skipped.id) == skipped)
        #expect(link.waitingEntry(skipped.id) == nil)
    }

    @Test func aRunSavedBeforeTheSkipStillCounts() throws {
        // The watch saved the run at 10:00 with the iPhone away; PowerJack finished the workout without it at 10:30.
        let store = temporaryStore()
        let link = PowerJackRunLink(store: store, sync: nil)
        let skipped = entry().skipped(at: day.addingTimeInterval(30 * 60))
        store.save(skipped)
        link.runSaved(finishedRun(in: phone.mainContext, entryID: skipped.id, seconds: 600))
        let saved = try #require(store.entry(skipped.id))
        #expect(saved.status == .done)
        #expect(saved.durationSeconds == 600)
        #expect(link.waitingEntry(skipped.id) == nil)
    }

    @Test func aLinkFromPowerJackOpensItsEntry() {
        let link = PowerJackRunLink(store: temporaryStore(), sync: nil)
        let id = UUID()
        #expect(link.open(PowerJackRun.windRunURL(id: id)))
        #expect(link.opening == id)
        #expect(!link.open(URL(string: "https://example.com")!))
    }

    // MARK: The watch

    private func defaults() -> UserDefaults {
        let name = "PowerJackRunTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    @Test func theWatchContextIsUnchangedUntilThereIsAPowerJackRun() throws {
        let defaults = defaults()
        defaults.set(Data("[]".utf8), forKey: SettingsSync.savedWorkoutsKey)
        defaults.set(Data("[]".utf8), forKey: SettingsSync.coachTodayKey)
        let sync = SettingsSync(defaults: defaults)

        #expect(Set(sync.applicationContext().keys) == ["supportsRunReceipts", "coachToday", "savedWorkouts"])
        // An empty list before there's ever been one sends nothing new.
        sync.sendPowerJackRuns([])
        #expect(sync.applicationContext()[SettingsSync.powerJackRunsField] == nil)

        let waiting = entry()
        sync.sendPowerJackRuns([waiting])
        let context = sync.applicationContext()
        #expect(Set(context.keys) == ["supportsRunReceipts", "coachToday", "savedWorkouts", "powerJackRuns"])
        #expect(context["coachToday"] as? Data == Data("[]".utf8))
        #expect(context["savedWorkouts"] as? Data == Data("[]".utf8))
        #expect(PowerJackRunList.decode(context["powerJackRuns"] as? Data, now: day) == [waiting])

        // Once there's been one, an empty list goes too, so the watch clears its list.
        sync.sendPowerJackRuns([])
        #expect(PowerJackRunList.decode(sync.applicationContext()["powerJackRuns"] as? Data, now: day).isEmpty)
    }

    @Test func theWatchReadsContextsWithAndWithoutPowerJackRuns() throws {
        let sessions = Data("[1]".utf8)
        let workouts = Data("[2]".utf8)
        let old = SettingsSync.WorkoutParts(["coachToday": sessions, "savedWorkouts": workouts, "supportsRunReceipts": true])
        #expect(old.coachToday == sessions)
        #expect(old.savedWorkouts == workouts)
        #expect(old.powerJackRuns == nil)

        let runs = try #require(PowerJackRunList.encode([entry()]))
        let new = SettingsSync.WorkoutParts(["coachToday": sessions, "savedWorkouts": workouts, "powerJackRuns": runs])
        #expect(new.coachToday == sessions)
        #expect(new.savedWorkouts == workouts)
        #expect(new.powerJackRuns == runs)
    }

    @Test func theWatchListsOnlyWaitingRunsAndSkipsOnesItCantRead() throws {
        let waiting = entry()
        let done = entry().finished(seconds: 1, meters: 1, at: day)
        let stale = entry(createdAt: day.addingTimeInterval(-8 * 24 * 60 * 60))
        let encoded = try #require(PowerJackRunList.encode([waiting, done, stale]))
        var json = String(decoding: encoded, as: UTF8.self)
        json.insert(contentsOf: "{\"unreadable\":true},", at: json.index(after: json.startIndex))
        #expect(PowerJackRunList.decode(Data(json.utf8), now: day) == [waiting])
    }

    @Test func aWatchRunCarriesItsEntryToTheIPhone() throws {
        let watch = self.watch.mainContext
        let phone = self.phone.mainContext
        let id = UUID()
        let record = try #require(WatchRunRecord(finishedRun(in: watch, entryID: id)))
        let encoded = try #require(record.encoded())
        let received = try #require(WatchRunRecord.decode(encoded))
        #expect(received.powerJackRunID == id)
        let saved = try #require(received.insert(into: phone))
        #expect(saved.powerJackRunIDValue == id)

        // And the iPhone marks it done from what arrived.
        let store = temporaryStore()
        store.save(PowerJackRun(id: id, title: "Run", minutes: 20, createdAt: day))
        PowerJackRunLink(store: store, sync: nil).runSaved(saved)
        #expect(store.entry(id)?.status == .done)
        #expect(store.entry(id)?.durationSeconds == 1_250)
    }

    @Test func aRunFromAnOlderWatchAppStillArrives() throws {
        let watch = self.watch.mainContext
        let record = try #require(WatchRunRecord(finishedRun(in: watch, entryID: nil)))
        let encoded = try #require(record.encoded())
        var object = try #require(try JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        object["powerJackRunID"] = nil
        let olderData = try JSONSerialization.data(withJSONObject: object)
        let older = try #require(WatchRunRecord.decode(olderData))
        #expect(older.powerJackRunID == nil)
        let saved = try #require(older.insert(into: phone.mainContext))
        #expect(saved.powerJackRunIDValue == nil)
        #expect(saved.runID == record.runID)
    }

    // MARK: The store

    @Test func theRunsStoreStaysOutOfTheSharedAppGroup() {
        // Both apps share an App Group; a store there would be opened by the other app too.
        let url = WindRunSchema.configuration().url
        #expect(!url.path.contains("/AppGroup/") && !url.path.contains("Shared/AppGroup"))
        #expect(url.lastPathComponent == "default.store")
    }

    // MARK: Workout ids

    @Test func savedWorkoutsGetALastingIDThatEditsKeep() throws {
        let context = phone.mainContext
        let plan = WorkoutDraft.starter().save(replacing: nil, in: context)
        let id = try #require(plan.planIDValue)
        #expect(WatchSavedWorkout(plan).planID == id)

        // Used by a run, so editing makes a copy, which is still the same workout to PowerJack.
        let run = Run(kind: .intervals, startDate: day)
        context.insert(run)
        run.intervalPlanValue = plan
        try context.save()
        var draft = WorkoutDraft(plan, preferred: .kilometers)
        draft.name = "Renamed"
        let copy = draft.save(replacing: plan, in: context)
        #expect(copy !== plan)
        #expect(copy.planIDValue == id)
    }

    @Test func workoutsFromBeforeGetAnIDAtLaunch() throws {
        let context = phone.mainContext
        let saved = IntervalPlan(name: "Old", isCustom: true)
        let coach = IntervalPlan(name: "Coach steps")
        context.insert(saved)
        context.insert(coach)
        try context.save()
        IntervalPlan.fillPlanIDs(in: context)
        #expect(saved.planIDValue != nil)
        #expect(coach.planIDValue == nil)
        let first = saved.planIDValue
        IntervalPlan.fillPlanIDs(in: context)
        #expect(saved.planIDValue == first)
    }
}
