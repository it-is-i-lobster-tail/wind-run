//
//  BuildPlanner.swift
//  Wind Run
//

import Foundation

/// A week's mileage and climb, in meters.
struct WeekVolume: Codable, Hashable {
    var meters: Double
    var climb: Double

    static let zero = WeekVolume(meters: 0, climb: 0)

    init(meters: Double, climb: Double = 0) {
        self.meters = meters
        self.climb = climb
    }

    func scaled(by share: Double) -> WeekVolume {
        WeekVolume(meters: meters * share, climb: climb * share)
    }

    /// Each one's mileage and climb, added up in order.
    static func sum<S: Sequence>(_ items: S, _ volume: (S.Element) -> WeekVolume) -> WeekVolume {
        items.reduce(WeekVolume.zero) { total, item in
            let next = volume(item)
            return WeekVolume(meters: total.meters + next.meters, climb: total.climb + next.climb)
        }
    }

    /// Mileage and climb each divided by `count`, for an average.
    func divided(by count: Double) -> WeekVolume {
        WeekVolume(meters: meters / count, climb: climb / count)
    }
}

fileprivate extension Double {
    /// At `peak`, give or take `BuildLimits.peakTolerance`.
    func reachesPeak(_ peak: Double) -> Bool { self >= peak * BuildLimits.peakTolerance }
}

fileprivate extension WeekVolume {
    /// At the peak's climb, or the peak has none.
    func reachesClimb(of peak: WeekVolume) -> Bool { peak.climb <= 0 || climb.reachesPeak(peak.climb) }

    /// At the peak's mileage and climb.
    func reaches(_ peak: WeekVolume) -> Bool { meters.reachesPeak(peak.meters) && reachesClimb(of: peak) }
}

/// What a plan week is.
enum BuildWeekKind: String, Codable, Hashable {
    /// Up to 10% more than the last building week, or the peak held.
    case building
    /// The same as the last building week: a short week before it, or an open Mild injury.
    case holding
    /// 25% under the last building week.
    case easy
    /// The week before the event week: half the last building week, with a pace session kept in it.
    case taper
    /// The last week, ending on the goal date: an easy week with the event in it.
    case goal
    /// An injury's recovery or return weeks.
    case recovery
    /// No running planned: an injury pause.
    case paused

    var name: String {
        switch self {
        case .building: "Building week"
        case .holding: "Same as last week"
        case .easy: "Easy week"
        case .taper: "Taper week"
        case .goal: "Event week"
        case .recovery: "Recovery week"
        case .paused: "Paused"
        }
    }

    /// Weeks the next building week grows from.
    var isBuilding: Bool { self == .building || self == .holding }
}

/// The plan's weeks on the calendar. Weeks end on the goal date, so the first one may have started before the plan:
/// when fewer than 3 of its days are left, the plan starts the week after.
struct PlanCalendar: Codable, Hashable {
    /// The first day of week 1.
    var firstStart: Date
    /// Weeks from week 1 through the goal week.
    var count: Int

    static func make(goalDate: Date, now: Date, calendar: Calendar) -> PlanCalendar {
        let today = calendar.startOfDay(for: now)
        let goal = calendar.startOfDay(for: goalDate)
        let days = max(0, calendar.dateComponents([.day], from: today, to: goal).day ?? 0)
        var count = days / 7 + 1
        let daysLeftInFirstWeek = days % 7 + 1
        if daysLeftInFirstWeek < BuildLimits.firstWeekDays, count > 1 { count -= 1 }
        let firstStart = calendar.date(byAdding: .day, value: -(7 * count - 1), to: goal) ?? today
        return PlanCalendar(firstStart: firstStart, count: count)
    }

    /// The first day of week `number`, counting past the goal week too (for the timeline's estimates).
    func start(of number: Int, calendar: Calendar) -> Date {
        calendar.date(byAdding: .day, value: 7 * (number - 1), to: firstStart) ?? firstStart
    }

    /// The last day of week `number`.
    func end(of number: Int, calendar: Calendar) -> Date {
        calendar.date(byAdding: .day, value: 7 * number - 1, to: firstStart) ?? firstStart
    }

    /// The week a date falls in: 0 or less before the plan, more than `count` after the goal week.
    func number(on date: Date, calendar: Calendar) -> Int {
        let days = calendar.dateComponents([.day], from: firstStart, to: calendar.startOfDay(for: date)).day ?? 0
        return days >= 0 ? days / 7 + 1 : -((-days - 1) / 7)
    }
}

/// One week of the timeline.
struct TimelineWeek: Hashable, Identifiable {
    var number: Int
    var kind: BuildWeekKind
    var volume: WeekVolume

    var id: Int { number }
}

/// The timeline setup shows as the runner fills it in, and the plan screen shows ahead of the current week.
struct BuildTimeline: Hashable {
    var calendar: PlanCalendar
    var weeks: [TimelineWeek]
    var peak: WeekVolume
    /// The weeks the peak is reached adding 10% or 5% each building week, past the goal week if need be. Nil when
    /// it's out of sight (10 years); 0 when it's already reached.
    var fastestPeakWeek: Int?
    var slowestPeakWeek: Int?
    var fastestClimbWeek: Int?
    var slowestClimbWeek: Int?
    /// The plan's first growth: what it needs to reach the peak in time, between 5% and 10%.
    var firstRate: Double

    /// The most the plan gets to before the event.
    var top: WeekVolume {
        WeekVolume(meters: weeks.map(\.volume.meters).max() ?? 0, climb: weeks.map(\.volume.climb).max() ?? 0)
    }

    var reachesPeak: Bool { top.meters.reachesPeak(peak.meters) }

    var reachesClimb: Bool { top.reachesClimb(of: peak) }

    /// 10% a week can't reach the peak by the goal date. The plan still starts (the owner, 2026-10-28).
    var isAmbitious: Bool { !reachesPeak || !reachesClimb }

    /// The first week the plan itself reaches the peak, or nil when it doesn't.
    var planPeakWeek: Int? {
        weeks.first { $0.volume.reaches(peak) }?.number
    }

    var easyWeekCount: Int { weeks.filter { $0.kind == .easy || $0.kind == .taper || $0.kind == .goal }.count }
}

/// Builds a Build Distance plan's weeks: weekly mileage and climb from where the runner is to the peak week, never
/// more than 10% on the last building week, with easy weeks 25% under it and the goal week easy too.
enum BuildPlanner {
    /// The timeline for setup's answers, from week 1.
    static func timeline(_ settings: BuildSettings, now: Date, calendar: Calendar) -> BuildTimeline {
        let planCalendar = PlanCalendar.make(goalDate: settings.goal.date, now: now, calendar: calendar)
        return timeline(settings, planCalendar: planCalendar, from: 1, base: startingBase(settings), hold: false)
    }

    /// The timeline from week `first` on, growing from `base` (the last building week). `hold` keeps week `first`
    /// at the base when it's a building week.
    static func timeline(_ settings: BuildSettings, planCalendar: PlanCalendar, from first: Int, base: WeekVolume, hold: Bool) -> BuildTimeline {
        let peak = WeekVolume(meters: settings.goal.peakWeekMeters, climb: settings.goal.peakWeekClimbMeters)
        let count = planCalendar.count
        let schedule = settings.easyWeeks
        var weeks: [TimelineWeek] = []
        var current = base
        var firstRate: Double?
        if first <= count {
            for number in first ... count {
                let kind = weekKind(number, count: count, schedule: schedule, taperWeeks: settings.taper)
                switch kind {
                case .goal, .easy, .taper:
                    weeks.append(TimelineWeek(number: number, kind: kind, volume: current.scaled(by: kind == .taper ? BuildLimits.taperShare : BuildLimits.easyWeekShare)))
                default:
                    if hold, number == first {
                        weeks.append(TimelineWeek(number: number, kind: .holding, volume: current))
                        continue
                    }
                    let left = buildingWeeks(from: number, count: count, schedule: schedule, taperWeeks: settings.taper)
                    let meterRate = rate(from: current.meters, to: peak.meters, weeks: left)
                    let climbRate = rate(from: current.climb, to: peak.climb, weeks: left)
                    if firstRate == nil { firstRate = meterRate }
                    current = WeekVolume(meters: grow(current.meters, by: meterRate, to: peak.meters), climb: grow(current.climb, by: climbRate, to: peak.climb))
                    weeks.append(TimelineWeek(number: number, kind: .building, volume: current))
                }
            }
        }
        let floor = startingFloor(peakClimb: peak.climb)
        return BuildTimeline(
            calendar: planCalendar,
            weeks: weeks,
            peak: peak,
            fastestPeakWeek: weekReaching(peak.meters, from: max(base.meters, floor.meters), rate: BuildLimits.maxGrowth, first: first, schedule: schedule),
            slowestPeakWeek: weekReaching(peak.meters, from: max(base.meters, floor.meters), rate: BuildLimits.minGrowth, first: first, schedule: schedule),
            fastestClimbWeek: peak.climb > 0 ? weekReaching(peak.climb, from: max(base.climb, floor.climb), rate: BuildLimits.maxGrowth, first: first, schedule: schedule) : nil,
            slowestClimbWeek: peak.climb > 0 ? weekReaching(peak.climb, from: max(base.climb, floor.climb), rate: BuildLimits.minGrowth, first: first, schedule: schedule) : nil,
            firstRate: firstRate ?? 0
        )
    }

    /// What week 1 grows from: the runner's week now, but at least 5 km (3 mi) and 10% of the peak's climb.
    static func startingBase(_ settings: BuildSettings) -> WeekVolume {
        let floor = startingFloor(peakClimb: settings.goal.peakWeekClimbMeters)
        return WeekVolume(meters: max(settings.currentWeeklyMeters, floor.meters), climb: max(settings.currentWeeklyClimbMeters, floor.climb))
    }

    static func startingFloor(peakClimb: Double) -> WeekVolume {
        WeekVolume(meters: BuildLimits.floorMeters, climb: peakClimb * BuildLimits.climbFloorShare)
    }

    static func weekKind(_ number: Int, count: Int, schedule: EasyWeekSchedule, taperWeeks: Int = 1) -> BuildWeekKind {
        if number == count { return .goal }
        if isTaperWeek(number, count: count, taperWeeks: taperWeeks) { return .taper }
        return schedule.isEasy(number) ? .easy : .building
    }

    /// The week before the event week, when the plan tapers for 2 weeks and is long enough to have a week to build in.
    static func isTaperWeek(_ number: Int, count: Int, taperWeeks: Int) -> Bool {
        taperWeeks >= 2 && count >= 4 && number == count - 1
    }

    /// Building weeks from `number` up to the goal week.
    static func buildingWeeks(from number: Int, count: Int, schedule: EasyWeekSchedule, taperWeeks: Int = 1) -> Int {
        guard number < count else { return 0 }
        return (number ..< count).filter { !schedule.isEasy($0) && !isTaperWeek($0, count: count, taperWeeks: taperWeeks) }.count
    }

    /// The growth each building week needs to reach `peak` in `weeks`, never under 5% or over 10%. Zero once the
    /// peak is reached.
    static func rate(from base: Double, to peak: Double, weeks: Int) -> Double {
        guard peak > 0, base < peak else { return 0 }
        guard base > 0, weeks > 0 else { return BuildLimits.maxGrowth }
        let needed = pow(peak / base, 1 / Double(weeks)) - 1
        return needed.clamped(to: BuildLimits.minGrowth ... BuildLimits.maxGrowth)
    }

    /// One building week on: `base` grown by `rate`, never past the peak, and never down if it's already over it.
    static func grow(_ base: Double, by rate: Double, to peak: Double) -> Double {
        guard base < peak else { return base }
        return min(peak, base * (1 + rate))
    }

    /// The week a fixed growth reaches `peak`, with the easy weeks in between, counting past the goal week.
    static func weekReaching(_ peak: Double, from base: Double, rate: Double, first: Int, schedule: EasyWeekSchedule) -> Int? {
        guard peak > 0 else { return nil }
        if base.reachesPeak(peak) { return 0 }
        guard base > 0 else { return nil }
        var current = base
        for number in first ..< first + 520 where !schedule.isEasy(number) {
            current *= 1 + rate
            if current.reachesPeak(peak) { return number }
        }
        return nil
    }
}

// MARK: Splitting a week

/// What a planned run is.
enum BuildSessionKind: String, Codable, Hashable {
    case easy
    case long
    /// The goal event, on the goal date.
    case event

    var name: String {
        switch self {
        case .easy: "Easy run"
        case .long: "Long run"
        case .event: "Event day"
        }
    }
}

extension BuildPlanner {
    /// Shares in running order, starting at the chosen long run and wrapping to the next week.
    static func shares(runs: Int) -> [Double] {
        switch runs {
        case 0: return []
        case 1: return [1]
        case 2: return [0.6, 0.4]
        case 3: return [0.5, 0.2, 0.3]
        case 4: return [0.5, 0.1, 0.2, 0.2]
        default:
            let easy = 1 / Double(runs + 1)
            return [2 * easy] + Array(repeating: easy, count: runs - 1)
        }
    }

    static func allocation(_ settings: BuildSettings) -> [Weekday: Double] {
        let days = (0..<7).map { settings.longDay.adding($0) }.filter(settings.runDays.contains)
        return Dictionary(uniqueKeysWithValues: zip(days, shares(runs: days.count)))
    }

    /// The run days of week `number` from `from` on, in order.
    static func runDates(week number: Int, planCalendar: PlanCalendar, runDays: [Weekday], from: Date, calendar: Calendar) -> [Date] {
        let start = planCalendar.start(of: number, calendar: calendar)
        let earliest = calendar.startOfDay(for: from)
        return (0 ..< 7).compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: offset, to: start), day >= earliest,
                  runDays.contains(Weekday(of: day, calendar: calendar)) else { return nil }
            return day
        }
    }

    /// The runs that get a share of `meters`: all of them, or as many as can be at least the shortest run, the long
    /// run first and then the earliest. None when what's left is under half the shortest run.
    static func keptRuns(_ meters: Double, runs: Int, longIndex: Int?) -> Set<Int> {
        let fit = meters < BuildLimits.shortestRunMeters / 2 ? 0 : max(1, Int(meters / BuildLimits.shortestRunMeters))
        guard fit < runs else { return Set(0 ..< runs) }
        let order = (longIndex.map { [$0] } ?? []) + (0 ..< runs).filter { $0 != longIndex }
        return Set(order.prefix(fit))
    }
}

extension BuildPlanner {
    /// No training long run is longer than `BuildLimits.longRunMaxMeters`. What it would be past that goes on the run
    /// after it (the next one that's still planned), so a long goal is trained as a long run and a second day on tired
    /// legs, not one all-day run. Race day is the exception, and it isn't a long run here.
    static func capLongRun(_ sessions: inout [BuildSession], calendar: Calendar) {
        for index in sessions.indices where sessions[index].status.isPlanned { sessions[index].followsLongRun = nil }
        guard let longIndex = sessions.indices.first(where: { sessions[$0].kind == .long && sessions[$0].isToDo }) else { return }
        let long = sessions[longIndex]
        guard long.target.meters > BuildLimits.longRunMaxMeters else { return }
        let others = sessions.indices.filter { sessions[$0].kind == .easy && sessions[$0].status.isPlanned }
        let after = others.filter { sessions[$0].date > long.date }.min { sessions[$0].date < sessions[$1].date }
        let before = others.filter { sessions[$0].date < long.date }.max { sessions[$0].date < sessions[$1].date }
        guard let carrier = after ?? before else { return }
        // The run that carries it never ends up longer than the long run: with too few run days for the week, the
        // long run keeps what's left.
        let room = max(0, BuildLimits.longRunMaxMeters - sessions[carrier].target.meters)
        let excess = min(long.target.meters - BuildLimits.longRunMaxMeters, room)
        guard excess > 0 else { return }
        let climb = long.target.climb * excess / long.target.meters
        sessions[longIndex].target = WeekVolume(meters: long.target.meters - excess, climb: long.target.climb - climb)
        let carried = sessions[carrier].target
        sessions[carrier].target = WeekVolume(meters: carried.meters + excess, climb: carried.climb + climb)
        let days = calendar.dateComponents([.day], from: long.date, to: sessions[carrier].date).day
        sessions[carrier].followsLongRun = days == 1 ? true : nil
    }
}
