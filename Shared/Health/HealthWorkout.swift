//
//  HealthWorkout.swift
//  Wind Run
//

import CoreLocation
import Foundation

/// What a finished run looks like to Apple Health: when it ran, when it paused,
/// how far it went in short stretches, and the route.
///
/// Plain values with no HealthKit types, so the conversion can be tested on its own.
struct HealthWorkout {
    /// Distance covered over a short stretch of running.
    struct DistanceSegment: Equatable {
        let start: Date
        let end: Date
        let meters: Double
    }

    /// Distance goes to Health in stretches of about this long, so Health can work out splits.
    static let segmentLength: TimeInterval = 10

    let start: Date
    let end: Date
    let sport: WorkoutSport
    let pauses: [DateInterval]
    let distance: [DistanceSegment]
    let route: [CLLocation]
    /// The run's calories, in kilocalories, or nil when it has none (no weight was given).
    let activeCalories: Double?
    /// The time zone the run started in, for Health's time zone metadata. Nil for a run recorded before it was kept.
    let timeZone: TimeZone?

    /// Nil unless the run is complete.
    init?(_ run: Run) {
        guard run.status == .complete, let end = run.endDate else { return nil }
        let start = run.startDate
        let pauses = run.pauses.map { pause in
            DateInterval(start: pause.startDate, end: max(pause.startDate, pause.endDate ?? end))
        }
        // A first fix can be cached from before the start; Health wants everything inside the workout.
        let route = run.route.filter { $0.timestamp >= start && $0.timestamp <= end }

        self.sport = run.sport
        self.start = start
        self.end = end
        self.pauses = pauses
        self.route = route.map(\.location)
        self.activeCalories = run.activeCalories.flatMap { $0 > 0 ? $0 : nil }
        self.timeZone = run.recordedTimeZone
        if run.sport.usesGPS {
            let segments = Self.segments(
                route: route.map { ($0.timestamp, $0.location) },
                pauses: pauses,
                totalMeters: run.distanceMeters
            )
            // A bike sensor measures a ride GPS never found, so its distance is spread over the riding time.
            self.distance = segments.isEmpty && run.usesWheelDistance
                ? Self.stepSegments([], start: start, end: end, pauses: pauses, totalMeters: run.distanceMeters)
                : segments
        } else {
            self.distance = Self.stepSegments(run.stepCounts, start: start, end: end, pauses: pauses, totalMeters: run.distanceMeters)
        }
    }

    /// A treadmill run's distance for Health, which has no route: the stretches its steps were counted over,
    /// scaled to add up to `totalMeters`. Without them, the running between pauses, spread evenly by time.
    static func stepSegments(_ steps: [StepCountSample], start: Date, end: Date, pauses: [DateInterval], totalMeters: Double) -> [DistanceSegment] {
        guard totalMeters > 0, end > start else { return [] }
        let stretches = steps.filter { ($0.meters ?? 0) > 0 && $0.end > $0.start && $0.start >= start && $0.end <= end }
        let measured = stretches.reduce(0) { $0 + ($1.meters ?? 0) }
        if measured > 0 {
            let scale = totalMeters / measured
            return stretches.map { DistanceSegment(start: $0.start, end: $0.end, meters: ($0.meters ?? 0) * scale) }
        }
        // The running stretches: start to end with the pauses cut out.
        var running: [DateInterval] = []
        var cursor = start
        for pause in pauses.sorted(by: { $0.start < $1.start }) where pause.end > cursor {
            if pause.start > cursor { running.append(DateInterval(start: cursor, end: min(pause.start, end))) }
            cursor = max(cursor, pause.end)
        }
        if end > cursor { running.append(DateInterval(start: cursor, end: end)) }
        let seconds = running.reduce(0) { $0 + $1.duration }
        guard seconds > 0 else { return [] }
        return running.filter { $0.duration > 0 }.map {
            DistanceSegment(start: $0.start, end: $0.end, meters: totalMeters * $0.duration / seconds)
        }
    }

    /// Splits the route into short stretches of running, leaving out anything recorded while paused.
    /// The stretches are scaled to add up to `totalMeters`, so Health shows the same distance as the app.
    static func segments(
        route: [(timestamp: Date, location: CLLocation)],
        pauses: [DateInterval],
        totalMeters: Double
    ) -> [DistanceSegment] {
        var segments: [DistanceSegment] = []
        var current: (start: Date, end: Date, meters: Double)?

        func close() {
            if let current, current.meters > 0 {
                segments.append(DistanceSegment(start: current.start, end: current.end, meters: current.meters))
            }
            current = nil
        }

        for (previous, next) in zip(route, route.dropFirst()) {
            // Matches `Run.record`: a fix that arrives while paused adds no distance.
            let isPaused = pauses.contains { $0.start <= next.timestamp && next.timestamp < $0.end }
            guard !isPaused else {
                close()
                continue
            }
            let meters = next.location.distance(from: previous.location)
            if var stretch = current {
                stretch.end = next.timestamp
                stretch.meters += meters
                current = stretch
            } else {
                // The first fix after a resume was taken while paused; start the stretch at the resume instead.
                let resume = pauses.first { $0.start <= previous.timestamp && previous.timestamp < $0.end }?.end
                current = (resume ?? previous.timestamp, next.timestamp, meters)
            }
            if let stretch = current, stretch.end.timeIntervalSince(stretch.start) >= segmentLength {
                close()
            }
        }
        close()

        let measured = segments.reduce(0) { $0 + $1.meters }
        guard measured > 0, totalMeters > 0 else { return [] }
        let scale = totalMeters / measured
        return segments.map { DistanceSegment(start: $0.start, end: $0.end, meters: $0.meters * scale) }
    }
}

extension HealthWorkout {
    /// The run's calories spread over its distance segments in proportion to the ground each covered, so
    /// Health sees them where the running was. Empty without calories or segments.
    var energySegments: [(start: Date, end: Date, kilocalories: Double)] {
        guard let activeCalories else { return [] }
        let meters = distance.reduce(0) { $0 + $1.meters }
        guard meters > 0 else { return [] }
        return distance.map { segment in
            (segment.start, segment.end, activeCalories * segment.meters / meters)
        }
    }
}

