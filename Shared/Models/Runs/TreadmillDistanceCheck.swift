//
//  TreadmillDistanceCheck.swift
//  Wind Run
//

import Foundation
import SwiftData

/// Whether a treadmill run asks the runner, as it finishes, to check its distance against the treadmill's own.
///
/// The owner's rule (2026-11-29): every treadmill run asks, with the distance from steps filled in, and the
/// runner's number is the run's distance. Once three treadmill runs in a row were confirmed as they were, or
/// changed by less than 5%, it stops asking; the distance can still be changed afterwards. A change of 5% or
/// more from the distance from steps, at the end or later, starts the count again from nothing, so it asks
/// again until three more runs in a row are close.
///
/// Indoor rides follow the same rule with their own count, against the bike's console. A ride nothing measured
/// always asks, and doesn't count either way.
enum TreadmillDistanceCheck {
    /// Treadmill runs in a row whose distance from steps was close to the treadmill's. Synced like a setting,
    /// so the iPhone and the watch ask, or stop asking, together.
    static let storageKey = "treadmillDistanceMatches"
    /// The same for indoor rides and the bike's own distance.
    static let indoorRideKey = "indoorRideDistanceMatches"
    static let storageKeys = [storageKey, indoorRideKey]
    /// Close runs in a row it takes to stop asking.
    static let matchesToStop = 3
    /// A change smaller than this share of the distance from steps counts as close.
    static let tolerance = 0.05

    private static func key(for sport: WorkoutSport) -> String {
        sport.isRide ? indoorRideKey : storageKey
    }

    static func matches(for sport: WorkoutSport = .treadmill, in defaults: UserDefaults = .standard) -> Int {
        max(0, defaults.integer(forKey: key(for: sport)))
    }

    /// Whether the next treadmill run asks for the treadmill's distance at the end.
    static func asks(for sport: WorkoutSport = .treadmill, in defaults: UserDefaults = .standard) -> Bool {
        matches(for: sport, in: defaults) < matchesToStop
    }

    /// Whether `run`, just finished, asks for the machine's distance.
    static func asks(after run: Run, in defaults: UserDefaults = .standard) -> Bool {
        guard !run.sport.usesGPS else { return false }
        return asks(for: run.sport, in: defaults) || (run.sport.isRide && run.treadmillEstimate <= 0)
    }

    /// Whether `entered` is within 5% of `estimate`, the distance from steps. With no distance from steps,
    /// only no distance is close.
    static func isClose(_ entered: Double, to estimate: Double) -> Bool {
        guard estimate > 0 else { return entered <= 0 }
        return abs(entered - estimate) / estimate < tolerance
    }

    /// The runner answered at the end of a run: kept or changed the distance.
    static func answered(entered: Double, estimate: Double, for sport: WorkoutSport = .treadmill, in defaults: UserDefaults = .standard) {
        // A ride nothing measured says nothing about how close the sensor gets.
        if sport.isRide, estimate <= 0 { return }
        let close = isClose(entered, to: estimate)
        let count = close ? min(matches(for: sport, in: defaults) + 1, matchesToStop) : 0
        defaults.set(count, forKey: key(for: sport))
        // How far off, as a share, never the distances themselves.
        Trace.log(.run, "Treadmill distance answered", ["close": close, "matches": count, "change": share(entered, estimate)])
    }

    /// The runner changed a treadmill run's distance afterwards. A big change starts the asking again; a small
    /// one leaves the count as it is, since only the end of a run counts toward stopping.
    static func edited(entered: Double, estimate: Double, for sport: WorkoutSport = .treadmill, in defaults: UserDefaults = .standard) {
        if sport.isRide, estimate <= 0 { return }
        let close = isClose(entered, to: estimate)
        if !close { defaults.set(0, forKey: key(for: sport)) }
        Trace.log(.run, "Treadmill distance edited", ["close": close, "matches": matches(for: sport, in: defaults), "change": share(entered, estimate)])
    }

    private static func share(_ entered: Double, _ estimate: Double) -> Double {
        estimate > 0 ? ((entered - estimate) / estimate * 1_000).rounded() / 1_000 : 0
    }
}

extension TreadmillDistanceCheck {
    /// Keeps the distance the runner gave a finished treadmill run or indoor ride: at the end (`atFinish`) or changed later.
    /// The count toward asking follows, the calories are worked out again, and Health gets the run again when
    /// the distance changed. Returns that Health work, so the watch can wait for it before sending the run on.
    @discardableResult
    static func apply(_ meters: Double, to run: Run, atFinish: Bool, in context: ModelContext, defaults: UserDefaults = .standard) -> Task<Void, Never>? {
        guard run.status == .complete, !run.sport.usesGPS, meters.isFinite, meters >= 0 else { return nil }
        let estimate = run.treadmillEstimate
        if atFinish {
            answered(entered: meters, estimate: estimate, for: run.sport, in: defaults)
        } else {
            edited(entered: meters, estimate: estimate, for: run.sport, in: defaults)
        }
        guard meters != run.distanceMeters else {
            context.saveQuietly()
            return nil
        }
        run.setTreadmillDistance(meters)
        // The watch has no weight, so its runs keep their calories until the iPhone works them out.
        run.settleCalories(bodyMass: BodyWeight.kilograms())
        context.saveQuietly()
        return HealthSync.shared.replaceWorkout(of: run, in: context, defaults: defaults)
    }

    /// Meters as the box shows them: in `unit`, to two decimals, as a treadmill's console does. Cut down, as
    /// `RunFormat.distance` does, so the box and the distance around it agree.
    static func text(_ meters: Double, unit: DistanceUnit) -> String {
        let hundredths = (max(0, meters / unit.meters) * 100 + 1e-6).rounded(.down) / 100
        return hundredths.formatted(.number.precision(.fractionLength(2)).grouping(.never))
    }

    /// What's typed in the box, in meters, or nil when it isn't a distance.
    static func meters(from text: String, unit: DistanceUnit) -> Double? {
        let cleaned = text.trimmingCharacters(in: .whitespaces)
        guard let value = Double(cleaned) ?? (try? Double(cleaned, format: .number)), value.isFinite, value >= 0, value < 1_000 else { return nil }
        return value * unit.meters
    }
}
