//
//  BuildGoal.swift
//  Wind Run
//

import Foundation

/// The event a Build Distance plan works toward (the owner, 2026-10-28): a distance on a date, with its climb.
enum GoalEvent: String, Codable, CaseIterable, Hashable {
    case fiveK
    case tenK
    case halfMarathon
    case marathon
    case fiftyK
    /// Any other distance, typed by the runner.
    case custom

    /// The event's distance in meters, or nil for a custom one.
    var meters: Double? {
        switch self {
        case .fiveK: RaceDistance.fiveK
        case .tenK: RaceDistance.tenK
        case .halfMarathon: RaceDistance.halfMarathon
        case .marathon: RaceDistance.marathon
        case .fiftyK: 50_000
        case .custom: nil
        }
    }

    var name: String {
        switch self {
        case .fiveK: "5K"
        case .tenK: "10K"
        case .halfMarathon: "Half"
        case .marathon: "Marathon"
        case .fiftyK: "50K"
        case .custom: "Custom"
        }
    }

    /// For sentences: "your marathon", "your 50K".
    var shortName: String {
        switch self {
        case .halfMarathon: "half"
        case .marathon: "marathon"
        case .custom: "event"
        default: name
        }
    }

    /// "your marathon", "your event".
    var yourName: String { "your \(shortName)" }
}

/// What the plan builds to: the event, its date, and the peak week that gets the runner ready for it. The runner
/// only picks the event (the owner, 2026-10-29); the peak week always follows from it.
struct BuildGoal: Codable, Hashable {
    var event: GoalEvent
    /// The event's distance in meters.
    var meters: Double
    /// The event's climb in meters, 0 for a flat race.
    var climbMeters: Double
    /// The week the plan builds to, from the event's distance and climb.
    var peakWeekMeters: Double
    var peakWeekClimbMeters: Double
    /// The event's day, at the start of the day. The last plan week ends on it.
    var date: Date

    init(event: GoalEvent, meters: Double? = nil, climbMeters: Double = 0, date: Date) {
        let distance = meters ?? event.meters ?? BuildLimits.minimumPeakMeters
        self.event = event
        self.meters = distance
        self.climbMeters = max(0, climbMeters)
        self.peakWeekMeters = Self.defaultPeak(forMeters: distance)
        self.peakWeekClimbMeters = Self.defaultPeakClimb(forClimb: climbMeters)
        self.date = date
    }

    /// The peak week for an event: 1.5 times its distance, and never under 16 km (10 mi).
    static func defaultPeak(forMeters meters: Double) -> Double {
        max(BuildLimits.minimumPeakMeters, meters * BuildLimits.peakMultiple)
    }

    /// The peak week's climb: 1.5 times the event's climb.
    static func defaultPeakClimb(forClimb climb: Double) -> Double {
        max(0, climb) * BuildLimits.peakMultiple
    }

    var hasClimb: Bool { peakWeekClimbMeters > 0 }

    /// The last eligible long-run day is eight local calendar days before the event.
    static func allowsLongRun(on date: Date, before event: Date, calendar: Calendar) -> Bool {
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: event)).day
        return (days ?? 0) > 7
    }

    /// The soonest goal date, a week from today, so the plan has a week before the event.
    static func soonestDate(now: Date, calendar: Calendar) -> Date {
        let today = calendar.startOfDay(for: now)
        return calendar.date(byAdding: .day, value: BuildLimits.soonestGoalDays, to: today) ?? today
    }
}

/// When the easy weeks fall: every Nth week, or the weeks the runner picks. The goal week is an easy week either way.
enum EasyWeekSchedule: Codable, Hashable {
    /// Every `n`th plan week, 3 to 6.
    case every(Int)
    /// Only the weeks the runner marked, by week number (1 is the first plan week).
    case chosen(Set<Int>)

    static let standard = EasyWeekSchedule.every(4)
    static let spacing = 3 ... 6

    var isAutomatic: Bool {
        if case .every = self { return true }
        return false
    }

    /// True when week `number` is an easy week by this schedule (the goal week aside).
    func isEasy(_ number: Int) -> Bool {
        switch self {
        case .every(let n): number > 0 && number % n.clamped(to: Self.spacing) == 0
        case .chosen(let weeks): weeks.contains(number)
        }
    }

    /// The schedule with week `number` turned into, or out of, an easy week. An automatic schedule becomes the
    /// runner's own picks, starting from the weeks it had before the goal week (`count`).
    func toggling(_ number: Int, through count: Int) -> EasyWeekSchedule {
        var weeks: Set<Int>
        switch self {
        case .every: weeks = Set((1 ..< max(2, count)).filter(isEasy))
        case .chosen(let chosen): weeks = chosen
        }
        if weeks.contains(number) { weeks.remove(number) } else { weeks.insert(number) }
        return .chosen(weeks)
    }
}

/// Everything setup asks, as the plan keeps it.
struct BuildSettings: Codable, Hashable {
    /// Weekly mileage and climb now, in meters: the last 4 weeks' average, changeable.
    var currentWeeklyMeters: Double
    var currentWeeklyClimbMeters: Double
    var goal: BuildGoal
    /// The days the runner runs. Only a way to split the week; the week's total is what counts.
    var runDays: [Weekday]
    var easyWeeks: EasyWeekSchedule
    /// Weeks of taper at the end, the event week included: 1 is just the event week, 2 adds a taper week before it.
    /// Nil in plans saved before this, which had the event week only.
    var taperWeeks: Int?
    var targetPace: ClosedRange<Double>?
    var speedWork: Bool?
    var preferredLongDay: Weekday?
    /// Set for a Speed plan ("Go faster"): its distance, target and time now. Nil for a distance plan.
    var speed: SpeedGoal?
    /// A Speed goal waiting while the distance coach builds up to its distance ("Work up to it first", or the
    /// switch two weeks in). Once a run covers the distance, the plan goes back to the Speed coach with it.
    var pendingSpeed: SpeedGoal?
    /// False when the runner picked no event date: the plan is one 8-week block (the owner, 2026-11-30: race date
    /// optional in both coaches). Nil in plans saved before, which all had a date.
    var hasEventDate: Bool?

    var isSpeed: Bool { speed != nil }
    /// The weeks of taper this plan uses, 1 or 2. A plan with no event date ends in a distance check, not a race, so
    /// it has no taper week.
    var taper: Int { hasDate ? (taperWeeks ?? 1).clamped(to: BuildLimits.taperWeekChoices) : 1 }
    /// True unless the runner picked no date.
    var hasDate: Bool { hasEventDate ?? true }

    var longDay: Weekday {
        get {
            if let preferredLongDay, runDays.contains(preferredLongDay) { return preferredLongDay }
            return [.saturday, .sunday].first(where: runDays.contains) ?? runDays.last ?? .saturday
        }
        set {
            if !runDays.contains(newValue) {
                runDays = (runDays.filter { $0 != longDay } + [newValue]).sorted()
            }
            preferredLongDay = newValue
        }
    }

    init(currentWeeklyMeters: Double, currentWeeklyClimbMeters: Double = 0, goal: BuildGoal, runDays: [Weekday], easyWeeks: EasyWeekSchedule = .standard, preferredLongDay: Weekday? = nil) {
        self.currentWeeklyMeters = max(0, currentWeeklyMeters)
        self.currentWeeklyClimbMeters = max(0, currentWeeklyClimbMeters)
        self.goal = goal
        self.runDays = Array(Set(runDays)).sorted()
        self.preferredLongDay = preferredLongDay
        self.easyWeeks = easyWeeks
    }

    /// The run days with `day` turned on or off, in order, or nil when it's the only one left: a plan keeps at
    /// least one run day.
    func runDays(toggling day: Weekday) -> [Weekday]? {
        var days = Set(runDays)
        if days.contains(day) {
            guard days.count > 1 else { return nil }
            days.remove(day)
        } else {
            days.insert(day)
        }
        return days.sorted()
    }
}

/// The numbers the plan never goes past (the owner, 2026-10-28), and the calls made where his rules are silent.
enum BuildLimits {
    /// Never more than 10% on the last building week.
    static let maxGrowth = 0.10
    /// The slow end of the timeline's estimate, and the least the plan adds while it's building.
    static let minGrowth = 0.05
    /// An easy week is 25% under the last building week (the recovery-week rule the coach always had).
    static let easyWeekShare = 0.75
    /// The taper week, the one before the event week, is half the last building week with no long run, and keeps
    /// its pace session (the owner, 2026-12-07: taper 7 to 14 days out by about 50%, with just enough intensity to
    /// hold fitness).
    static let taperShare = 0.5
    /// The runner picks 1 or 2 weeks of taper (the event week, or a taper week and the event week). Plans saved
    /// before had the event week only.
    static let taperWeekChoices = 1 ... 2

    /// A new plan's taper: 2 weeks for anything over 10K, 1 for a 10K or shorter (the owner, 2026-12-08).
    static func defaultTaperWeeks(forMeters meters: Double) -> Int {
        meters > RaceDistance.tenK + 1 ? 2 : 1
    }
    /// No training long run goes past 20 mi (about 3 to 3.5 hours at an easy pace). What the long run would be past
    /// it is run the next day (the owner, 2026-12-07).
    static let longRunMaxMeters = 32_186.88
    /// The peak week is 1.5 times the event, and never under 16 km (10 mi) for distance.
    static let peakMultiple = 1.5
    static let minimumPeakMeters = 16_093.44
    /// A plan never starts under 5 km (3 mi) a week, or under 10% of the peak's climb.
    static let floorMeters = 5_000.0
    static let climbFloorShare = 0.10
    /// A week counts as done at 90% of its mileage; under that the next week repeats it.
    static let doneShare = 0.90
    /// Two weeks in a row under half done starts the plan again from what was run lately.
    static let lowShare = 0.50
    /// The first plan week needs at least this many days left, or the plan starts the week after.
    static let firstWeekDays = 3
    /// A goal date is at least a week away, and at most 2 years. With none saved, setup offers one 16 weeks out.
    static let soonestGoalDays = 7
    static let latestGoalYears = 2
    static let defaultGoalWeeks = 16
    /// Catch-up ceiling for the long run on higher-frequency schedules.
    static let longRunMaxShare = 0.5
    /// Minimum-distance rule for higher-frequency schedules and pre-event easy runs.
    static let shortestRunMeters = 2_000.0
    /// An easy run in the event week is at least 3 km (2 mi), unless the week's other runs would be shorter.
    static let eventWeekRunMeters = 3_000.0
    /// A week within 0.1% of the peak has reached it, so rounding in the growth never leaves it a hair short.
    static let peakTolerance = 0.999
}
