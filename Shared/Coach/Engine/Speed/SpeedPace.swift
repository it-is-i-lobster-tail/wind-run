//
//  SpeedPace.swift
//  Wind Run
//

import Foundation

/// A best time over a distance, from a race, a test or a stretch inside a recorded run.
struct SpeedEffort: Codable, Hashable {
    var meters: Double
    var seconds: TimeInterval
    var date: Date

    /// Seconds per kilometer.
    var pace: Double { meters > 0 ? seconds / (meters / 1_000) : 0 }
}

/// Times across distances and the paces training uses, all from what the runner can do now, never from the goal
/// (T05 R10). Paces are seconds per kilometer; ranges run from faster to slower.
enum SpeedPace {
    /// Riegel's exponent for predicting `distance` from a shorter or longer effort (T05 R4): 1.07 up to the half,
    /// 1.12 for the marathon, and slower for a first half (1.10) or first marathon (1.15).
    static func exponent(for distance: SpeedDistance, firstTime: Bool = false) -> Double {
        switch distance {
        case .fiveK, .tenK: 1.07
        case .halfMarathon: firstTime ? 1.10 : 1.07
        case .marathon: firstTime ? 1.15 : 1.12
        }
    }

    /// The range a runner's own exponent is kept in (T05 R4).
    static let personalExponentRange: ClosedRange<Double> = 1.04 ... 1.20

    /// The time for `meters` from an effort over another distance: time × (meters ÷ effort meters) ^ exponent.
    static func predict(_ effort: SpeedEffort, to meters: Double, exponent: Double) -> TimeInterval {
        guard effort.meters > 0, effort.seconds > 0, meters > 0 else { return 0 }
        return effort.seconds * pow(meters / effort.meters, exponent)
    }

    /// The runner's own exponent, fitted on a log-log line through efforts at three or more distances at least
    /// twice as far apart as the shortest; nil with less. Kept inside `personalExponentRange`.
    static func personalExponent(_ efforts: [SpeedEffort]) -> Double? {
        let usable = efforts.filter { $0.meters > 0 && $0.seconds > 0 }
        guard Set(usable.map { Int($0.meters.rounded()) }).count >= 3,
              let shortest = usable.map(\.meters).min(), let longest = usable.map(\.meters).max(),
              longest >= shortest * 2 else { return nil }
        let xs = usable.map { log($0.meters) }
        let ys = usable.map { log($0.seconds) }
        let meanX = xs.reduce(0, +) / Double(xs.count)
        let meanY = ys.reduce(0, +) / Double(ys.count)
        let sxx = xs.reduce(0) { $0 + ($1 - meanX) * ($1 - meanX) }
        guard sxx > 0 else { return nil }
        let sxy = zip(xs, ys).reduce(0) { $0 + ($1.0 - meanX) * ($1.1 - meanY) }
        return (sxy / sxx).clamped(to: personalExponentRange)
    }

    /// The exponent to plan with: the textbook one, or the mean of it and the runner's own when there is one, never
    /// faster than the textbook one for a marathon and never under 1.06 up to the half (T05 R4).
    static func planningExponent(for distance: SpeedDistance, efforts: [SpeedEffort], firstTime: Bool = false) -> Double {
        let standard = exponent(for: distance, firstTime: firstTime)
        guard let personal = personalExponent(efforts) else { return standard }
        let mean = (standard + personal) / 2
        return distance == .marathon ? max(standard, mean) : max(1.06, mean)
    }

    /// The runner's time now for `distance`: the best prediction from their efforts (an effort at the distance itself
    /// counts as it is). Nil with no efforts, which makes week 1 a benchmark week.
    static func currentTime(for distance: SpeedDistance, efforts: [SpeedEffort], firstTime: Bool = false) -> TimeInterval? {
        let k = planningExponent(for: distance, efforts: efforts, firstTime: firstTime)
        return efforts
            .map { predict($0, to: distance.meters, exponent: k) }
            .filter { $0 > 0 }
            .min()
    }

    /// How much faster the target is than now, as a share: (now − target) ÷ now. Negative when the target is slower.
    static func improvement(now: TimeInterval, target: TimeInterval) -> Double {
        guard now > 0 else { return 0 }
        return (now - target) / now
    }
}

/// The paces a plan's sessions use, from the runner's time now at their distance.
struct TrainingPaces: Codable, Hashable {
    /// Predicted 5K pace now: VO2max reps run at it.
    var fiveK: Double
    /// About 1-hour race pace: threshold runs 2-3% slower than it.
    var hour: Double
    /// Pace now at the plan's race distance.
    var race: Double
    /// Goal pace at the race distance.
    var goal: Double

    /// Threshold: 1-hour race pace plus 2 to 3% (T05 R11).
    var threshold: ClosedRange<Double> { hour * 1.02 ... hour * 1.03 }
    /// VO2max reps: 5K pace, give or take 1.5%.
    var vo2max: ClosedRange<Double> { fiveK * 0.985 ... fiveK * 1.015 }
    /// Short reps (30/30s): a touch quicker than 5K pace.
    var shortReps: ClosedRange<Double> { fiveK * 0.96 ... fiveK * 0.99 }
    /// Easy: 5K pace × 1.28 to 1.40, a guide only; easy is by feel (T05 R10).
    var easy: ClosedRange<Double> { fiveK * 1.28 ... fiveK * 1.40 }
    /// Race-pace reps: pace now, give or take 1%.
    var racePace: ClosedRange<Double> { race * 0.99 ... race * 1.01 }

    /// The paces from a time now at `distance` and a target, with `exponent` to move between distances.
    init(now: TimeInterval, target: TimeInterval, distance: SpeedDistance, exponent: Double) {
        let anchor = SpeedEffort(meters: distance.meters, seconds: now, date: .distantPast)
        fiveK = SpeedPace.predict(anchor, to: 5_000, exponent: exponent) / 5
        // The distance run in an hour at this level, then its pace.
        let hourMeters = distance.meters * pow(3_600 / max(now, 1), 1 / exponent)
        hour = 3_600 / (hourMeters / 1_000)
        race = now / (distance.meters / 1_000)
        goal = target / (distance.meters / 1_000)
    }

    /// Goal pace is used in race-pace work only once it's within one block's typical gain of now (T05 R10).
    func usesGoalPace(level: SpeedRunnerLevel) -> Bool {
        let gain = (race - goal) / race
        return gain <= level.firstBlockGain.upperBound
    }

    /// Paces moved up after a faster test, race or best effort, by at most 2% per 2 weeks (T05 R12).
    static func raised(from old: TimeInterval, to new: TimeInterval, daysSinceLastRaise: Int) -> TimeInterval {
        guard new < old else { return old }
        let fortnights = max(1, daysSinceLastRaise / 14)
        let floor = old * pow(0.98, Double(fortnights))
        return max(new, floor)
    }
}

/// How quickly a runner usually gets faster, from their history (plan doc, "How long it usually takes"; T05 R8 from
/// Rosenblat 2021 and García-Pinillos 2017).
enum SpeedRunnerLevel: String, Codable, CaseIterable, Hashable {
    /// Under a year of regular running, or no fast running yet.
    case newer
    /// A year or more, some fast running.
    case regular
    /// Two years or more with regular fast running.
    case trained

    /// The share faster the first 8-week block usually brings, low to high.
    var firstBlockGain: ClosedRange<Double> {
        switch self {
        case .newer: 0.04 ... 0.06
        case .regular: 0.02 ... 0.04
        case .trained: 0.01 ... 0.02
        }
    }

    /// The gain block `number` (from 1) usually brings at the middle (`fast` false) or top of the range: the second
    /// block half the first, and every later one a quarter, about 10-16%, 6-8% and 3-4% a year at the middle.
    func blockGain(_ number: Int, fast: Bool = false) -> Double {
        let range = firstBlockGain
        let first = fast ? range.upperBound : (range.lowerBound + range.upperBound) / 2
        switch number {
        case ...1: return first
        case 2: return first / 2
        default: return first / 4
        }
    }

    /// The runner's level from their running: months since their first run, and how many runs in the last
    /// 12 weeks held a hard effort.
    static func infer(monthsRunning: Int, hardRunsLast12Weeks: Int) -> SpeedRunnerLevel {
        if monthsRunning < 12 || hardRunsLast12Weeks == 0 { return .newer }
        if monthsRunning >= 24 && hardRunsLast12Weeks >= 6 { return .trained }
        return .regular
    }

    /// The 8-week blocks a gain usually takes: typical at the middle of the range, quickest at the top. Gains compound
    /// (each block's share comes off the time it starts from). Nil past `maxBlocks`, which reads as "more than a year";
    /// 0 when the target isn't faster.
    func blocksNeeded(for improvement: Double, fast: Bool = false, maxBlocks: Int = 12) -> Int? {
        guard improvement > 0 else { return 0 }
        var remaining = 1.0
        for block in 1 ... maxBlocks {
            remaining *= 1 - blockGain(block, fast: fast)
            if 1 - remaining >= improvement - 1e-9 { return block }
        }
        return nil
    }
}
