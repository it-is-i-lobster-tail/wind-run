#if DEBUG
import Foundation
import SwiftData
import Testing
@testable import WindRun

@MainActor
struct ProgressComparisonTests {
    private func orderGroups(_ groups: [ProgressGroup: [Run]], completed: [Run], visits: [ComparisonVisit],
                             unit: DistanceUnit, now: Date) -> [ProgressGroup] {
        let input = RepeatWorkoutRanking(groups: groups, completed: completed, unit: unit,
                                         visitData: try! JSONEncoder().encode(visits))
        return SavedWorkoutOrder.visible(input.ranked(now: now, calendar: .current), groups: groups, unit: unit)
    }

    @Test func cachedOrderUsesLiveEligibilityAndDefersNewRanksUntilReturn() throws {
        let now = Date.now
        let sessions = [Run(startDate: now), Run(startDate: now)]
        let groups: [ProgressGroup: [Run]] = [.hiking: sessions, .free: sessions]
        var input = RepeatWorkoutRanking(groups: groups, completed: sessions, unit: .miles, visitData: Data())
        let initial = try #require(SavedWorkoutOrder.refresh(input, previous: nil, now: now, calendar: .current))
        #expect(SavedWorkoutOrder.refresh(input, previous: initial, now: now, calendar: .current) == nil)
        let visible = initial.keys
        input.visitData = try #require(ComparisonVisit.recording("hiking", in: Data(), now: now))
        let updated = try #require(SavedWorkoutOrder.refresh(input, previous: initial, now: now, calendar: .current))
        #expect(SavedWorkoutOrder.visible(visible, groups: groups, unit: .miles) == [.free, .hiking])
        #expect(SavedWorkoutOrder.visible(updated.keys, groups: groups, unit: .miles) == [.hiking, .free])
        #expect(SavedWorkoutOrder.visible(["hiking"], groups: groups, unit: .miles) == [.hiking, .free])
        #expect(SavedWorkoutOrder.visible(visible, groups: [.hiking: sessions, .free: [sessions[0]]], unit: .miles) == [.hiking])
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: now))!
        #expect(SavedWorkoutOrder.refresh(input, previous: updated, now: tomorrow, calendar: .current) != nil)
    }

    @Test func latestRefreshPersistsAcrossLaunches() async throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let cache = WorkoutOrderCache(defaults: defaults)
        let sessions = [Run(), Run()]
        var input = RepeatWorkoutRanking(groups: [.free: sessions, .hiking: sessions], completed: [],
                                         unit: .miles, visitData: Data())
        let first = cache.refresh(input)
        input.visitData = try #require(ComparisonVisit.recording("hiking", in: Data(), now: .now))
        await cache.refresh(input).value
        await first.value
        #expect(WorkoutOrderCache(defaults: defaults).saved?.keys == ["hiking", "free"])
    }

    @Test func repeatWorkoutRankingIncludesFreeRunsAndUsesBothCountWindows() {
        let now = Date.now
        func run(daysAgo days: Int) -> Run {
            Run(startDate: Calendar.current.date(byAdding: .day, value: -days, to: now)!)
        }
        let groups: [ProgressGroup: [Run]] = [
            .free: [run(daysAgo: 90), run(daysAgo: 366)],
            .hiking: [run(daysAgo: 91), run(daysAgo: 180)],
            .cycling: [run(daysAgo: 0)]
        ]
        func order(_ visits: [ComparisonVisit]) -> [ProgressGroup] {
            orderGroups(groups, completed: groups.values.flatMap { $0 }, visits: visits, unit: .kilometers, now: now)
        }
        #expect(order([]) == [.free, .hiking])
        #expect(order([ComparisonVisit(key: ProgressGroup.hiking.comparisonKey, date: now)]) == [.hiking, .free])
        let tied = [run(daysAgo: 366), run(daysAgo: 400)]
        #expect(orderGroups([.hiking: tied, .free: tied], completed: tied, visits: [], unit: .miles, now: now) == [.free, .hiking])
    }

    @Test func completionRecencyFadesOverThirtyDays() {
        let now = Date.now
        func runs(_ days: Int) -> [Run] {
            let date = Calendar.current.date(byAdding: .day, value: -days, to: now)!
            return [Run(startDate: date), Run(startDate: date)]
        }
        func order(_ hikeDays: Int) -> [ProgressGroup] {
            orderGroups([.free: runs(31), .hiking: runs(hikeDays)], completed: [], visits: [], unit: .miles, now: now)
        }
        #expect(order(29) == [.hiking, .free])
        #expect(order(30) == [.free, .hiking])
    }

    @Test func tapsHaveDiminishingReturnsPerWorkoutAndCalendarDay() throws {
        let calendar = Calendar.current
        let now = Date.now
        let yesterday = calendar.date(byAdding: .day, value: -1, to: now)!
        var data = try #require(ComparisonVisit.recording("free", in: Data(), now: yesterday))
        for expected in [1.0, 1.5, 1.625] {
            data = try #require(ComparisonVisit.recording("free", in: data, now: now))
            let visits = ComparisonVisit.recent(in: data, now: now).filter { $0.date == now }
            #expect(ComparisonVisit.totals(visits, now: now, calendar: calendar)["free"] == expected)
        }
        #expect(ComparisonVisit.recording("free", in: data, now: now) == nil)
        #expect(ComparisonVisit.recording("hiking", in: data, now: now) != nil)
    }

    @Test func oldTapHistoryUsesNewWeightsAndExpiresOnDaySixty() throws {
        let now = Date.now
        let calendar = Calendar.current
        let visits = [0, 0, 0, 0, 20, 40, 59, 60].map { age in
            ComparisonVisit(key: String(age), date: calendar.date(byAdding: .day, value: -age, to: now)!)
        }
        let recent = ComparisonVisit.recent(in: try JSONEncoder().encode(visits), now: now)
        let totals = ComparisonVisit.totals(recent, now: now, calendar: calendar)
        #expect(totals["0"] == 1.625)
        #expect(totals["20"] == 3.0 / 7)
        #expect(totals["40"] == 1.0 / 7)
        #expect(totals["59"] != nil)
        #expect(totals["60"] == nil)
    }

    @Test func sportPreferenceIncludesOneOffWorkoutsThroughDay180() {
        let now = Date.now
        let old = Calendar.current.date(byAdding: .day, value: -200, to: now)!
        let groups: [ProgressGroup: [Run]] = [
            .free: [Run(startDate: old), Run(startDate: old)],
            .hiking: [Run(sport: .hiking, startDate: old), Run(sport: .hiking, startDate: old)]
        ]
        func order(_ days: Int) -> [ProgressGroup] {
            let date = Calendar.current.date(byAdding: .day, value: -days, to: now)!
            let history = groups.values.flatMap { $0 } + [Run(sport: .hiking, startDate: date)]
            return orderGroups(groups, completed: history, visits: [], unit: .miles, now: now)
        }
        #expect(order(180) == [.hiking, .free])
        #expect(order(181) == [.free, .hiking])
    }

    @Test func distributionCountsTiesOnceAndIncludesTheThreshold() {
        let curve = EmpiricalDistribution([12, 10, 10, .nan, 20])
        #expect(curve.count == 4)
        #expect(curve.steps.map(\.value) == [10, 12, 20])
        #expect(curve.steps.map(\.count) == [2, 3, 4])
        #expect(curve.count(atOrBelow: 9) == 0)
        #expect(curve.count(atOrBelow: 10) == 2)
        #expect(curve.count(atOrBelow: 11) == 2)
        #expect(curve.count(atOrBelow: 20) == 4)
        #expect(EmpiricalDistribution([]).steps.isEmpty)
        #expect(EmpiricalDistribution([3, 3]).steps.count == 1)
    }

    @Test func paceThresholdsIncreaseFromFasterToSlower() {
        for unit in DistanceUnit.allCases {
            let fast = RunChartMetric.pace.measuredValue(270, unit: unit)
            let slow = RunChartMetric.pace.measuredValue(330, unit: unit)
            #expect(fast > 0 && slow > fast)
            #expect(EmpiricalDistribution([slow, fast]).count(atOrBelow: fast) == 1)
        }
    }

    @Test func comparesRepeatedGoalsAndLeavesFreeRunsIndividual() throws {
        let store = WindRunStore(inMemory: true)
        let context = store.container.mainContext
        ProgressDemo.populate(context)
        let runs = try context.fetch(FetchDescriptor<Run>(sortBy: [SortDescriptor(\.startDateValue, order: .reverse)]))
        let groups = Dictionary(grouping: runs, by: { ProgressGroup($0) })
        #expect(groups.count == 4)
        #expect(groups[.free]?.count == 8)
        for (key, attempts) in groups {
            let group = try #require(key)
            if group == .free {
                #expect(attempts.allSatisfy { group.rank($0) == nil })
                continue
            }
            let ranks = try attempts.map { run in try #require(group.rank(run)) }
            #expect(ranks.count == 4)
            #expect(ranks.min() == ranks[2])
            let series = ComparisonSeries(try #require(attempts.first))
            #expect(RunChartMetric.allCases.allSatisfy { (series.lines[$0]?.count ?? 0) > 1 })
            if group.type == .intervals {
                #expect(series.reps[.pace]?.map(\.id) == [1, 2, 3, 4])
                #expect(ranks == [480, 480, 464, 492])
            }
        }
    }

    @Test func longChartLinesAreThinnedButKeepTheirEndsAndBreaks() {
        let points = (0..<5000).map { ComparisonPoint(id: $0, time: Double($0), meters: Double($0), value: 140, segment: $0 < 2500 ? 0 : 1) }
        let thinned = ComparisonSeries.thinned(points)
        #expect(thinned.count <= ComparisonSeries.maximumChartPoints + 4)
        #expect(thinned.first?.id == 0 && thinned.last?.id == 4999)
        #expect(thinned.contains { $0.id == 2499 } && thinned.contains { $0.id == 2500 })
        #expect(ComparisonSeries.thinned(Array(points.prefix(300))).count == 300)
    }
}
#endif
