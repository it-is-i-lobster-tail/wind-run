//
//  SpeedBlock.swift
//  Wind Run
//

import Foundation

/// What a plan week is for.
enum SpeedWeekKind: String, Codable, Hashable {
    /// Week 1 when there's no time at the distance yet: easy runs and one speed trial.
    case benchmark
    case build
    /// Week 4 of a block: lighter, strides only.
    case easy
    /// Week 8 of a block: lighter, ending in a time trial.
    case test
    /// The weeks before race day, race week included.
    case taper
}

/// One week's outline: its kind and the quality sessions in it, in the order they fall.
struct SpeedWeekOutline: Codable, Hashable {
    var number: Int
    var kind: SpeedWeekKind
    /// 1-based week inside its 8-week block, nil in taper weeks.
    var weekInBlock: Int?
    var block: Int
    var quality: [SpeedSessionKind]
    /// True for the last weeks before a race date, when race-pace work takes a slot.
    var raceSpecific: Bool
}

/// The weeks of a Speed plan (plan doc, "The progression model"): 8-week blocks with week 4 easy and week 8 easy plus
/// a test, one quality session a week on 3 run days and two on 4 or more, distance-specific rotation, race-pace work in
/// the last weeks before a race and a taper. With no race date the plan is one block (the owner, 2026-11-30).
enum SpeedBlockPlanner {
    static let blockWeeks = 8
    /// Weeks before the taper that carry race-pace work, at most.
    static let raceSpecificWeeks = 6

    /// Quality sessions in a building week: 2 run days give one every other building week, 3 give one, and 4 or more
    /// give two from the second block (one in the first).
    static func qualitySlots(runDays: Int, block: Int, buildWeekIndex: Int) -> Int {
        switch runDays {
        case ...1: 0
        case 2: buildWeekIndex.isMultiple(of: 2) ? 1 : 0
        case 3: 1
        default: block >= 2 ? 2 : 1
        }
    }

    /// The week outlines for a plan of `totalWeeks` (one block when there's no race date), starting at week
    /// `firstWeekNumber` so a plan handed over from the distance coach keeps its count.
    static func outline(
        distance: SpeedDistance,
        runDays: Int,
        hasRaceDate: Bool,
        totalWeeks: Int,
        needsBenchmark: Bool,
        firstWeekNumber: Int = 1
    ) -> [SpeedWeekOutline] {
        let weeks = hasRaceDate ? max(1, totalWeeks) : blockWeeks
        let taper = hasRaceDate ? min(distance.taperWeeks, weeks) : 0
        let training = weeks - taper
        var result: [SpeedWeekOutline] = []
        var buildWeekIndex = 0
        for index in 0 ..< weeks {
            let number = firstWeekNumber + index
            let block = index / blockWeeks + 1
            if index >= training {
                // Taper: the first taper week of a longer taper keeps a short race-pace session; race week has none.
                let isRaceWeek = index == weeks - 1
                let quality: [SpeedSessionKind] = isRaceWeek ? [.race] : [.racePace]
                result.append(SpeedWeekOutline(number: number, kind: .taper, weekInBlock: nil, block: block, quality: quality, raceSpecific: true))
                continue
            }
            let weekInBlock = index % blockWeeks + 1
            let kind: SpeedWeekKind
            if index == 0 && needsBenchmark {
                kind = .benchmark
            } else if weekInBlock == 4 {
                kind = .easy
            } else if weekInBlock == 8 {
                kind = .test
            } else {
                kind = .build
            }
            let raceSpecific = hasRaceDate && index >= training - raceSpecificWeeks
            var quality: [SpeedSessionKind]
            switch kind {
            case .benchmark: quality = [.benchmark]
            case .easy: quality = []
            case .test: quality = [.test]
            case .taper: quality = []
            case .build:
                let slots = qualitySlots(runDays: runDays, block: block, buildWeekIndex: buildWeekIndex)
                quality = Array(rotation(distance: distance, block: block, buildWeekIndex: buildWeekIndex, raceSpecific: raceSpecific).prefix(slots))
                buildWeekIndex += 1
            }
            result.append(SpeedWeekOutline(number: number, kind: kind, weekInBlock: weekInBlock, block: block, quality: quality, raceSpecific: raceSpecific))
        }
        return result
    }

    /// The quality sessions a building week would hold, first slot first (plan doc, "What each distance emphasises"):
    /// 5K leads with VO2max, 10K alternates threshold and VO2max, the half and marathon lead with threshold. The first
    /// block's second slot is hills. In race-specific weeks race pace takes the first slot, and for a marathon that's
    /// marathon pace inside the long run, with threshold second.
    static func rotation(distance: SpeedDistance, block: Int, buildWeekIndex: Int, raceSpecific: Bool) -> [SpeedSessionKind] {
        let odd = !buildWeekIndex.isMultiple(of: 2)
        var slots: [SpeedSessionKind]
        switch distance {
        case .fiveK:
            slots = [odd ? .shortReps : .vo2max, block == 1 ? .hills : .threshold]
        case .tenK:
            slots = [odd ? .vo2max : .threshold, block == 1 ? .hills : (odd ? .threshold : .vo2max)]
        case .halfMarathon:
            slots = [.threshold, block == 1 ? .hills : (odd ? .vo2max : .hills)]
        case .marathon:
            slots = [buildWeekIndex >= 3 && odd ? .tempo : .threshold, block == 1 ? .hills : .marathonPace]
        }
        if raceSpecific {
            if distance == .marathon {
                slots = [.marathonPace, .threshold]
            } else {
                slots = [.racePace, slots[0]]
            }
        }
        return slots
    }

    /// The ladder rung each quality session lands on: one up for each earlier building week that ran the same kind,
    /// so a ladder climbs only when it's used.
    static func rungs(_ outline: [SpeedWeekOutline]) -> [Int: [SpeedSessionKind: Int]] {
        var seen: [SpeedSessionKind: Int] = [:]
        var result: [Int: [SpeedSessionKind: Int]] = [:]
        for week in outline {
            var rungs: [SpeedSessionKind: Int] = [:]
            for kind in week.quality {
                let count = seen[kind, default: 0]
                // Taper race-pace work drops back two rungs: half the reps (T04 R8).
                rungs[kind] = week.kind == .taper ? max(0, count - 2) : count
                if week.kind == .build { seen[kind] = count + 1 }
            }
            result[week.number] = rungs
        }
        return result
    }

    /// Plan weeks from `start` to the race week, counting the race week: whole weeks to the race day, at least one.
    static func weeks(from start: Date, to race: Date, calendar: Calendar) -> Int {
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: start), to: calendar.startOfDay(for: race)).day ?? 0
        return max(1, days / 7 + 1)
    }
}

/// When to suggest moving a Speed plan over to the distance coach (the owner, 2026-11-30): two weeks or more into a plan
/// that's still building toward the distance, with under 80% of the planned long-run distance run.
enum SpeedHandoff {
    static let checkAfterWeeks = 2
    static let doneShare = 0.8

    static func suggestsDistanceCoach(weeksIn: Int, plannedLongMeters: Double, doneLongMeters: Double, stillBuildingDistance: Bool, declined: Bool) -> Bool {
        guard stillBuildingDistance, !declined, weeksIn >= checkAfterWeeks, plannedLongMeters > 0 else { return false }
        return doneLongMeters / plannedLongMeters < doneShare
    }
}
