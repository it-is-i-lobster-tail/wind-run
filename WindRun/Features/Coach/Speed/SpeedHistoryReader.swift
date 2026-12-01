//
//  SpeedHistoryReader.swift
//  Wind Run
//

import Foundation
import SwiftData

/// What the Speed setup reads from the runner's Wind Run runs: their best times lately (for the time now), their
/// longest run (has the distance been covered?), and how long and how hard they've been running (for how quickly
/// they usually get faster). Nothing is kept but the answers the setup fills in.
@MainActor
enum SpeedHistoryReader {
    struct History: Equatable {
        /// The best time at each standard distance from 2 miles up, over the last 6 months.
        var efforts: [SpeedEffort]
        /// The longest run in the last 12 months, in meters.
        var longestMeters: Double
        var monthsRunning: Int
        /// Runs in the last 12 weeks that followed a workout with steps, such as intervals.
        var hardRunsLast12Weeks: Int

        static let empty = History(efforts: [], longestMeters: 0, monthsRunning: 0, hardRunsLast12Weeks: 0)

        var level: SpeedRunnerLevel {
            SpeedRunnerLevel.infer(monthsRunning: monthsRunning, hardRunsLast12Weeks: hardRunsLast12Weeks)
        }

        /// The best effort at the distance itself, if there is one.
        func effort(at distance: SpeedDistance) -> SpeedEffort? {
            efforts.first { abs($0.meters - distance.meters) < 1 }
        }
    }

    /// Best times count from this distance up: GPS is rough on shorter ones, and a mile says little about a marathon.
    static let shortestEffort = 3_000.0
    static let effortMonths = 6

    static func read(in context: ModelContext, now: Date = .now, calendar: Calendar = .current) async -> History {
        let descriptor = FetchDescriptor<Run>(predicate: #Predicate { $0.endDateValue != nil }, sortBy: [SortDescriptor(\.startDateValue)])
        let runs = ((try? context.fetch(descriptor)) ?? []).filter { $0.status == .complete && $0.sport.isRun }
        guard let first = runs.first else { return .empty }
        let effortSince = calendar.date(byAdding: .month, value: -effortMonths, to: now) ?? now
        let yearAgo = calendar.date(byAdding: .year, value: -1, to: now) ?? now
        let hardSince = calendar.date(byAdding: .day, value: -84, to: now) ?? now
        let recent = runs.filter { $0.startDate >= effortSince }
        await WorkoutSearchIndex.shared.update(for: recent)

        var best: [Int: SpeedEffort] = [:]
        for run in recent {
            let inside = WorkoutSearchIndex.shared.facts[run.runID]?.bestEfforts ?? [:]
            for target in WorkoutSearchEfforts.distances where target >= shortestEffort {
                let key = WorkoutSearchEfforts.key(target)
                var seconds = inside[key]
                // A treadmill run or one with no route stands for a distance it ran, up to 5% over.
                if seconds == nil, run.distanceMeters >= target, run.distanceMeters <= target * 1.05, run.activeDuration() > 0 {
                    seconds = run.activeDuration()
                }
                guard let seconds, seconds > 0 else { continue }
                if best[key].map({ seconds < $0.seconds }) ?? true {
                    best[key] = SpeedEffort(meters: target, seconds: seconds, date: run.startDate)
                }
            }
        }
        let longest = runs.filter { $0.startDate >= yearAgo }.map(\.distanceMeters).max() ?? 0
        let months = calendar.dateComponents([.month], from: first.startDate, to: now).month ?? 0
        let hard = runs.filter { $0.startDate >= hardSince && $0.intervalPlan != nil }.count
        return History(
            efforts: best.values.sorted { $0.meters < $1.meters },
            longestMeters: longest,
            monthsRunning: max(0, months),
            hardRunsLast12Weeks: hard
        )
    }
}
