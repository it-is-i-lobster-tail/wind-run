//
//  RunRow.swift
//  Wind Run
//

import SwiftData
import SwiftUI

struct RunRow: View {
    let run: Run
    let unit: DistanceUnit
    let city: String?

    var body: some View {
        let active = run.activeDuration()
        let pace = run.pace()
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(Self.caption(name: Self.name(of: run), sport: run.sport, when: Self.when(run.startDate, zone: run.recordedTimeZone)))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text(RunFormat.distance(run.distanceMeters, unit: unit))
                    .font(.title3.weight(.semibold).monospacedDigit())
                if let city { Text(city).font(.caption).foregroundStyle(.secondary) }
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(RunFormat.duration(active))
                    .font(.body.monospacedDigit())
                Text(run.sport == .cycling ? RunFormat.speed(pace, unit: unit) : RunFormat.pace(pace, unit: unit))
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
        .padding()
        .frame(maxWidth: .infinity)
        .windRunGlassCard(interactive: true)
        // Read as words: "32:10" could be a time of day, and "/km" a fraction.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Self.spoken(date: run.startDate, meters: run.distanceMeters, seconds: active, pace: pace, unit: unit, sport: run.sport, name: Self.name(of: run)))
        .accessibilityValue(city ?? "")
    }

    /// The saved workout or coach session the run was, so a "4 × 4 min" stands out from a free run.
    static func name(of run: Run) -> String? {
        let name = run.intervalPlan?.name ?? run.coachWorkout?.title
        return name?.isEmpty == false ? name : nil
    }

    /// "4 × 4 min · Today, 7:04 AM", "Cycling · Tuesday, 7:04 AM", or just the day and time for a free run.
    static func caption(name: String?, sport: WorkoutSport, when: String) -> String {
        [sport != .running ? sport.name : nil, name, when].compactMap { $0 }.joined(separator: " · ")
    }

    /// "Today, 7:04 AM", "Tuesday, 7:04 AM" within the week, then "Tue, Oct 12, 7:04 AM", with the year
    /// when it isn't this one. The time is the one where the run started, with its zone when that isn't this one.
    static func when(_ date: Date, zone: TimeZone? = nil, now: Date = .now, calendar: Calendar = .current) -> String {
        let days = calendar.wholeDays(from: date, to: now)
        let day = if days >= 0, days < 7 {
            RunFormat.day(date, now: now, calendar: calendar)
        } else if calendar.isDate(date, equalTo: now, toGranularity: .year) {
            date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
        } else {
            date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().year())
        }
        return "\(day), \(RunFormat.startTime(date, in: zone, here: calendar.timeZone))"
    }

    /// "Tuesday, 7:04 AM. 5.02 kilometers in 32 minutes 10 seconds, 6 minutes 24 seconds per kilometer."
    static func spoken(date: Date, meters: Double, seconds: TimeInterval, pace: TimeInterval?, unit: DistanceUnit, sport: WorkoutSport = .running, name: String? = nil) -> String {
        let distance = "\(RunFormat.distance(meters, unit: unit, withUnit: false)) \(unit.pluralName)"
        var text = "\(when(date)). \(distance) in \(SpokenFormat.duration(seconds))"
        if let name { text = "\(name). " + text }
        if sport != .running { text = "\(sport.name). " + text }
        if let pace = sport == .cycling ? SpokenFormat.speed(pace, unit: unit) : SpokenFormat.pace(pace, unit: unit) {
            text += ", \(pace)"
        }
        return text + "."
    }
}
