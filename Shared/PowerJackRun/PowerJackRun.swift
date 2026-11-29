//
//  PowerJackRun.swift
//  PowerJack and Wind Run
//
//  The same file is in both apps. Change it in both, together.
//

import Foundation

/// A run PowerJack hands to Wind Run: one cardio step of a PowerJack workout. PowerJack writes it as
/// waiting when the workout starts; Wind Run marks it done with the run's time and distance when a run is
/// saved, and PowerJack marks it skipped when the step is skipped or the workout finishes without it.
///
/// Fields added later must be optional, so either app reads an entry the other one wrote with a newer version.
nonisolated struct PowerJackRun: Codable, Hashable, Identifiable, Sendable {
    enum Status: String, Codable, Sendable {
        case waiting
        case done
        case skipped

        /// A status from a newer version is final, so an entry this version can't understand never shows as waiting.
        init(from decoder: Decoder) throws {
            let value = try decoder.singleValueContainer().decode(String.self)
            self = Status(rawValue: value) ?? .skipped
        }

        var isFinal: Bool { self != .waiting }
    }

    /// How entries are written today. A newer app may write a higher one, which this version still reads.
    static let currentVersion = 1
    /// A waiting entry this old is dropped: the workout it came from is long over.
    static let waitingLimit: TimeInterval = 7 * 24 * 60 * 60

    var id: UUID
    /// What Wind Run shows: the Wind Run workout's name, or "Run" with the time or distance.
    var title: String
    /// A Wind Run saved workout to run, or nil for a plain run.
    var windRunWorkoutID: UUID?
    /// A plain run by time, in minutes, or by distance, in meters. Both nil runs until the runner finishes.
    var minutes: Int?
    var meters: Double?
    var createdAt: Date
    var updatedAt: Date
    var status: Status
    /// Filled in by Wind Run when a run is saved.
    var durationSeconds: Int?
    var distanceMeters: Double?
    var finishedAt: Date?
    var version: Int

    init(
        id: UUID = UUID(),
        title: String,
        windRunWorkoutID: UUID? = nil,
        minutes: Int? = nil,
        meters: Double? = nil,
        createdAt: Date = .now
    ) {
        self.id = id
        self.title = title
        self.windRunWorkoutID = windRunWorkoutID
        self.minutes = minutes
        self.meters = meters
        self.createdAt = createdAt
        self.updatedAt = createdAt
        self.status = .waiting
        self.version = Self.currentVersion
    }

    var isWaiting: Bool { status == .waiting }

    /// Older than the waiting limit and still waiting, so it can go.
    func isStale(now: Date = .now) -> Bool {
        isWaiting && now.timeIntervalSince(createdAt) > Self.waitingLimit
    }

    /// The entry with a saved run's result. Ignored once the entry is final: the first result wins.
    func finished(seconds: Int, meters: Double, at date: Date) -> PowerJackRun {
        guard isWaiting else { return self }
        var copy = self
        copy.status = .done
        copy.durationSeconds = max(0, seconds)
        copy.distanceMeters = max(0, meters)
        copy.finishedAt = date
        copy.updatedAt = date
        return copy
    }

    /// Done or skipped more than the waiting limit ago, so nothing late can still need it.
    func isPastKeeping(now: Date = .now) -> Bool {
        !isWaiting && now.timeIntervalSince(finishedAt ?? updatedAt) > Self.waitingLimit
    }

    /// The entry with a saved run's result, whatever it says now. Saved over the entry, it merges: it wins over a
    /// skip only when the run finished first, so a run saved before the workout was finished still counts.
    func withResult(seconds: Int, meters: Double, at date: Date) -> PowerJackRun {
        var copy = self
        copy.status = .waiting
        return copy.finished(seconds: seconds, meters: meters, at: date)
    }

    /// The entry skipped. Ignored once the entry is final.
    func skipped(at date: Date = .now) -> PowerJackRun {
        guard isWaiting else { return self }
        var copy = self
        copy.status = .skipped
        copy.finishedAt = date
        copy.updatedAt = date
        return copy
    }

    /// Two copies of one entry, from either app or device, made into one. Done and skipped are final and the
    /// first to get there wins; between two waiting copies, the one changed last wins.
    static func merged(_ ours: PowerJackRun?, _ theirs: PowerJackRun) -> PowerJackRun {
        guard let ours, ours.id == theirs.id else { return theirs }
        switch (ours.status.isFinal, theirs.status.isFinal) {
        case (true, false): return ours
        case (false, true): return theirs
        case (true, true):
            let oursAt = ours.finishedAt ?? ours.updatedAt
            let theirsAt = theirs.finishedAt ?? theirs.updatedAt
            return theirsAt < oursAt ? theirs : ours
        case (false, false):
            return theirs.updatedAt > ours.updatedAt ? theirs : ours
        }
    }

    // MARK: Links

    /// Opens Wind Run on an entry's "When you're ready" page.
    static func windRunURL(id: UUID) -> URL { url(scheme: windRunScheme, id: id) }
    /// Opens PowerJack after an entry's run, to pick up its result.
    static func powerJackURL(id: UUID) -> URL { url(scheme: powerJackScheme, id: id) }

    static let windRunScheme = "windrun"
    static let powerJackScheme = "powerjack"
    static let linkHost = "powerjack-run"

    private static func url(scheme: String, id: UUID) -> URL {
        var parts = URLComponents()
        parts.scheme = scheme
        parts.host = linkHost
        parts.queryItems = [URLQueryItem(name: "id", value: id.uuidString)]
        return parts.url ?? URL(string: "\(scheme)://\(linkHost)")!
    }

    /// The entry id in a link either app opened, or nil for any other link.
    static func id(in url: URL) -> UUID? {
        guard url.host() == linkHost,
              let value = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "id" })?.value
        else { return nil }
        return UUID(uuidString: value)
    }
}

/// One of Wind Run's saved workouts as PowerJack's cardio picker lists it. Wind Run keeps the list current.
nonisolated struct WindRunWorkout: Codable, Hashable, Identifiable, Sendable {
    var id: UUID
    var name: String
    /// An SF Symbol or emoji, as Wind Run shows it, or nil.
    var icon: String?
}

/// The entries and Wind Run's workouts, kept as files in the App Group both iPhone apps share. Works with no
/// network and no iCloud. Every read and write is coordinated, since both apps can be open at once.
nonisolated struct PowerJackRunStore: Sendable {
    static let appGroup = "group.com.stanleycloud.shared"

    /// The folder that holds `Entries/` and the workouts file.
    let folder: URL

    init(folder: URL) {
        self.folder = folder
    }

    /// The shared App Group's store, or nil when this app has no App Group (such as on the watch).
    static var shared: PowerJackRunStore? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup)
            .map { PowerJackRunStore(folder: $0.appendingPathComponent("PowerJackRun", isDirectory: true)) }
    }

    private var entriesFolder: URL { folder.appendingPathComponent("Entries", isDirectory: true) }
    private var workoutsFile: URL { folder.appendingPathComponent("WindRunWorkouts.json") }

    private func url(for id: UUID) -> URL {
        entriesFolder.appendingPathComponent("\(id.uuidString).json")
    }

    // MARK: Entries

    /// Every entry, oldest first. A file this version can't read is left alone.
    func entries() -> [PowerJackRun] {
        var result: [PowerJackRun] = []
        coordinate(reading: entriesFolder) { folder in
            let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
            result = files.filter { $0.pathExtension == "json" }.compactMap { file in
                (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(PowerJackRun.self, from: $0) }
            }
        }
        return result.sorted { $0.createdAt < $1.createdAt }
    }

    func entry(_ id: UUID) -> PowerJackRun? {
        var result: PowerJackRun?
        coordinate(reading: url(for: id)) { file in
            result = (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(PowerJackRun.self, from: $0) }
        }
        return result
    }

    /// Writes the entry, merged with the copy already there, and returns what was saved.
    @discardableResult
    func save(_ entry: PowerJackRun) -> PowerJackRun {
        var saved = entry
        coordinate(writing: url(for: entry.id)) { file in
            let existing = (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(PowerJackRun.self, from: $0) }
            saved = PowerJackRun.merged(existing, entry)
            guard saved != existing, let data = try? Self.encoder.encode(saved) else { return }
            try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? data.write(to: file, options: .atomic)
        }
        return saved
    }

    func remove(_ id: UUID) {
        coordinate(writing: url(for: id), options: .forDeleting) { file in
            try? FileManager.default.removeItem(at: file)
        }
    }

    /// Drops waiting entries older than the limit, and done or skipped ones finished longer ago than that.
    func removeStale(now: Date = .now) {
        for entry in entries() where entry.isStale(now: now) || entry.isPastKeeping(now: now) {
            remove(entry.id)
        }
    }

    // MARK: Wind Run's workouts

    func windRunWorkouts() -> [WindRunWorkout] {
        var result: [WindRunWorkout] = []
        coordinate(reading: workoutsFile) { file in
            result = (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode([WindRunWorkout].self, from: $0) } ?? []
        }
        return result
    }

    func saveWindRunWorkouts(_ workouts: [WindRunWorkout]) {
        guard workouts != windRunWorkouts(), let data = try? Self.encoder.encode(workouts) else { return }
        coordinate(writing: workoutsFile) { file in
            try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? data.write(to: file, options: .atomic)
        }
    }

    // MARK: Coordination

    private static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return encoder
    }()

    private func coordinate(reading url: URL, _ body: (URL) -> Void) {
        var error: NSError?
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &error, byAccessor: body)
    }

    private func coordinate(writing url: URL, options: NSFileCoordinator.WritingOptions = [], _ body: (URL) -> Void) {
        var error: NSError?
        NSFileCoordinator().coordinate(writingItemAt: url, options: options, error: &error, byAccessor: body)
    }
}
