//
//  RunFormatting.swift
//  Wind Run
//

import Foundation

/// The runner's preferred distance unit.
enum DistanceUnit: String, CaseIterable, Identifiable {
    case kilometers
    case miles

    static let storageKey = "distanceUnit"

    var id: Self { self }

    var name: String {
        switch self {
        case .kilometers: "Kilometers"
        case .miles: "Miles"
        }
    }

    /// The unit system this unit goes with, which also sets height and weight in the coach.
    var systemName: String {
        switch self {
        case .kilometers: "Metric"
        case .miles: "Imperial"
        }
    }

    /// "km, kg, cm" or "mi, lb, ft and in", for where the runner picks a system.
    var systemExamples: String {
        switch self {
        case .kilometers: "km, kg, cm"
        case .miles: "mi, lb, ft and in"
        }
    }

    /// What this device's region uses for distance. The UK counts in miles too.
    static var regionDefault: DistanceUnit {
        Locale.current.measurementSystem == .metric ? .kilometers : .miles
    }

    /// Whether the runner has picked a unit on this device, or it came from another one.
    static func isChosen(in defaults: UserDefaults = .standard) -> Bool {
        stored(in: defaults) != nil
    }

    /// The unit the runner picked, or nil when none is stored or the stored value isn't a unit.
    static func stored(in defaults: UserDefaults = .standard) -> DistanceUnit? {
        defaults.string(forKey: storageKey).flatMap(DistanceUnit.init(rawValue:))
    }

    /// The unit the runner picked, or kilometers, as the settings screens' `@AppStorage` reads it.
    static func current(in defaults: UserDefaults = .standard) -> DistanceUnit {
        stored(in: defaults) ?? .kilometers
    }

    var symbol: String {
        switch self {
        case .kilometers: "km"
        case .miles: "mi"
        }
    }

    /// "kilometer" or "mile", for the words around a number.
    var singularName: String {
        switch self {
        case .kilometers: "kilometer"
        case .miles: "mile"
        }
    }

    /// "kilometers" or "miles".
    var pluralName: String { singularName + "s" }

    var meters: Double {
        switch self {
        case .kilometers: 1_000
        case .miles: 1_609.344
        }
    }

    /// A planned distance to the nearest tenth of this unit, in meters, so a coach run aims for the 4.6 mi it
    /// shows rather than 4.61. One under a twentieth of the unit, which would round to nothing, stays as it is.
    func plannedMeters(_ meters: Double) -> Double {
        let tenths = (meters / self.meters * 10).rounded(.toNearestOrAwayFromZero)
        return tenths > 0 ? tenths / 10 * self.meters : meters
    }

    /// Seconds per kilometer or mile, from seconds per kilometer.
    func perUnit(_ secondsPerKilometer: TimeInterval) -> TimeInterval {
        secondsPerKilometer * meters / 1_000
    }

    /// Seconds per kilometer, from seconds per kilometer or mile.
    func perKilometer(_ secondsPerUnit: TimeInterval) -> TimeInterval {
        secondsPerUnit * 1_000 / meters
    }
}

enum RunFormat {
    static func speedNumber(_ secondsPerKilometer: TimeInterval?, unit: DistanceUnit) -> String? {
        guard let pace = secondsPerKilometer, pace.isFinite, pace > 0 else { return nil }
        return (3_600 / unit.perUnit(pace)).formatted(.number.precision(.fractionLength(0...1)))
    }

    static func speed(_ pace: TimeInterval?, unit: DistanceUnit) -> String {
        "\(speedNumber(pace, unit: unit) ?? "–") \(unit == .miles ? "mph" : "km/h")"
    }

    /// "5.02 km". Distance is shown without the unit when `withUnit` is false, for big readouts.
    ///
    /// A distance run is cut down to the hundredth, as time and pace are, so 4,996 m reads "4.99 km" and a
    /// runner doesn't stop just short of a 5k. Distance still to go rounds up (`.up`), and a planned
    /// distance rounds to the nearest (`.toNearestOrAwayFromZero`).
    static func distance(_ meters: Double, unit: DistanceUnit, withUnit: Bool = true, rounding: FloatingPointRoundingRule = .down) -> String {
        let value = hundredths(meters / unit.meters, rounding: rounding).formatted(.number.precision(.fractionLength(2)))
        return withUnit ? "\(value) \(unit.symbol)" : value
    }

    /// "4.6 mi": a planned run's distance to the tenth, the same on the coach's plan, the workout lists and
    /// the run screen's "OF 4.6 MI". The run aims for exactly this (`DistanceUnit.plannedMeters`), so the
    /// distance on screen reaches it as the goal does.
    static func plannedDistance(_ meters: Double, unit: DistanceUnit, withUnit: Bool = true) -> String {
        let value = (unit.plannedMeters(meters) / unit.meters).formatted(.number.precision(.fractionLength(1)))
        return withUnit ? "\(value) \(unit.symbol)" : value
    }

    /// The value to the hundredth. The tiny nudge keeps a sum like 4 × 402.336 m at 1.00 mi rather than a
    /// hair under it.
    private static func hundredths(_ value: Double, rounding: FloatingPointRoundingRule) -> Double {
        let nudge = rounding == .down ? 1e-6 : rounding == .up ? -1e-6 : 0
        return (max(0, value) * 100 + nudge).rounded(rounding) / 100
    }

    /// "32:10" under an hour, "1:02:03" past it. Cut down to the second, as `wholeSeconds` does. Time still
    /// to go is rounded up before it's passed in.
    static func duration(_ seconds: TimeInterval) -> String {
        let total = wholeSeconds(seconds)
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let secs = total % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, secs)
        }
        return String(format: "%d:%02d", minutes, secs)
    }

    /// Seconds cut down to the whole second, never below zero. The tiny nudge keeps a pace worked out as
    /// 249.9999 s at 4:10. The screen and the voice both count seconds this way, so they agree.
    static func wholeSeconds(_ seconds: TimeInterval) -> Int {
        Int((max(0, seconds) + 0.0005).rounded(.down))
    }

    /// Converts a measured pace to a duration the display and voice can format in the chosen unit.
    static func secondsPerUnit(_ secondsPerKilometer: TimeInterval?, unit: DistanceUnit) -> TimeInterval? {
        guard let secondsPerKilometer, secondsPerKilometer.isFinite, secondsPerKilometer > 0 else { return nil }
        let perUnit = unit.perUnit(secondsPerKilometer)
        return perUnit < Double(Int.max) ? perUnit : nil
    }

    /// "5:12 /km" from seconds per kilometer, or a dash when there's no pace yet.
    static func pace(_ secondsPerKilometer: TimeInterval?, unit: DistanceUnit, withUnit: Bool = true) -> String {
        guard let perUnit = secondsPerUnit(secondsPerKilometer, unit: unit) else {
            return withUnit ? "–:–– /\(unit.symbol)" : "–:––"
        }
        let value = duration(perUnit)
        return withUnit ? "\(value) /\(unit.symbol)" : value
    }

    /// "6:30–7:00 /km", fastest first, or one pace when both ends read the same. Without the unit when
    /// `withUnit` is false.
    static func paceRange(_ range: ClosedRange<TimeInterval>, unit: DistanceUnit, withUnit: Bool = true) -> String {
        let fast = pace(range.lowerBound, unit: unit, withUnit: false)
        let slow = pace(range.upperBound, unit: unit, withUnit: false)
        let core = fast == slow ? fast : "\(fast)–\(slow)"
        return withUnit ? "\(core) /\(unit.symbol)" : core
    }

    /// "37 m", or "121 ft" for a runner who counts in miles. `sign` puts "+" or "−" in front.
    static func elevation(_ meters: Double, unit: DistanceUnit, sign: FloatingPointSign? = nil) -> String {
        // Grouped as the region writes thousands, "3,281 ft", like the display's heights.
        let number = Int(unit.height(fromMeters: meters).rounded()).formatted()
        let prefix = switch sign {
        case .plus: "+"
        case .minus: "−"
        case nil: ""
        }
        return "\(prefix)\(number) \(unit.heightSymbol)"
    }

    /// "612 kcal", or a dash when there's no estimate.
    static func calories(_ kilocalories: Double?) -> String {
        guard let kilocalories, kilocalories.isFinite, kilocalories >= 0 else { return "– kcal" }
        return "\(Int(kilocalories.rounded()).formatted()) kcal"
    }

    /// "Hills added 48 kcal" or "Downhills saved 12 kcal", from the calories the slopes made the difference
    /// of, or nil when they made less than one.
    static func hillCalories(_ kilocalories: Double) -> String? {
        let amount = Int(abs(kilocalories).rounded())
        guard amount >= 1 else { return nil }
        return kilocalories > 0 ? "Hills added \(amount.formatted()) kcal" : "Downhills saved \(amount.formatted()) kcal"
    }

    /// "142 bpm", or a dash when there's no reading yet.
    static func heartRate(_ beatsPerMinute: Double?, withUnit: Bool = true) -> String {
        wholeReading(beatsPerMinute, unit: "bpm", withUnit: withUnit, allowsZero: false)
    }

    /// "172 spm", steps a minute, or a placeholder until the sensor says.
    static func cadence(_ stepsPerMinute: Double?, withUnit: Bool = true) -> String {
        // 0 spm is a real reading, standing still. 0 bpm isn't, so heart rate shows a dash for it.
        wholeReading(stepsPerMinute, unit: "spm", withUnit: withUnit, allowsZero: true)
    }

    /// A reading rounded to a whole number, such as "142 bpm", or a dash when there's none.
    private static func wholeReading(_ value: Double?, unit: String, withUnit: Bool, allowsZero: Bool) -> String {
        guard let value, value.isFinite, allowsZero ? value >= 0 : value > 0 else {
            return withUnit ? "–– \(unit)" : "––"
        }
        let number = Int(value.rounded())
        return withUnit ? "\(number) \(unit)" : "\(number)"
    }

    /// "8,412", a run's step count.
    static func steps(_ count: Double) -> String {
        Int(count.rounded()).formatted()
    }

    /// "64 bpm²", how widely heart rate varied around its mean.
    static func heartRateVariance(_ variance: Double) -> String {
        "\(max(0, variance).formatted(.number.precision(.fractionLength(0)))) bpm²"
    }

    /// "±8 bpm", the standard deviation, which is variance in plain beats per minute.
    static func heartRateDeviation(_ standardDeviation: Double) -> String {
        "±\(Int(max(0, standardDeviation).rounded())) bpm"
    }

    /// "3 min", "400 m", "0.25 mi" or "Until Next" for an interval step. Miles stay in miles, so a quarter
    /// mile reads "0.25 mi", not "402 m". What's left of a step rounds `.up`.
    static func goal(_ goal: IntervalGoal, unit: DistanceUnit, rounding: FloatingPointRoundingRule = .toNearestOrAwayFromZero) -> String {
        switch goal {
        case .time(let seconds):
            return wholeMinutes(seconds) ?? duration(seconds)
        case .distance(let meters):
            if unit == .kilometers, meters < 1_000 {
                return "\(Int(meters.rounded(rounding))) m"
            }
            return distance(meters, unit: unit, rounding: rounding)
        case .waypoint(let end): return end.name
        case .open:
            return "Until Next"
        }
    }

    /// "5 min" when `seconds` is a whole number of minutes, or nil when it isn't.
    static func wholeMinutes(_ seconds: TimeInterval) -> String? {
        seconds.truncatingRemainder(dividingBy: 60) == 0 ? "\(Int(seconds / 60)) min" : nil
    }

    /// The day a run was on, as a runner says it: "Today", "Yesterday", "Monday" within the week, then "Nov 3".
    /// "7:04 AM" in the time zone a run started in, with that zone's short name, such as "7:04 AM EST", when
    /// it isn't the device's own. Nil `zone` is a run recorded before zones were kept: the device's own.
    static func startTime(_ date: Date, in zone: TimeZone?, here: TimeZone = .current) -> String {
        guard let zone, zone.secondsFromGMT(for: date) != here.secondsFromGMT(for: date) else {
            var style = Date.FormatStyle.dateTime.hour().minute()
            style.timeZone = here
            return date.formatted(style)
        }
        var style = Date.FormatStyle.dateTime.hour().minute().timeZone(.specificName(.short))
        style.timeZone = zone
        return date.formatted(style)
    }

    /// "Nov 27, 2026 at 7:04 AM", as `startTime` reads the time.
    static func startDateAndTime(_ date: Date, in zone: TimeZone?, here: TimeZone = .current) -> String {
        var day = Date.FormatStyle(date: .abbreviated, time: .omitted)
        day.timeZone = zone ?? here
        return "\(date.formatted(day)) at \(startTime(date, in: zone, here: here))"
    }

    /// A run page's title: "Nov 27 at 7:04 AM" for this year's runs and "Nov 27, 2025 at 7:04 AM" for older
    /// ones, short enough to fit beside the page's buttons with the time whole.
    static func titleDateAndTime(_ date: Date, in zone: TimeZone?, here: TimeZone = .current, now: Date = .now) -> String {
        var calendar = Calendar.current
        calendar.timeZone = zone ?? here
        guard calendar.isDate(date, equalTo: now, toGranularity: .year) else {
            return startDateAndTime(date, in: zone, here: here)
        }
        var day = Date.FormatStyle.dateTime.month(.abbreviated).day()
        day.timeZone = zone ?? here
        return "\(date.formatted(day)) at \(startTime(date, in: zone, here: here))"
    }

    static func day(_ date: Date, now: Date = .now, calendar: Calendar = .current) -> String {
        if calendar.isDate(date, inSameDayAs: now) { return "Today" }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now), calendar.isDate(date, inSameDayAs: yesterday) {
            return "Yesterday"
        }
        let days = calendar.wholeDays(from: date, to: now)
        if days > 0, days < 7 {
            return date.formatted(.dateTime.weekday(.wide))
        }
        return date.formatted(.dateTime.month(.abbreviated).day())
    }

    /// How long a workout is: "45 min", "24 min + cooldown", "Warm-up + 24 min + cooldown",
    /// "16 min + 2.00 km", "3 steps until Next". Steps that end on Next have no length, so they're named
    /// rather than left out of a total: a warm-up or cooldown by name, where it falls in the run.
    /// `distanceText` writes the distance part, for a workout page that writes distances its own way.
    static func intervalLength(_ timeline: [PlannedIntervalStep], unit: DistanceUnit, distanceText: ((Double) -> String)? = nil) -> String {
        var seconds = 0.0
        var meters = 0.0
        var pins = 0
        var openWarmup = false
        var openCooldown = false
        var openSteps = 0
        for step in timeline {
            switch step.goal {
            case .time(let time): seconds += time
            case .distance(let distance): meters += distance
            case .waypoint: pins += 1
            case .open:
                switch step.kind {
                case .warmup: openWarmup = true
                case .cooldown: openCooldown = true
                default: openSteps += 1
                }
            }
        }

        var parts: [String] = []
        if pins > 0 { parts.append(pins == 1 ? "1 waypoint" : "\(pins) waypoints") }
        if openWarmup {
            parts.append("warm-up")
        }
        if seconds > 0 {
            parts.append("\(max(1, Int((seconds / 60).rounded()))) min")
        }
        if meters > 0 {
            parts.append(distanceText?(meters) ?? goal(.distance(meters: meters), unit: unit))
        }
        if openSteps > 0 {
            parts.append(openSteps == 1 ? "1 step until Next" : "\(openSteps) steps until Next")
        }
        if openCooldown {
            parts.append("cooldown")
        }
        guard let first = parts.first else { return "No steps" }
        // "Warm-up + 24 min", but "24 min + cooldown".
        parts[0] = first.capitalizedFirst
        return parts.joined(separator: " + ")
    }
}

extension String {
    /// "your shin" as "Your shin": the first letter upper-cased, the rest left as it is.
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}

extension Calendar {
    /// Whole days from the day `start` is on to the day `end` is on, whatever the times: negative when `end`
    /// is on an earlier day.
    func wholeDays(from start: Date, to end: Date) -> Int {
        dateComponents([.day], from: startOfDay(for: start), to: startOfDay(for: end)).day ?? 0
    }
}
