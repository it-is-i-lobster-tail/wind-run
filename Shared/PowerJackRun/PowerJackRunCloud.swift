//
//  PowerJackRunCloud.swift
//  PowerJack and Wind Run
//
//  The same file is in both apps. Change it in both, together.
//

import CloudKit
import Foundation
import OSLog

/// The optional iCloud copy of the PowerJack Runs, so a run finished on another device, or on the watch with the
/// iPhone left behind, still reaches PowerJack. Only used while the app's own iCloud switch is on: PowerJack's
/// iCloud Backup, Wind Run's iCloud Sync. The App Group files stay the source on each iPhone; this only carries
/// copies between devices.
///
/// Plain records in a zone of the lifter's private database in the container both apps share. Each record is
/// one entry, named by its id, and two copies always merge with `PowerJackRun.merged`: done and skipped are
/// final, and the first result wins.
@MainActor
final class PowerJackRunCloud {
    static let containerID = "iCloud.com.stanleycloud.Shared"
    static let zoneID = CKRecordZone.ID(zoneName: "PowerJackRun", ownerName: CKCurrentUserDefaultName)
    static let recordType = "PowerJackRun"

    static let shared = PowerJackRunCloud()

    /// Entries that came from iCloud, and the ids of ones deleted there. Runs on the main actor.
    var received: ((_ entries: [PowerJackRun], _ deleted: [UUID]) -> Void)?

    private let stateURL: URL
    private var state: SavedState
    private var engine: CKSyncEngine?
    private var delegate: EngineDelegate?
    private let logger = Logger(subsystem: "com.stanleycloud.PowerJackRun", category: "iCloud")

    /// What's kept between launches: the engine's own state, the entries as iCloud last had them, and each
    /// record's system fields, so a save carries the change tag iCloud expects.
    struct SavedState: Codable {
        var engine: CKSyncEngine.State.Serialization?
        var entries: [UUID: PowerJackRun] = [:]
        var systemFields: [UUID: Data] = [:]
        /// The entries this device last had in its own App Group, so only ones it removed itself are deleted.
        var heldHere: Set<UUID>?
    }

    init(stateURL: URL = URL.applicationSupportDirectory.appending(path: "PowerJackRunCloud.json")) {
        self.stateURL = stateURL
        state = (try? Data(contentsOf: stateURL)).flatMap { try? JSONDecoder().decode(SavedState.self, from: $0) } ?? SavedState()
    }

    var isRunning: Bool { engine != nil }

    /// Starts or stops syncing with the app's iCloud switch. Stopping keeps nothing new from leaving the device;
    /// what's already in iCloud stays until each entry is resolved.
    func setEnabled(_ enabled: Bool) {
        if enabled, engine == nil {
            let delegate = EngineDelegate(owner: self)
            var configuration = CKSyncEngine.Configuration(
                database: CKContainer(identifier: Self.containerID).privateCloudDatabase,
                stateSerialization: state.engine,
                delegate: delegate
            )
            configuration.automaticallySync = true
            self.delegate = delegate
            let engine = CKSyncEngine(configuration)
            self.engine = engine
            if state.engine == nil {
                engine.state.add(pendingDatabaseChanges: [.saveZone(CKRecordZone(zoneID: Self.zoneID))])
            }
            logger.info("PowerJack Run iCloud started")
        } else if !enabled, engine != nil {
            engine = nil
            delegate = nil
            logger.info("PowerJack Run iCloud stopped")
        }
    }

    /// Hands iCloud the entries as this device has them: new and changed ones are saved. With `deletingMissing`,
    /// ones this device had and has since removed are deleted too. One it never had, such as a run another device
    /// still needs that hasn't reached this device's App Group, is never deleted from here.
    func push(_ entries: [PowerJackRun], deletingMissing: Bool) {
        guard let engine else { return }
        var changes: [CKSyncEngine.PendingRecordZoneChange] = []
        for entry in entries {
            let merged = PowerJackRun.merged(state.entries[entry.id], entry)
            guard merged != state.entries[entry.id] else { continue }
            state.entries[entry.id] = merged
            changes.append(.saveRecord(Self.recordID(entry.id)))
        }
        if deletingMissing {
            let here = Set(entries.map(\.id))
            for id in Self.removedHere(heldBefore: state.heldHere ?? [], heldNow: here, inICloud: Set(state.entries.keys)) {
                state.entries[id] = nil
                state.systemFields[id] = nil
                changes.append(.deleteRecord(Self.recordID(id)))
            }
            if state.heldHere != here {
                state.heldHere = here
                save()
            }
        }
        guard !changes.isEmpty else { return }
        engine.state.add(pendingRecordZoneChanges: changes)
        save()
    }

    /// The entries as iCloud last had them.
    var entries: [PowerJackRun] { Array(state.entries.values) }

    /// The ids to delete from iCloud: ones this device held and no longer does, that iCloud still has.
    nonisolated static func removedHere(heldBefore: Set<UUID>, heldNow: Set<UUID>, inICloud: Set<UUID>) -> Set<UUID> {
        heldBefore.subtracting(heldNow).intersection(inICloud)
    }

    // MARK: Records

    static func recordID(_ id: UUID) -> CKRecord.ID {
        CKRecord.ID(recordName: id.uuidString, zoneID: zoneID)
    }

    /// Writes `entry` into `record`, field by field, so the records read clearly in CloudKit Console.
    static func fill(_ record: CKRecord, with entry: PowerJackRun) {
        record["title"] = entry.title
        record["windRunWorkoutID"] = entry.windRunWorkoutID?.uuidString
        record["minutes"] = entry.minutes
        record["meters"] = entry.meters
        record["createdAt"] = entry.createdAt
        record["updatedAt"] = entry.updatedAt
        record["status"] = entry.status.rawValue
        record["durationSeconds"] = entry.durationSeconds
        record["distanceMeters"] = entry.distanceMeters
        record["finishedAt"] = entry.finishedAt
        record["version"] = entry.version
    }

    /// The entry a record holds, or nil for one this version can't read.
    static func entry(from record: CKRecord) -> PowerJackRun? {
        guard record.recordType == recordType, let id = UUID(uuidString: record.recordID.recordName),
              let title = record["title"] as? String, let createdAt = record["createdAt"] as? Date else { return nil }
        var entry = PowerJackRun(
            id: id,
            title: title,
            windRunWorkoutID: (record["windRunWorkoutID"] as? String).flatMap(UUID.init(uuidString:)),
            minutes: record["minutes"] as? Int,
            meters: record["meters"] as? Double,
            createdAt: createdAt
        )
        entry.updatedAt = record["updatedAt"] as? Date ?? createdAt
        // A status from a newer version is final, as when it's read from a file.
        entry.status = (record["status"] as? String).map { PowerJackRun.Status(rawValue: $0) ?? .skipped } ?? .waiting
        entry.durationSeconds = record["durationSeconds"] as? Int
        entry.distanceMeters = record["distanceMeters"] as? Double
        entry.finishedAt = record["finishedAt"] as? Date
        entry.version = record["version"] as? Int ?? 1
        return entry
    }

    /// The record to send for an entry, on top of the last one iCloud sent back so its change tag matches.
    private func record(for recordID: CKRecord.ID) -> CKRecord? {
        guard let id = UUID(uuidString: recordID.recordName), let entry = state.entries[id] else { return nil }
        let record = state.systemFields[id].flatMap(Self.record(fromSystemFields:))
            ?? CKRecord(recordType: Self.recordType, recordID: recordID)
        Self.fill(record, with: entry)
        return record
    }

    private static func record(fromSystemFields data: Data) -> CKRecord? {
        guard let coder = try? NSKeyedUnarchiver(forReadingFrom: data) else { return nil }
        coder.requiresSecureCoding = true
        defer { coder.finishDecoding() }
        return CKRecord(coder: coder)
    }

    private static func systemFields(of record: CKRecord) -> Data {
        let coder = NSKeyedArchiver(requiringSecureCoding: true)
        record.encodeSystemFields(with: coder)
        coder.finishEncoding()
        return coder.encodedData
    }

    // MARK: Engine events

    fileprivate func handle(_ event: CKSyncEngine.Event, engine: CKSyncEngine) {
        switch event {
        case .stateUpdate(let update):
            state.engine = update.stateSerialization
            save()
        case .accountChange(let change):
            switch change.changeType {
            case .signIn:
                break
            case .signOut, .switchAccounts:
                // Another account's runs aren't this one's.
                state = SavedState()
                save()
            @unknown default:
                break
            }
        case .fetchedRecordZoneChanges(let changes):
            var fetched: [PowerJackRun] = []
            for modification in changes.modifications {
                let record = modification.record
                guard let entry = Self.entry(from: record) else { continue }
                state.systemFields[entry.id] = Self.systemFields(of: record)
                let merged = PowerJackRun.merged(state.entries[entry.id], entry)
                state.entries[entry.id] = merged
                fetched.append(merged)
                // This device's copy got further first: iCloud gets it back.
                if merged != entry { engine.state.add(pendingRecordZoneChanges: [.saveRecord(record.recordID)]) }
            }
            var deleted: [UUID] = []
            for deletion in changes.deletions {
                guard let id = UUID(uuidString: deletion.recordID.recordName) else { continue }
                state.entries[id] = nil
                state.systemFields[id] = nil
                deleted.append(id)
            }
            save()
            if !fetched.isEmpty || !deleted.isEmpty { received?(fetched, deleted) }
        case .sentRecordZoneChanges(let sent):
            for record in sent.savedRecords {
                guard let id = UUID(uuidString: record.recordID.recordName) else { continue }
                state.systemFields[id] = Self.systemFields(of: record)
            }
            var retry: [CKSyncEngine.PendingRecordZoneChange] = []
            for failure in sent.failedRecordSaves {
                let recordID = failure.record.recordID
                guard let id = UUID(uuidString: recordID.recordName) else { continue }
                switch failure.error.code {
                case .serverRecordChanged:
                    // Another device saved first: merge with its copy and send the result on top of it.
                    if let server = failure.error.serverRecord, let theirs = Self.entry(from: server) {
                        state.systemFields[id] = Self.systemFields(of: server)
                        let merged = PowerJackRun.merged(state.entries[id], theirs)
                        state.entries[id] = merged
                        received?([merged], [])
                        if merged != theirs { retry.append(.saveRecord(recordID)) }
                    }
                case .zoneNotFound:
                    engine.state.add(pendingDatabaseChanges: [.saveZone(CKRecordZone(zoneID: Self.zoneID))])
                    state.systemFields[id] = nil
                    retry.append(.saveRecord(recordID))
                case .unknownItem:
                    state.systemFields[id] = nil
                    retry.append(.saveRecord(recordID))
                default:
                    logger.error("PowerJack Run iCloud save failed: \(failure.error.code.rawValue, privacy: .public)")
                }
            }
            if !retry.isEmpty { engine.state.add(pendingRecordZoneChanges: retry) }
            save()
        case .fetchedDatabaseChanges(let changes):
            // The zone was deleted, such as by resetting iCloud data: start again from what this device has.
            if changes.deletions.contains(where: { $0.zoneID == Self.zoneID }) {
                engine.state.add(pendingDatabaseChanges: [.saveZone(CKRecordZone(zoneID: Self.zoneID))])
                engine.state.add(pendingRecordZoneChanges: state.entries.keys.map { .saveRecord(Self.recordID($0)) })
                state.systemFields = [:]
                save()
            }
        default:
            break
        }
    }

    fileprivate func nextBatch(_ context: CKSyncEngine.SendChangesContext, engine: CKSyncEngine) async -> CKSyncEngine.RecordZoneChangeBatch? {
        let pending = engine.state.pendingRecordZoneChanges.filter { context.options.scope.contains($0) }
        guard !pending.isEmpty else { return nil }
        var saves: [CKRecord] = []
        var deletes: [CKRecord.ID] = []
        for change in pending {
            switch change {
            case .saveRecord(let recordID):
                if let record = record(for: recordID) {
                    saves.append(record)
                } else {
                    // Nothing left to send for it.
                    engine.state.remove(pendingRecordZoneChanges: [change])
                }
            case .deleteRecord(let recordID):
                deletes.append(recordID)
            @unknown default:
                break
            }
        }
        guard !saves.isEmpty || !deletes.isEmpty else { return nil }
        return CKSyncEngine.RecordZoneChangeBatch(recordsToSave: saves, recordIDsToDelete: deletes, atomicByZone: false)
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(state) else { return }
        try? FileManager.default.createDirectory(at: stateURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: stateURL, options: .atomic)
    }
}

/// Hands the engine's calls to `PowerJackRunCloud` on the main actor.
private final class EngineDelegate: CKSyncEngineDelegate, @unchecked Sendable {
    private weak var owner: PowerJackRunCloud?

    init(owner: PowerJackRunCloud) {
        self.owner = owner
    }

    func handleEvent(_ event: CKSyncEngine.Event, syncEngine: CKSyncEngine) async {
        await owner?.handle(event, engine: syncEngine)
    }

    func nextRecordZoneChangeBatch(_ context: CKSyncEngine.SendChangesContext, syncEngine: CKSyncEngine) async -> CKSyncEngine.RecordZoneChangeBatch? {
        await owner?.nextBatch(context, engine: syncEngine)
    }
}
