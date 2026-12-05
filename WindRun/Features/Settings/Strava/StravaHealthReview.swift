import HealthKit
import SwiftUI

/// A read-only check for one activity. The sheet owns the results for its lifetime.
struct StravaHealthReview: View {
    let activity: StravaActivity
    @Environment(\.dismiss) private var dismiss
    @AppStorage(DistanceUnit.storageKey) private var unit = DistanceUnit.kilometers
    @State private var workouts: [HKWorkout] = []
    @State private var heart: [HeartSummary] = []
    @State private var workoutMessage: String?
    @State private var heartMessage: String?
    @State private var errorMessage: String?
    @State private var loading = true

    private struct HeartSummary: Identifiable {
        let id: String
        let source: String
        let count: Int
        let low: Double
        let high: Double
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text(activity.name)
                    Text(activity.start.formatted(date: .abbreviated, time: .shortened))
                    Text("\(RunFormat.distance(activity.meters, unit: unit)) · \(RunFormat.duration(activity.elapsed)) elapsed")
                } header: { Text("Strava activity") }
                if loading {
                    ProgressView("Checking Apple Health…")
                } else if let errorMessage {
                    Text(errorMessage)
                } else {
                    Section("Possible workout matches") {
                        if let workoutMessage { Text(workoutMessage) }
                        ForEach(workouts, id: \.uuid) { workout in
                            VStack(alignment: .leading) {
                                Text(workout.sourceRevision.source.name).font(.headline)
                                Text(workout.startDate.formatted(date: .abbreviated, time: .shortened))
                                let seconds = workout.endDate.timeIntervalSince(workout.startDate)
                                let meters = workout.statistics(for: activity.sport.healthDistanceType)?.sumQuantity()?.doubleValue(for: .meter())
                                Text([meters.map { RunFormat.distance($0, unit: unit) }, RunFormat.duration(seconds) + " elapsed"]
                                    .compactMap { $0 }.joined(separator: " · "))
                            }
                        }
                    }
                    Section {
                        if let heartMessage { Text(heartMessage) }
                        ForEach(heart) { summary in
                            VStack(alignment: .leading) {
                                Text(summary.source).font(.headline)
                                Text("Samples: \(summary.count) · \(RunFormat.heartRate(summary.low, withUnit: false))–\(RunFormat.heartRate(summary.high))")
                            }
                        }
                    } header: { Text("Heart rate during the Strava activity") }
                    footer: { Text("These readings fall within the activity’s time window. Health access is managed in Settings. This check only previews what Wind Run can read.") }
                }
            }
            .navigationTitle("Apple Health")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
            .task { await check() }
        }
    }

    /// Allows recorder start/stop drift while excluding workouts that only touch at one end.
    static func matches(_ workout: DateInterval, activity: DateInterval) -> Bool {
        let overlap = min(workout.end, activity.end).timeIntervalSince(max(workout.start, activity.start))
        return overlap > 0 && abs(workout.start.timeIntervalSince(activity.start)) <= 600
            && overlap >= min(workout.duration, activity.duration) / 2
    }

    private func check() async {
        defer { loading = false }
        guard HKHealthStore.isHealthDataAvailable() else {
            errorMessage = "Apple Health is unavailable on this device."
            return
        }
        let store = HKHealthStore()
        let heartType = HKQuantityType(.heartRate)
        do {
            try await store.requestAuthorization(toShare: [], read: [HKObjectType.workoutType(), heartType])
        } catch {
            errorMessage = "Couldn’t request access to Apple Health."
            return
        }
        let window = DateInterval(start: activity.start, duration: activity.elapsed)
        let time = HKQuery.predicateForSamples(withStart: window.start, end: window.end)
        var sports = [HKQuery.predicateForWorkouts(with: activity.sport.healthConfiguration.activityType)]
        if activity.sport == .hiking { sports.append(HKQuery.predicateForWorkouts(with: .walking)) }
        let predicate = NSCompoundPredicate(andPredicateWithSubpredicates: [time, NSCompoundPredicate(orPredicateWithSubpredicates: sports)])
        do {
            let query = HKSampleQueryDescriptor(predicates: [.workout(predicate)], sortDescriptors: [SortDescriptor(\.startDate)])
            workouts = try await query.result(for: store).filter {
                Self.matches(DateInterval(start: $0.startDate, end: $0.endDate), activity: window)
            }
            if workouts.isEmpty { workoutMessage = "No matching workouts visible to Wind Run." }
        } catch { workoutMessage = "Couldn’t read workouts from Apple Health." }
        guard !Task.isCancelled else { return }
        do {
            let within = HKQuery.predicateForSamples(withStart: window.start, end: window.end, options: [.strictStartDate, .strictEndDate])
            let query = HKSampleQueryDescriptor(predicates: [.quantitySample(type: heartType, predicate: within)], sortDescriptors: [])
            let samples = try await query.result(for: store)
            let bpm = HKUnit.count().unitDivided(by: .minute())
            heart = Dictionary(grouping: samples, by: { $0.sourceRevision.source.bundleIdentifier }).compactMap { key, group in
                let values = group.map { $0.quantity.doubleValue(for: bpm) }.filter { $0.isFinite && $0 > 0 }
                guard let first = group.first, let low = values.min(), let high = values.max() else { return nil }
                return HeartSummary(id: key, source: first.sourceRevision.source.name, count: values.count, low: low, high: high)
            }.sorted { $0.source < $1.source }
            if heart.isEmpty { heartMessage = "No heart-rate samples visible to Wind Run during this activity." }
        } catch { heartMessage = "Couldn’t read heart rate from Apple Health." }
    }
}
