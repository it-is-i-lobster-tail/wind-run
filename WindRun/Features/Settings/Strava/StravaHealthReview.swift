import CoreLocation
import HealthKit
import SwiftUI

struct StravaHealthSupplement {
    var samples = StravaRecording()
    var notes: [String] = []

    func filling(_ original: StravaRecording) -> StravaRecording {
        var result = original
        if result.route.isEmpty { result.route = samples.route }
        if result.heart.isEmpty { result.heart = samples.heart }
        return result
    }

    var summary: String {
        var lines: [String] = []
        if !samples.route.isEmpty { lines.append("GPS route · \(samples.route.count) points") }
        if !samples.heart.isEmpty { lines.append("Heart rate · \(samples.heart.count) readings") }
        return (lines + notes).joined(separator: "\n")
    }
}

enum StravaHealthReview {
    static func matches(_ workout: DateInterval, activity: DateInterval) -> Bool {
        let overlap = min(workout.end, activity.end).timeIntervalSince(max(workout.start, activity.start))
        return overlap > 0 && abs(workout.start.timeIntervalSince(activity.start)) <= 600
            && overlap >= max(workout.duration, activity.duration) * 0.7
    }

    static func check(_ activity: StravaActivity, missingRoute: Bool, missingHeart: Bool) async throws -> StravaHealthSupplement {
        var result = StravaHealthSupplement()
        guard missingRoute || missingHeart else {
            result.notes = ["Strava already includes GPS and heart rate."]
            return result
        }
        guard HKHealthStore.isHealthDataAvailable() else {
            result.notes = ["Apple Health is unavailable on this device."]
            return result
        }
        let store = HKHealthStore()
        let heartType = HKQuantityType(.heartRate)
        var types: Set<HKObjectType> = [HKObjectType.workoutType()]
        if missingRoute { types.insert(HKSeriesType.workoutRoute()) }
        if missingHeart { types.insert(heartType) }
        try await store.requestAuthorization(toShare: [], read: types)
        let window = DateInterval(start: activity.start, duration: activity.elapsed)
        let time = HKQuery.predicateForSamples(withStart: window.start, end: window.end)
        var sports = [HKQuery.predicateForWorkouts(with: activity.sport.healthConfiguration.activityType)]
        if activity.sport == .hiking { sports.append(HKQuery.predicateForWorkouts(with: .walking)) }
        let predicate = NSCompoundPredicate(andPredicateWithSubpredicates: [time, NSCompoundPredicate(orPredicateWithSubpredicates: sports)])
        let query = HKSampleQueryDescriptor(predicates: [.workout(predicate)], sortDescriptors: [SortDescriptor(\.startDate)])
        let workouts = try await query.result(for: store).filter {
            matches(DateInterval(start: $0.startDate, end: $0.endDate), activity: window)
        }
        guard workouts.count <= 1 else {
            result.notes = ["Multiple Health workouts match. No Health data will be added."]
            return result
        }
        let workout = workouts.first
        if let workout {
            result.notes.append("Workout from \(workout.sourceRevision.source.name)")
        } else {
            result.notes.append("No matching Health workout visible.")
        }
        if missingRoute, let workout {
            do {
                let query = HKSampleQueryDescriptor(predicates: [.workoutRoute(HKQuery.predicateForObjects(from: workout))], sortDescriptors: [SortDescriptor(\.startDate)])
                let routes = try await query.result(for: store)
                var points: [RouteReading] = []
                for route in routes {
                    for try await fix in HKWorkoutRouteQueryDescriptor(route).results(for: store) {
                        guard window.contains(fix.timestamp), CLLocationCoordinate2DIsValid(fix.coordinate) else { continue }
                        points.append(RouteReading(timestamp: fix.timestamp, latitude: fix.coordinate.latitude, longitude: fix.coordinate.longitude,
                                                   altitude: fix.altitude, horizontalAccuracy: fix.horizontalAccuracy, verticalAccuracy: fix.verticalAccuracy,
                                                   speed: fix.speed, course: fix.course, speedAccuracy: fix.speedAccuracy))
                    }
                }
                if points.count >= 2 { result.samples.route = points }
                else { result.notes.append("No GPS route available.") }
            } catch { result.notes.append("Couldn’t read the Health route.") }
        }
        if missingHeart {
            do {
                let within = HKQuery.predicateForSamples(withStart: window.start, end: window.end, options: [.strictStartDate, .strictEndDate])
                func readings(_ filter: NSPredicate) async throws -> [HKQuantitySample] {
                    let q = HKSampleQueryDescriptor(predicates: [.quantitySample(type: heartType, predicate: filter)], sortDescriptors: [SortDescriptor(\.startDate)])
                    return try await q.result(for: store)
                }
                var heart: [HKQuantitySample] = []
                if let workout {
                    heart = try await readings(NSCompoundPredicate(andPredicateWithSubpredicates: [within, HKQuery.predicateForObjects(from: workout)]))
                }
                let linked = !heart.isEmpty
                if !linked { heart = try await readings(within) }
                let sources = Set(heart.map { $0.sourceRevision.source.bundleIdentifier })
                if sources.count > 1 {
                    result.notes.append("Multiple heart-rate sources overlap. Heart rate will be skipped.")
                } else {
                    let unit = HKUnit.count().unitDivided(by: .minute())
                    result.samples.heart = heart.compactMap { sample in
                        let value = sample.quantity.doubleValue(for: unit)
                        return value.isFinite && value > 0 ? (sample.startDate, value) : nil
                    }
                    if let first = heart.first, !result.samples.heart.isEmpty {
                        let basis = linked ? "workout readings" : "time-window match"
                        result.notes.append("\(first.sourceRevision.source.name) · \(basis)")
                    } else { result.notes.append("No heart-rate readings visible during this activity.") }
                }
            } catch { result.notes.append("Couldn’t read heart rate from Health.") }
        }
        return result
    }
}

struct StravaHealthToggle: View {
    @Binding var enabled: Bool
    let status: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Toggle("Fill gaps from Apple Health", isOn: $enabled)
            Text(status ?? (enabled ? "Checking Apple Health…" : "Look for missing GPS and heart-rate readings."))
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}
