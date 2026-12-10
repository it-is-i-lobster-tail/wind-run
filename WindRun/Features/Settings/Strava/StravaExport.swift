import Foundation
import ZIPFoundation

nonisolated struct StravaActivity: Identifiable, Sendable {
    let id: UUID
    let name: String
    let start: Date
    let sport: WorkoutSport
    let meters: Double
    let elapsed: TimeInterval
    let moving: TimeInterval?
    let climb: Double?
    let calories: Double?
    let file: String?
    let notes: String
}

nonisolated enum StravaError: LocalizedError {
    case manifest, track

    var errorDescription: String? {
        switch self {
        case .manifest: "Choose a Strava account export ZIP containing activities.csv with English column names."
        case .track: "The activity recording could not be read."
        }
    }
}

/// Keeps one index of the archive. Only the manifest and selected activity recordings are read.
actor StravaExport {
    /// The largest `activities.csv` read. Years of daily activities with long descriptions come to a few
    /// megabytes; anything near this is not a Strava export, and reading it could run the iPhone out of memory.
    nonisolated static let manifestByteLimit = 32 * 1024 * 1024
    /// The most activity rows read, past the header. Many times what one person logs in a lifetime.
    nonisolated static let rowLimit = 100_000

    nonisolated let activities: [StravaActivity]
    nonisolated let skipped: Int
    private let archive: Archive?
    private let entries: [String: Entry]
    private let root: String
    private let url: URL
    private let scoped: Bool

    init(url: URL) throws {
        self.url = url
        scoped = url.startAccessingSecurityScopedResource()
        let manifest: Data
        do {
            if url.pathExtension.lowercased() == "csv" {
                archive = nil
                entries = [:]
                root = ""
                guard let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize,
                      size <= Self.manifestByteLimit else { throw StravaError.manifest }
                manifest = try Data(contentsOf: url, options: .mappedIfSafe)
            } else {
                let zip = try Archive(url: url, accessMode: .read)
                archive = zip
                let files = zip.filter { $0.type == .file && !$0.path.hasPrefix("__MACOSX/") }
                guard let entry = files.first(where: { ($0.path as NSString).lastPathComponent == "activities.csv" }) else {
                    throw StravaError.manifest
                }
                root = String(entry.path.dropLast("activities.csv".count))
                entries = Dictionary(files.map { ($0.path, $0) }, uniquingKeysWith: { first, _ in first })
                guard entry.uncompressedSize <= Self.manifestByteLimit else { throw StravaError.manifest }
                manifest = try Self.read(entry, from: zip, limit: Self.manifestByteLimit)
            }
            (activities, skipped) = try Self.parse(manifest)
        } catch {
            if scoped { url.stopAccessingSecurityScopedResource() }
            throw error
        }
    }

    deinit {
        if scoped { url.stopAccessingSecurityScopedResource() }
    }

    private static func read(_ entry: Entry, from zip: Archive, limit: Int = 128 * 1024 * 1024) throws -> Data {
        guard entry.uncompressedSize <= limit else { throw StravaError.track }
        var data = Data()
        let checksum = try zip.extract(entry) { chunk in
            guard chunk.count <= limit - data.count else { throw StravaError.track }
            data.append(chunk)
        }
        guard checksum == entry.checksum else { throw StravaError.track }
        return data
    }

    func recording(for activity: StravaActivity) throws -> StravaRecording {
        guard let file = activity.file else { return StravaRecording() }
        guard let archive, let entry = entries[root + file] else { throw StravaError.track }
        return try StravaRecording.decode(Self.read(entry, from: archive), filename: file)
    }

    nonisolated static func parse(_ data: Data) throws -> ([StravaActivity], Int) {
        guard data.count <= manifestByteLimit, let text = String(data: data, encoding: .utf8) else { throw StravaError.manifest }
        let rows = try csv(text)
        guard let header = rows.first else { throw StravaError.manifest }
        let columns = Dictionary(grouping: header.indices, by: { header[$0] })
        guard ["Activity ID", "Activity Name", "Activity Date", "Activity Type", "Elapsed Time", "Distance"]
            .allSatisfy({ columns[$0] != nil }) else { throw StravaError.manifest }
        let dates = DateFormatter()
        dates.locale = Locale(identifier: "en_US_POSIX")
        dates.timeZone = TimeZone(secondsFromGMT: 0)
        dates.dateFormat = "MMM d, yyyy, h:mm:ss a"
        var result: [StravaActivity] = []
        var skipped = 0
        for row in rows.dropFirst() {
            func field(_ key: String, last: Bool = false) -> String {
                guard let indices = columns[key], let i = last ? indices.last : indices.first, i < row.count else { return "" }
                return row[i]
            }
            func number(_ value: String) -> Double? {
                guard let n = Double(value), n.isFinite, n >= 0 else { return nil }
                return n
            }
            let sport: WorkoutSport?
            switch field("Activity Type").lowercased().replacingOccurrences(of: " ", with: "") {
            case "run", "trailrun": sport = .running
            case "virtualrun", "treadmill": sport = .treadmill
            case "ride", "virtualride", "ebikeride", "mountainbikeride", "gravelride", "emountainbikeride", "handcycle", "velomobile": sport = .cycling
            case "hike", "walk": sport = .hiking
            default: sport = nil
            }
            // The display column is km. The second Distance column is the unrounded distance in meters.
            let precise = (columns["Distance"]?.count ?? 0) > 1 ? number(field("Distance", last: true)) : nil
            let km = number(field("Distance").replacingOccurrences(of: ",", with: "."))
            guard let sport, let rawID = UInt64(field("Activity ID")),
                  let start = dates.date(from: field("Activity Date")) ?? (try? Date.ISO8601FormatStyle().parse(field("Activity Date"))),
                  let elapsed = number(field("Elapsed Time")), elapsed > 0, elapsed < 366 * 86400,
                  let meters = precise ?? km.map({ $0 * 1000 }), meters < 1_000_000_000 else {
                skipped += 1
                continue
            }
            // A stable namespace for Strava's 64-bit activity IDs makes repeat imports idempotent.
            let hex = String(format: "%016llx", rawID)
            let id = UUID(uuidString: "53747261-7661-4000-" + hex.prefix(4) + "-" + hex.suffix(12))!
            let file = field("Filename")
            result.append(StravaActivity(id: id, name: field("Activity Name"), start: start, sport: sport,
                                         meters: meters, elapsed: elapsed, moving: number(field("Moving Time")).flatMap { $0 <= elapsed ? $0 : nil },
                                         climb: number(field("Elevation Gain")), calories: number(field("Calories")),
                                         file: file.isEmpty ? nil : file, notes: field("Activity Description")))
        }
        return (result, skipped)
    }

    /// Strava descriptions may contain commas, doubled quotes, and embedded newlines.
    private nonisolated static func csv(_ text: String) throws -> [[String]] {
        var rows: [[String]] = []
        var row: [String] = []
        var value = ""
        var quoted = false
        var i = text.startIndex
        if text.first == "\u{feff}" { i = text.index(after: i) }
        while i < text.endIndex {
            let c = text[i]
            i = text.index(after: i)
            if c == "\"" {
                if quoted, i < text.endIndex, text[i] == "\"" {
                    value.append(c)
                    i = text.index(after: i)
                } else { quoted.toggle() }
            } else if !quoted && c == "," {
                row.append(value)
                value = ""
            } else if !quoted && c.isNewline {
                row.append(value)
                if row.count > 1 || !value.isEmpty { rows.append(row) }
                // The header plus `rowLimit` activities.
                guard rows.count <= rowLimit + 1 else { throw StravaError.manifest }
                row = []
                value = ""
            } else { value.append(c) }
        }
        guard !quoted else { throw StravaError.manifest }
        if !row.isEmpty || !value.isEmpty { rows.append(row + [value]) }
        guard rows.count <= rowLimit + 1 else { throw StravaError.manifest }
        return rows
    }
}
