//
//  PowerJackRunCloudTests.swift
//  Wind Run Tests
//

import CloudKit
import Foundation
import Testing
@testable import WindRun

/// The optional iCloud copy of PowerJack Runs: records read back as the entries they hold, what comes from
/// iCloud merges into the App Group files, and the watch's two lists combine. Nothing here reaches iCloud.
@MainActor
struct PowerJackRunCloudTests {
    private let day = Date(timeIntervalSince1970: 1_800_000_000)

    private func temporaryFolder() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("PowerJackRunCloudTests-\(UUID().uuidString)")
    }

    @Test func aRecordHoldsEveryFieldOfItsEntry() throws {
        let entry = PowerJackRun(title: "Hills", windRunWorkoutID: UUID(), minutes: 25, createdAt: day)
            .finished(seconds: 1_500, meters: 5_123.4, at: day.addingTimeInterval(1_600))
        let record = CKRecord(recordType: PowerJackRunCloud.recordType, recordID: PowerJackRunCloud.recordID(entry.id))
        PowerJackRunCloud.fill(record, with: entry)
        #expect(record.recordID.zoneID == PowerJackRunCloud.zoneID)
        #expect(record["status"] as? String == "done")
        #expect(PowerJackRunCloud.entry(from: record) == entry)
    }

    @Test func aRecordFromANewerAppStillReads() throws {
        let id = UUID()
        let record = CKRecord(recordType: PowerJackRunCloud.recordType, recordID: PowerJackRunCloud.recordID(id))
        record["title"] = "Run"
        record["createdAt"] = day
        record["status"] = "paused"
        record["someNewField"] = 3
        let entry = try #require(PowerJackRunCloud.entry(from: record))
        #expect(entry.id == id)
        #expect(entry.status == .skipped)
        #expect(entry.minutes == nil && entry.durationSeconds == nil)
        #expect(entry.updatedAt == day)
    }

    @Test func aRecordOfAnotherTypeIsLeftAlone() {
        let record = CKRecord(recordType: "Something", recordID: PowerJackRunCloud.recordID(UUID()))
        record["title"] = "Run"
        record["createdAt"] = day
        #expect(PowerJackRunCloud.entry(from: record) == nil)
    }

    @Test func nothingIsKeptOrSentWhileSyncIsOff() {
        let cloud = PowerJackRunCloud(stateURL: temporaryFolder().appendingPathComponent("state.json"))
        #expect(!cloud.isRunning)
        cloud.push([PowerJackRun(title: "Run", minutes: 20, createdAt: day)], deletingMissing: true)
        #expect(cloud.entries.isEmpty)
    }

    @Test func runsFromICloudMergeIntoTheAppGroupFiles() throws {
        let store = PowerJackRunStore(folder: temporaryFolder())
        let cloud = PowerJackRunCloud(stateURL: temporaryFolder().appendingPathComponent("state.json"))
        let defaults = try #require(UserDefaults(suiteName: "PowerJackRunCloudTests-\(UUID().uuidString)"))
        let link = PowerJackRunLink(store: store, sync: nil, cloud: cloud, defaults: defaults)

        let waiting = PowerJackRun(title: "Run", minutes: 20, createdAt: day)
        store.save(waiting)
        let gone = PowerJackRun(title: "Old", minutes: 10, createdAt: day)
        store.save(gone)
        link.refresh(now: day)
        #expect(link.waiting.count == 2)

        // A watch finished one with the iPhone left behind; another device removed the other.
        let done = waiting.finished(seconds: 1_200, meters: 4_000, at: day.addingTimeInterval(1_300))
        cloud.received?([done], [gone.id])
        #expect(store.entry(waiting.id) == done)
        #expect(store.entry(gone.id) == nil)
        #expect(link.waiting.isEmpty)

        // A late waiting copy from iCloud never undoes done.
        cloud.received?([waiting], [])
        #expect(store.entry(waiting.id)?.status == .done)
    }

    @Test func theWatchCombinesTheIPhonesListWithICloudsOne() throws {
        let fromPhone = PowerJackRun(title: "Run", minutes: 20, createdAt: day)
        let onlyInICloud = PowerJackRun(title: "Hills", minutes: 30, createdAt: day.addingTimeInterval(10))
        let doneInICloud = fromPhone.finished(seconds: 60, meters: 200, at: day.addingTimeInterval(100))
        let phone = try #require(PowerJackRunList.encode([fromPhone]))
        let iCloud = try #require(PowerJackRunList.encode([onlyInICloud]))
        #expect(PowerJackRunList.merged(fromIPhone: phone, fromICloud: iCloud, now: day) == [fromPhone, onlyInICloud])
        #expect(PowerJackRunList.merged(fromIPhone: phone, fromICloud: nil, now: day) == [fromPhone])
        #expect(PowerJackRunList.merged(fromIPhone: nil, fromICloud: iCloud, now: day) == [onlyInICloud])
        // Done in iCloud first: gone from the watch even though the iPhone's list is older.
        let finished = try #require(PowerJackRunList.encode([doneInICloud, onlyInICloud]))
        #expect(PowerJackRunList.merged(fromIPhone: phone, fromICloud: finished, now: day) == [onlyInICloud])
    }

    @Test func onlyRunsThisDeviceRemovedAreDeletedFromICloud() {
        let mine = UUID(), copied = UUID(), anotherDevices = UUID()
        // This device held two runs and has since removed one; iCloud also has a run it never held.
        let deleted = PowerJackRunCloud.removedHere(
            heldBefore: [mine, copied],
            heldNow: [mine],
            inICloud: [mine, copied, anotherDevices]
        )
        #expect(deleted == [copied])
        // A device whose App Group is empty, such as a new iPhone, deletes nothing.
        #expect(PowerJackRunCloud.removedHere(heldBefore: [], heldNow: [], inICloud: [mine, anotherDevices]).isEmpty)
    }

    @Test func theSavedStateReadsBack() throws {
        var state = PowerJackRunCloud.SavedState()
        let entry = PowerJackRun(title: "Run", minutes: 20, createdAt: day)
        state.entries[entry.id] = entry
        state.systemFields[entry.id] = Data([1, 2, 3])
        let read = try JSONDecoder().decode(PowerJackRunCloud.SavedState.self, from: try JSONEncoder().encode(state))
        #expect(read.entries == state.entries)
        #expect(read.systemFields == state.systemFields)
    }
}
