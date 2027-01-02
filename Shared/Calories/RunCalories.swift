//
//  RunCalories.swift
//  Wind Run
//

import Foundation

extension Run {
    /// Calories worked out when the run finished, or nil when no weight was given then.
    var activeCalories: Double? { activeCaloriesValue }

    /// The run's calories for each kilogram of the runner, from its climb and pace. Nil without a route.
    var calorieEstimate: CalorieEstimate? {
        CalorieEstimator.estimate(energyLegs, sport: sport)
    }

    /// Works out the finished run's calories at the runner's weight and keeps them, so a later change of
    /// weight leaves this run as it was. Does nothing without a weight, as on the watch.
    func settleCalories(bodyMass: Double?) {
        guard status == .complete else { return }
        let legs = energyLegs
        let estimate = CalorieEstimator.estimate(legs, sport: sport)
        // Whether there was a weight and an estimate, never the weight or the calories themselves.
        Trace.log(.run, "Calories settled", ["hasWeight": bodyMass != nil, "hasEstimate": estimate != nil, "legs": legs.count])
        guard let bodyMass, let estimate else { return }
        activeCaloriesValue = estimate.kilocalories(bodyMass: bodyMass)
    }

    /// The stretches between fixes taken while running, each with its smoothed climb. Ground covered while
    /// paused is left out. Without a usable height, every stretch counts as flat.
    var energyLegs: [EnergyLeg] {
        if sport == .indoorCycling {
            // Counted by time, so a ride with no distance has calories too.
            let seconds = activeDuration()
            return seconds > 0 ? [EnergyLeg(meters: distanceMeters, seconds: seconds, climb: 0)] : []
        }
        guard sport.usesGPS else { return Self.treadmillEnergyLegs(steps: stepCounts, meters: distanceMeters, seconds: activeDuration()) }
        let fixes = activeRoute
        // The same fixes serve the heights, so the route is only walked once.
        return energyLegs(fixes: fixes, track: altitudeTrack(for: fixes))
    }

    /// The same, from fixes and heights already worked out, as the run summary has them. A ride only its bike
    /// sensor measured has no route, so it is one flat leg at its average speed.
    func energyLegs(fixes: [ActiveFix], track: AltitudeTrack?) -> [EnergyLeg] {
        let legs = Self.energyLegs(fixes: fixes, track: track)
        guard sport == .cycling, usesWheelDistance, !legs.contains(where: { $0.meters > 0 }) else { return legs }
        let seconds = activeDuration()
        return distanceMeters > 0 && seconds > 0 ? [EnergyLeg(meters: distanceMeters, seconds: seconds, climb: 0)] : []
    }

    /// A treadmill run has no route, so its legs are the stretches its steps were counted over, each with the
    /// pedometer's meters scaled to the run's distance, all flat. Without them, the whole run is one leg.
    static func treadmillEnergyLegs(steps: [StepCountSample], meters: Double, seconds: TimeInterval) -> [EnergyLeg] {
        guard meters > 0, seconds > 0 else { return [] }
        let stretches = steps.compactMap { sample -> (seconds: TimeInterval, meters: Double)? in
            guard let stepMeters = sample.meters, stepMeters > 0, sample.end > sample.start else { return nil }
            return (sample.end.timeIntervalSince(sample.start), stepMeters)
        }
        let measured = stretches.reduce(0) { $0 + $1.meters }
        guard measured > 0 else { return [EnergyLeg(meters: meters, seconds: seconds, climb: 0)] }
        let scale = meters / measured
        return stretches.map { EnergyLeg(meters: $0.meters * scale, seconds: $0.seconds, climb: 0) }
    }

    /// The stretches between `fixes`, each with its climb from `track`.
    static func energyLegs(fixes: [ActiveFix], track: AltitudeTrack?) -> [EnergyLeg] {
        guard fixes.count > 1 else { return [] }
        let heights = smoothedHeights(track, fixes: fixes)
        var legs: [EnergyLeg] = []
        for index in fixes.indices.dropFirst() where fixes[index].stretch == fixes[index - 1].stretch {
            let climb: Double
            if let to = heights[index], let from = heights[index - 1] {
                climb = to - from
            } else {
                climb = 0
            }
            legs.append(EnergyLeg(
                meters: fixes[index].meters - fixes[index - 1].meters,
                seconds: fixes[index].time - fixes[index - 1].time,
                climb: climb
            ))
        }
        return legs
    }

    /// Meters either side of a fix whose heights are averaged into its height. GPS height jumps by meters
    /// from fix to fix; the barometer's barely moves.
    nonisolated static func smoothingReach(for source: AltitudeSource) -> Double {
        switch source {
        case .barometer: 10
        case .gps: 50
        }
    }

    /// Each fix's height, averaged with the heights around it on the same stretch between pauses. A fix
    /// with no height near it takes one from the heights either side. Nil on a stretch with no heights.
    nonisolated static func smoothedHeights(_ track: AltitudeTrack?, fixes: [ActiveFix]) -> [Double?] {
        guard let track else { return Array(repeating: nil, count: fixes.count) }
        let reach = smoothingReach(for: track.source)
        let byStretch = Dictionary(grouping: track.points, by: \.stretch)
        // Running totals of height, so each window's average is one subtraction.
        let totals = byStretch.mapValues { points in
            points.reduce(into: [0.0]) { $0.append($0.last! + $1.altitude) }
        }

        /// The first point at or past `meters`.
        func firstIndex(in points: [AltitudeTrack.Point], atOrPast meters: Double) -> Int {
            var low = 0
            var high = points.count
            while low < high {
                let middle = (low + high) / 2
                if points[middle].meters < meters { low = middle + 1 } else { high = middle }
            }
            return low
        }

        return fixes.map { fix in
            guard let points = byStretch[fix.stretch], let total = totals[fix.stretch], !points.isEmpty else { return nil }
            let low = firstIndex(in: points, atOrPast: fix.meters - reach)
            let high = firstIndex(in: points, atOrPast: (fix.meters + reach).nextUp)
            if high > low {
                return (total[high] - total[low]) / Double(high - low)
            }
            // Nothing within reach: the heights either side, in proportion, or the nearest at an end.
            let after = firstIndex(in: points, atOrPast: fix.meters)
            if after == 0 { return points[0].altitude }
            if after == points.count { return points[points.count - 1].altitude }
            let a = points[after - 1], b = points[after]
            let fraction = b.meters > a.meters ? (fix.meters - a.meters) / (b.meters - a.meters) : 0
            return a.altitude + (b.altitude - a.altitude) * fraction
        }
    }
}
