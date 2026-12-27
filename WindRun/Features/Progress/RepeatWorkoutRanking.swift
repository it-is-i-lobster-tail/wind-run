import CryptoKit
import Foundation
import SwiftData

extension ProgressGroup {
    /// Independent of display units and workout renames.
    var comparisonKey: String {
        return switch self {
        case .free: "free"
        case .cycling: "cycling"
        case .hiking: "hiking"
        case .treadmill: "treadmill"
        case .indoorCycling: "indoorcycling"
        case .goal(.distance(let meters)): "distance-\(meters)"
        case .goal(.time(let seconds)): "time-\(seconds)"
        case .plan(let plan): Self.planKey(plan)
        }
    }

    private static func planKey(_ plan: IntervalPlan) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let id = (try? encoder.encode(plan.persistentModelID))?.base64EncodedString()
        return "plan-\(id ?? String(plan.createdDateValue.timeIntervalSinceReferenceDate))"
    }
}

nonisolated struct ComparisonVisit: Codable, Sendable {
    let key: String
    let date: Date

    private static let dailyWeights = [1.0, 0.5, 0.125]

    // Shift a 20-day half-life curve so it reaches zero on day 60.
    private static let ageWeights = (0..<60).map { age in
        (pow(0.5, Double(age) / 20) - 0.125) / 0.875
    }

    static func recent(in data: Data, now: Date, calendar: Calendar = .current) -> [Self] {
        let cutoff = calendar.date(byAdding: .day, value: -59, to: calendar.startOfDay(for: now))!
        let visits = (try? JSONDecoder().decode([Self].self, from: data)) ?? []
        return visits.filter { $0.date >= cutoff && $0.date <= now }
    }

    static func recording(_ key: String, in data: Data, now: Date, calendar: Calendar = .current) -> Data? {
        var visits = recent(in: data, now: now, calendar: calendar)
        let today = calendar.startOfDay(for: now)
        guard visits.lazy.filter({ $0.key == key && $0.date >= today }).prefix(dailyWeights.count).count < dailyWeights.count
        else { return nil }
        visits.append(Self(key: key, date: now))
        return try? JSONEncoder().encode(visits)
    }

    static func totals(_ visits: [Self], now: Date, calendar: Calendar) -> [String: Double] {
        let today = calendar.startOfDay(for: now)
        var totals: [String: Double] = [:]
        let days = Dictionary(grouping: visits.filter { $0.date <= now }) { calendar.startOfDay(for: $0.date) }
        for (day, taps) in days {
            let age = calendar.dateComponents([.day], from: day, to: today).day!
            guard ageWeights.indices.contains(age) else { continue }
            var counts: [String: Int] = [:]
            for tap in taps {
                let count = counts[tap.key, default: 0]
                guard dailyWeights.indices.contains(count) else { continue }
                totals[tap.key, default: 0] += dailyWeights[count] * ageWeights[age]
                counts[tap.key] = count + 1
            }
        }
        return totals
    }
}

nonisolated struct RepeatWorkoutRanking: Equatable, Codable, Sendable {
    struct Workout: Codable, Equatable {
        let name: String
        let sport: WorkoutSport
        let dates: [Date]
    }

    struct Session: Codable, Equatable {
        let sport: WorkoutSport
        let date: Date
    }

    let workouts: [String: Workout]
    let completions: [Session]
    var visitData: Data
    let locale: String

    @MainActor
    init(groups: [ProgressGroup: [Run]], completed: [Run], unit: DistanceUnit, visitData: Data) {
        var workouts: [String: Workout] = [:]
        for (group, runs) in groups where runs.count >= 2 {
            workouts[group.comparisonKey] = Workout(name: group.title(unit), sport: group.sport,
                                                     dates: runs.map { $0.endDate ?? $0.startDate })
        }
        self.workouts = workouts
        self.completions = completed.map { Session(sport: $0.sport, date: $0.endDate ?? $0.startDate) }
        self.visitData = visitData
        self.locale = Locale.current.identifier
    }

    func ranked(now: Date, calendar: Calendar) -> [String] {
        let visits = ComparisonVisit.recent(in: visitData, now: now, calendar: calendar)
        let today = calendar.startOfDay(for: now)
        let workoutCutoff = calendar.date(byAdding: .day, value: -90, to: today)!
        let sportCutoff = calendar.date(byAdding: .day, value: -180, to: today)!
        var sportCounts: [WorkoutSport: Int] = [:]
        for run in completions {
            let date = run.date
            if date >= sportCutoff && date <= now { sportCounts[run.sport, default: 0] += 1 }
        }
        let clicks = ComparisonVisit.totals(visits, now: now, calendar: calendar)
        let signals = workouts.map { key, workout in
            var latest: Date?
            var count = 0
            for date in workout.dates {
                guard date <= now else { continue }
                latest = max(latest ?? date, date)
                if date >= workoutCutoff { count += 1 }
            }
            let age = latest.flatMap { calendar.dateComponents([.day], from: calendar.startOfDay(for: $0), to: today).day }
            return (key: key, workout: workout, recency: max(0, 30 - (age ?? 30)), count: count, clicks: clicks[key] ?? 0)
        }
        let maxClicks = max(1, signals.map(\.clicks).max() ?? 0)
        let maxCount = max(1, signals.map(\.count).max() ?? 0)
        let maxSport = max(1, sportCounts.values.max() ?? 0)
        let ranked = signals.map { signal in
            let interest = 40 * signal.clicks / maxClicks
            let frequency = 20 * Double(signal.count) / Double(maxCount)
            let sport = 10 * Double(sportCounts[signal.workout.sport, default: 0]) / Double(maxSport)
            return (key: signal.key, score: Double(signal.recency) + interest + frequency + sport, name: signal.workout.name)
        }
        return ranked.sorted {
            if abs($0.score - $1.score) > 1e-10 { return $0.score > $1.score }
            let order = $0.name.localizedStandardCompare($1.name)
            return order == .orderedSame ? $0.key < $1.key : order == .orderedAscending
        }.map(\.key)
    }
}

nonisolated struct SavedWorkoutOrder: Codable, Sendable {
    let keys: [String]
    let updated: Date
    let signature: Data
    let timeZone: String

    func isFresh(signature: Data, now: Date, calendar: Calendar) -> Bool {
        self.signature == signature && timeZone == calendar.timeZone.identifier &&
        now >= updated && now.timeIntervalSince(updated) < 86_400 && calendar.isDate(updated, inSameDayAs: now)
    }

    static func refresh(_ input: RepeatWorkoutRanking, previous: Self?, now: Date, calendar: Calendar) -> Self? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        guard let bytes = try? encoder.encode(input), !Task.isCancelled else { return nil }
        let signature = Data(SHA256.hash(data: bytes))
        if previous?.isFresh(signature: signature, now: now, calendar: calendar) == true { return nil }
        return Self(keys: input.ranked(now: now, calendar: calendar), updated: now,
                    signature: signature, timeZone: calendar.timeZone.identifier)
    }

    @MainActor
    static func visible(_ keys: [String], groups: [ProgressGroup: [Run]], unit: DistanceUnit) -> [ProgressGroup] {
        var eligible: [String: ProgressGroup] = [:]
        for (group, runs) in groups where runs.count >= 2 { eligible[group.comparisonKey] = group }
        let saved = keys.compactMap { eligible.removeValue(forKey: $0) }
        let additions = eligible.sorted {
            let order = $0.value.title(unit).localizedStandardCompare($1.value.title(unit))
            return order == .orderedSame ? $0.key < $1.key : order == .orderedAscending
        }
        return saved + additions.map(\.value)
    }
}

@MainActor
final class WorkoutOrderCache {
    static let shared = WorkoutOrderCache()
    private let defaults: UserDefaults
    private let storageKey = "workoutTrends.savedOrder.v1"
    private var pending: Task<Void, Never>?
    private(set) var saved: SavedWorkoutOrder?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: storageKey) {
            saved = try? JSONDecoder().decode(SavedWorkoutOrder.self, from: data)
        }
    }

    @discardableResult
    func refresh(_ input: RepeatWorkoutRanking) -> Task<Void, Never> {
        pending?.cancel()
        let previous = saved
        let now = Date.now
        let calendar = Calendar.current
        let worker = Task.detached(priority: .utility) {
            SavedWorkoutOrder.refresh(input, previous: previous, now: now, calendar: calendar)
        }
        let update = Task {
            let result = await withTaskCancellationHandler {
                await worker.value
            } onCancel: {
                worker.cancel()
            }
            guard !Task.isCancelled, let result, let data = try? JSONEncoder().encode(result) else { return }
            saved = result
            defaults.set(data, forKey: storageKey)
        }
        pending = update
        return update
    }
}
