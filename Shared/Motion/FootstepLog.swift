//
//  FootstepLog.swift
//  Wind Run
//

import Foundation

/// Turns the pedometer's running total into step counts over stretches of the run, in the same form the
/// workout session's step counts take, so the coach reads either the same way.
///
/// Steps taken while the run is paused are left out. Stretches are joined up to `bucket` long, so a long
/// run's counts stay small enough to sync.
struct FootstepLog {
    /// Joined stretches are at most this long. Well under the minute the coach's cadence check needs.
    static let bucket: TimeInterval = 15
    /// A gap between updates longer than this was a stop: the new steps are put at its end.
    static let longestGap: TimeInterval = 10

    private(set) var samples: [StepCountSample] = []
    /// Steps counted while the run was going.
    private(set) var total: Double = 0
    /// The pedometer's meters for the steps counted while the run was going: a treadmill run's distance.
    private(set) var meters: Double = 0
    private var last: (date: Date, steps: Double, meters: Double)

    init(start: Date) {
        last = (start, 0, 0)
    }

    /// Takes the pedometer's totals since the run started, and its steps a minute when it knows them.
    /// Returns whether any new steps were taken.
    @discardableResult
    mutating func record(totalSteps: Double, totalMeters: Double? = nil, cadence: Double?, at date: Date, counts: Bool) -> Bool {
        guard date > last.date else { return false }
        let count = totalSteps - last.steps
        let lastMeters = last.meters
        let newMeters = totalMeters.flatMap { $0.isFinite ? max(lastMeters, $0) : nil } ?? lastMeters
        // Steps and meters both come from the pedometer's own totals, so a stretch while paused is
        // stepped over by both and never counts.
        let added = newMeters - lastMeters
        defer { last = (date, max(last.steps, totalSteps), newMeters) }
        guard count > 0 else {
            if counts, added > 0 { meters += added }
            return false
        }
        guard counts else { return true }
        meters += added

        var start = last.date
        if date.timeIntervalSince(start) > Self.longestGap {
            // Pedometer updates stop when the runner does, so this stretch was mostly standing.
            let walking = cadence.flatMap { $0 > 0 ? count / $0 * 60 : nil } ?? Self.longestGap
            start = max(start, date.addingTimeInterval(-min(walking, Self.longestGap)))
        }
        let sampleMeters: Double? = totalMeters == nil ? nil : added
        if var previous = samples.last, previous.end == start, date.timeIntervalSince(previous.start) <= Self.bucket {
            previous.end = date
            previous.count += count
            if let sampleMeters { previous.meters = (previous.meters ?? 0) + sampleMeters }
            samples[samples.count - 1] = previous
        } else {
            samples.append(StepCountSample(start: start, end: date, count: count, meters: sampleMeters))
        }
        total += count
        return true
    }
}
