//
//  SpeedSessions.swift
//  Wind Run
//

import Foundation

/// A kind of run in a Speed plan.
enum SpeedSessionKind: String, Codable, CaseIterable, Hashable {
    case easy
    case long
    /// An easy run with strides at the end.
    case strides
    case hills
    /// Threshold reps with short jogs.
    case threshold
    /// Continuous threshold.
    case tempo
    case vo2max
    /// 30 seconds quick, 30 seconds easy, in sets.
    case shortReps
    /// Reps at race pace.
    case racePace
    /// A long run with a stretch at marathon pace.
    case marathonPace
    /// The end-of-block test.
    case test
    /// The first week's trial when there's no time at the distance yet.
    case benchmark
    case race

    /// A quality session: one that counts toward the week's one or two hard days.
    var isQuality: Bool {
        switch self {
        case .easy, .long, .strides: false
        default: true
        }
    }

    var title: String {
        switch self {
        case .easy: "Easy"
        case .long: "Long run"
        case .strides: "Easy + strides"
        case .hills: "Hills"
        case .threshold: "Threshold"
        case .tempo: "Tempo"
        case .vo2max: "VO2max"
        case .shortReps: "Short reps"
        case .racePace: "Race pace"
        case .marathonPace: "Marathon pace long run"
        case .test: "Time trial"
        case .benchmark: "Speed trial"
        case .race: "Race"
        }
    }

    /// One line on why it's in the plan.
    var why: String {
        switch self {
        case .easy: "Easy running builds the engine everything else runs on. Full sentences, no rush."
        case .long: "Builds the endurance to hold your pace to the end."
        case .strides: "Short, quick, relaxed strides keep your legs quick without tiring you."
        case .hills: "Short hill reps build strength and a more efficient stride."
        case .threshold: "Raises the pace you can hold for about an hour. Comfortably hard: short phrases."
        case .tempo: "One steady block at threshold pace, for holding a strong pace for longer."
        case .vo2max: "Raises the top speed you can hold. Hard but steady: a few words at a time."
        case .shortReps: "Quick 30-second reps sharpen speed with little fatigue."
        case .racePace: "Teaches your body and head the pace of the race."
        case .marathonPace: "Practises marathon pace on tired legs, late in a long run."
        case .test: "Shows how far you've come and sets your paces for the next block."
        case .benchmark: "We don't have a time from you at this distance yet, so this trial sets your paces."
        case .race: "Race day. Start at plan pace, never faster."
        }
    }
}

/// One step of a session.
struct SpeedStep: Codable, Hashable {
    enum Kind: String, Codable, Hashable {
        case warmUp, work, recover, coolDown, steady
    }

    var kind: Kind
    /// Seconds, or nil when the step is a distance.
    var seconds: TimeInterval?
    /// Meters, or nil when the step is a time.
    var meters: Double?
    /// Target pace in seconds per kilometer, fastest to slowest; nil for effort-only steps.
    var pace: ClosedRange<Double>?
    /// How it should feel, for steps judged by effort.
    var effort: String?

    static func time(_ kind: Kind, _ seconds: TimeInterval, pace: ClosedRange<Double>? = nil, effort: String? = nil) -> SpeedStep {
        SpeedStep(kind: kind, seconds: seconds, meters: nil, pace: pace, effort: effort)
    }

    static func distance(_ kind: Kind, _ meters: Double, pace: ClosedRange<Double>? = nil, effort: String? = nil) -> SpeedStep {
        SpeedStep(kind: kind, seconds: nil, meters: meters, pace: pace, effort: effort)
    }
}

/// A block of steps run `repeats` times, such as 5 × (3 min hard, 2 min jog).
struct SpeedStepGroup: Codable, Hashable {
    var repeats: Int
    var steps: [SpeedStep]
}

/// A planned session: its kind, the ladder rung it's on, and its steps.
struct SpeedWorkout: Codable, Hashable {
    var kind: SpeedSessionKind
    /// From 0 at the bottom of the kind's ladder.
    var rung: Int
    var groups: [SpeedStepGroup]

    /// Minutes of work at quality pace, which `SpeedLadder.maxWorkSeconds` caps.
    var workSeconds: TimeInterval {
        groups.reduce(0) { total, group in
            total + Double(group.repeats) * group.steps.filter { $0.kind == .work }.reduce(0) { $0 + ($1.seconds ?? 0) }
        }
    }
}

/// The ladders each session kind climbs, one rung per building week (plan doc, "Session ladders"; T03 R7-R9).
enum SpeedLadder {
    /// Warm-up and cool-down for every quality session.
    static let warmUpSeconds: TimeInterval = 12 * 60
    static let coolDownSeconds: TimeInterval = 10 * 60
    /// The most quality-pace work in one VO2max session (T03 hard limit 3).
    static let maxVO2maxWorkSeconds: TimeInterval = 20 * 60

    /// (repeats, work seconds, recovery seconds) for each rung of the timed rep ladders.
    static func reps(_ kind: SpeedSessionKind) -> [(repeats: Int, work: TimeInterval, recover: TimeInterval)] {
        switch kind {
        case .strides: [(4, 15, 60), (5, 15, 60), (6, 15, 60), (6, 20, 60)]
        case .hills: [(6, 30, 60), (8, 30, 60), (6, 45, 90), (8, 45, 90), (6, 60, 120), (8, 60, 120)]
        case .threshold: [(3, 300, 60), (4, 300, 60), (3, 420, 75), (4, 360, 75), (3, 480, 90), (4, 480, 90)]
        case .vo2max: [(5, 120, 120), (6, 120, 120), (4, 180, 150), (5, 180, 150), (6, 180, 150), (5, 240, 180)]
        default: []
        }
    }

    /// Continuous tempo minutes by rung.
    static let tempoMinutes: [Double] = [15, 18, 20, 22, 25]
    /// Short reps: sets of 30/30s, 3 minutes easy between sets.
    static let shortRepSets: [(sets: Int, reps: Int)] = [(2, 6), (2, 8), (3, 6), (3, 8)]
    /// Marathon pace inside the long run, km by rung.
    static let marathonPaceKilometers: [Double] = [5, 8, 10, 12, 14, 16]

    /// Race-pace reps by distance: (repeats, meters) by rung.
    static func racePaceReps(_ distance: SpeedDistance) -> [(repeats: Int, meters: Double)] {
        switch distance {
        case .fiveK: [(5, 400), (6, 600), (5, 800), (4, 1_000), (5, 1_000)]
        case .tenK: [(4, 1_000), (5, 1_000), (4, 1_500), (3, 2_000), (4, 2_000), (5, 2_000)]
        case .halfMarathon: [(3, 3_000), (4, 3_000), (3, 4_000), (2, 5_000), (3, 5_000)]
        case .marathon: [(3, 3_000), (2, 5_000), (3, 5_000)]
        }
    }

    /// How many rungs a kind's ladder has; 1 for sessions without one.
    static func rungCount(_ kind: SpeedSessionKind, distance: SpeedDistance) -> Int {
        switch kind {
        case .strides, .hills, .threshold, .vo2max: reps(kind).count
        case .tempo: tempoMinutes.count
        case .shortReps: shortRepSets.count
        case .racePace: racePaceReps(distance).count
        case .marathonPace: marathonPaceKilometers.count
        default: 1
        }
    }

    /// The session for `kind` on `rung` (held at the top of the ladder), with paces from `paces`. With no paces yet
    /// (before the week 1 speed trial), steps go by effort alone.
    static func workout(_ kind: SpeedSessionKind, rung: Int, distance: SpeedDistance, paces: TrainingPaces?, goalPace: Bool = false) -> SpeedWorkout {
        let top = rungCount(kind, distance: distance) - 1
        let rung = rung.clamped(to: 0 ... max(0, top))
        let warmUp = SpeedStepGroup(repeats: 1, steps: [.time(.warmUp, warmUpSeconds, effort: "Easy")])
        let coolDown = SpeedStepGroup(repeats: 1, steps: [.time(.coolDown, coolDownSeconds, effort: "Easy")])
        let jog = "Easy jog"
        func timed(_ pace: ClosedRange<Double>?, effort: String) -> SpeedWorkout {
            let ladder = reps(kind)[rung]
            let main = SpeedStepGroup(repeats: ladder.repeats, steps: [
                .time(.work, ladder.work, pace: pace, effort: effort),
                .time(.recover, ladder.recover, effort: jog),
            ])
            return SpeedWorkout(kind: kind, rung: rung, groups: [warmUp, main, coolDown])
        }
        switch kind {
        case .strides:
            let ladder = reps(.strides)[rung]
            return SpeedWorkout(kind: kind, rung: rung, groups: [
                SpeedStepGroup(repeats: 1, steps: [.time(.steady, 25 * 60, effort: "Easy")]),
                SpeedStepGroup(repeats: ladder.repeats, steps: [
                    .time(.work, ladder.work, effort: "Quick and relaxed"),
                    .time(.recover, ladder.recover, effort: "Walk or jog"),
                ]),
            ])
        case .hills:
            return timed(nil, effort: "Hard but controlled, up a 5 to 10% hill")
        case .threshold:
            return timed(paces?.threshold, effort: "Comfortably hard: short phrases")
        case .vo2max:
            return timed(paces?.vo2max, effort: "Hard but steady: a few words")
        case .tempo:
            let main = SpeedStepGroup(repeats: 1, steps: [.time(.work, tempoMinutes[rung] * 60, pace: paces?.threshold, effort: "Comfortably hard")])
            return SpeedWorkout(kind: kind, rung: rung, groups: [warmUp, main, coolDown])
        case .shortReps:
            let ladder = shortRepSets[rung]
            var groups = [warmUp]
            for set in 0 ..< ladder.sets {
                groups.append(SpeedStepGroup(repeats: ladder.reps, steps: [
                    .time(.work, 30, pace: paces?.shortReps, effort: "Quick"),
                    .time(.recover, 30, effort: jog),
                ]))
                if set < ladder.sets - 1 {
                    groups.append(SpeedStepGroup(repeats: 1, steps: [.time(.recover, 180, effort: jog)]))
                }
            }
            groups.append(coolDown)
            return SpeedWorkout(kind: kind, rung: rung, groups: groups)
        case .racePace:
            let ladder = racePaceReps(distance)[rung]
            let pace = goalPace ? paces.map { $0.goal * 0.99 ... $0.goal * 1.01 } : paces?.racePace
            // Recovery about a third of the rep's time, at least a minute. 6:00 per km stands in before there's a pace.
            let recover = max(60, (ladder.meters / 1_000 * (paces?.race ?? 360) / 3).rounded())
            let main = SpeedStepGroup(repeats: ladder.repeats, steps: [
                .distance(.work, ladder.meters, pace: pace, effort: "Race effort, even"),
                .time(.recover, recover, effort: jog),
            ])
            return SpeedWorkout(kind: kind, rung: rung, groups: [warmUp, main, coolDown])
        case .marathonPace:
            let pace = goalPace ? paces.map { $0.goal * 0.99 ... $0.goal * 1.01 } : paces?.racePace
            return SpeedWorkout(kind: kind, rung: rung, groups: [
                SpeedStepGroup(repeats: 1, steps: [.distance(.steady, 8_000, pace: paces?.easy, effort: "Easy")]),
                SpeedStepGroup(repeats: 1, steps: [.distance(.work, marathonPaceKilometers[rung] * 1_000, pace: pace, effort: "Marathon pace")]),
            ])
        case .test:
            return trial(meters: distance.testMeters, kind: .test, rung: rung)
        case .benchmark:
            return trial(meters: distance.benchmarkMeters, kind: .benchmark, rung: rung)
        case .race:
            return SpeedWorkout(kind: kind, rung: 0, groups: [
                SpeedStepGroup(repeats: 1, steps: [.distance(.work, distance.meters, pace: paces?.racePace, effort: "Even, start at plan pace")]),
            ])
        case .easy, .long:
            return SpeedWorkout(kind: kind, rung: 0, groups: [
                SpeedStepGroup(repeats: 1, steps: [.time(.steady, 30 * 60, pace: paces?.easy, effort: "Easy: full sentences")]),
            ])
        }
    }

    /// A trial: warm up, run the distance as fast as you can hold evenly, cool down.
    private static func trial(meters: Double, kind: SpeedSessionKind, rung: Int) -> SpeedWorkout {
        SpeedWorkout(kind: kind, rung: rung, groups: [
            SpeedStepGroup(repeats: 1, steps: [.time(.warmUp, warmUpSeconds, effort: "Easy, with 4 strides")]),
            SpeedStepGroup(repeats: 1, steps: [.distance(.work, meters, effort: "Your best even effort. Start steady.")]),
            SpeedStepGroup(repeats: 1, steps: [.time(.coolDown, coolDownSeconds, effort: "Easy")]),
        ])
    }
}

extension SpeedWorkout {
    /// About how far the whole session runs: distance steps as they are, timed steps at their pace, or at
    /// `easyPace` (seconds per km) when they have none.
    func estimatedMeters(easyPace: Double) -> Double {
        groups.reduce(0) { total, group in
            total + Double(group.repeats) * group.steps.reduce(0) { sum, step in
                if let meters = step.meters { return sum + meters }
                guard let seconds = step.seconds else { return sum }
                let pace = step.pace.map { ($0.lowerBound + $0.upperBound) / 2 } ?? easyPace
                return sum + seconds / max(pace, 1) * 1_000
            }
        }
    }

    /// The pace of the first step at work, which the workout's target pace follows.
    var mainPace: ClosedRange<Double>? {
        groups.lazy.flatMap(\.steps).first { $0.kind == .work && $0.pace != nil }?.pace
    }

    /// The same text for the same session on every device and launch, so its steps are only rebuilt when they
    /// change: the kind, the rung and each step's goal and pace to the whole second.
    var signature: String {
        let steps = groups.map { group in
            "\(group.repeats)x[" + group.steps.map { step in
                let goal = step.seconds.map { "t\(Int($0.rounded()))" } ?? step.meters.map { "m\(Int($0.rounded()))" } ?? "open"
                let pace = step.pace.map { "\(Int($0.lowerBound.rounded()))-\(Int($0.upperBound.rounded()))" } ?? "-"
                return "\(step.kind.rawValue):\(goal):\(pace)"
            }.joined(separator: ",") + "]"
        }
        return "speed-\(kind.rawValue)-\(rung)-" + steps.joined(separator: ";")
    }
}

extension SpeedStep.Kind {
    /// The step kind a workout's step is saved as. An easy stretch counts as the warm-up when it opens the session.
    func intervalKind(first: Bool) -> IntervalStepKind {
        switch self {
        case .warmUp: .warmup
        case .work: .work
        case .recover: .recovery
        case .coolDown: .cooldown
        case .steady: first ? .warmup : .recovery
        }
    }
}
