import MapKit
import Testing
@testable import WindRun

@MainActor
struct HistoryMapClusterTests {
    private func scale(widthMeters: Double) -> HistoryMapScale {
        let width = widthMeters / MKMetersPerMapPointAtLatitude(45)
        return HistoryMapScale(mapWidth: width, viewWidth: 400)
    }

    private func visit(_ sport: WorkoutSport = .running, longitude: Double = -122,
                       goal: RunGoal? = nil, plan: IntervalPlan? = nil, date: Date = .now) throws -> HistoryMapStart {
        let run = Run(kind: plan == nil ? .free : .intervals, sport: sport, startDate: date)
        run.goal = goal
        run.intervalPlanValue = plan
        run.routeSamplesValue = [.init(timestamp: run.startDate, latitude: 45, longitude: longitude)]
        run.statusValue = .complete
        return try #require(HistoryMapStart(run))
    }

    @Test func mostFrequentTypeLeadsFiveNearbyVisitsAtCityScale() throws {
        let plan = IntervalPlan(name: "Bomb")
        plan.iconValue = "burst.fill"
        let visits = try [visit(), visit(longitude: -122.0002), visit(.hiking),
                          visit(goal: .time(seconds: 60)), visit(plan: plan)]
        let city = scale(widthMeters: 20_000)
        let pins = HistoryMapCluster.make(visits, scale: city)
        let pin = try #require(pins.count == 1 ? pins.first : nil)
        let counts = Dictionary(uniqueKeysWithValues: pin.groups.map { ($0.type.symbol, $0.runs.count) })
        #expect(counts == ["figure.run": 2, "figure.hiking": 1, "timer": 1, "burst.fill": 1])
        #expect(pin.groups.first?.type.symbol == "figure.run")
        #expect(pin.groups.first?.runs.count == 2)
    }

    @Test func regionalZoomMergesHomeAndDistantStartsWithoutLosingVisits() throws {
        let home = try (0..<300).map { _ in try visit() }
        let acrossTown = try visit(longitude: -122.2)
        let farAway = try visit(longitude: -125)
        let visits = home + [acrossTown, farAway]
        let cityPins = HistoryMapCluster.make(visits, scale: scale(widthMeters: 12_000))
        #expect(cityPins.map(\.starts.count) == [300, 1, 1])
        let regional = scale(widthMeters: 100_000)
        let regionalPins = HistoryMapCluster.make(visits, scale: regional)
        #expect(regionalPins.map(\.starts.count) == [301, 1])
        #expect(Set(regionalPins.flatMap(\.starts).map(\.run.runID)) == Set(visits.map(\.run.runID)))
    }

    @Test func mostRecentWorkoutBreaksAFrequencyTie() throws {
        let now = Date.now
        let visits = try [visit(.hiking, date: now.addingTimeInterval(-60)),
                          visit(date: now.addingTimeInterval(-30)),
                          visit(date: now.addingTimeInterval(-10)), visit(.hiking, date: now)]
        let pin = try #require(HistoryMapCluster.make(visits, scale: scale(widthMeters: 1_000)).first)
        #expect(pin.groups.first?.type.symbol == "figure.hiking")
        #expect(pin.groups.first?.runs.first?.startDate == now)
    }

    @Test func zoomingOutMergesWholePinsAndZoomingInRevealsThem() throws {
        let visits = try [-122, -122.0001, -122.003, -122.007, -122.015, -122.04, -122.08].map {
            try visit(longitude: $0)
        }
        func memberships(_ width: Double) -> [Set<UUID>] {
            HistoryMapCluster.make(visits, scale: scale(widthMeters: width)).map {
                Set($0.starts.map(\.run.runID))
            }
        }
        var previous = memberships(10)
        #expect(previous.count == visits.count)
        for width in [100.0, 500, 1_000, 4_000, 25_000, 300_000] {
            let next = memberships(width)
            #expect(previous.allSatisfy { child in next.contains { child.isSubset(of: $0) } })
            #expect(next.reduce(0) { $0 + $1.count } == visits.count)
            previous = next
        }
        #expect(previous.count == 1)
    }

    @Test func watchCopiesOfTheSameSavedWorkoutShareOneType() throws {
        let plan = IntervalPlan(name: "Bomb")
        plan.iconValue = "burst.fill"
        let copy = IntervalPlan(name: plan.name, createdDate: plan.createdDateValue)
        copy.iconValue = plan.iconValue
        let other = IntervalPlan(name: "Sprints")
        other.iconValue = plan.iconValue
        let visits = try [visit(plan: plan), visit(plan: copy), visit(plan: other)]
        let pins = HistoryMapCluster.make(visits, scale: scale(widthMeters: 8_000))
        #expect(pins.first?.groups.map { $0.runs.count } == [2, 1])
    }

    @Test func nearbyStartsOnOppositeSidesOfDateLineStayTogether() throws {
        let visits = try [visit(longitude: -179.9999), visit(longitude: 179.9999)]
        #expect(HistoryMapCluster.make(visits, scale: scale(widthMeters: 1_000)).count == 1)
        #expect(HistoryMapStart(Run()) == nil)
    }

    @Test func overviewShowsEveryStartWithRoomAround() throws {
        let visits = try [visit(longitude: -122.3), visit(longitude: -122), visit(longitude: -122.1)]
        let overview = try #require(HistoryMapStart.overview(of: visits))
        let span = visits[1].point.x - visits[0].point.x
        #expect(visits.allSatisfy { overview.insetBy(dx: span * 0.15, dy: 0).contains($0.point) })
        #expect(overview.width < span * 1.5)
        // The order of the workouts, and how the pins are grouped, change nothing.
        let again = try #require(HistoryMapStart.overview(of: visits.reversed() + visits))
        #expect(MKMapRectEqualToRect(again, overview))
    }

    @Test func overviewOfOneStartIsItsNeighborhood() throws {
        let start = try visit()
        let overview = try #require(HistoryMapStart.overview(of: [start, start]))
        #expect(abs(overview.width * MKMetersPerMapPointAtLatitude(45) - 2_000) < 1)
        #expect(overview.contains(start.point))
        #expect(HistoryMapStart.overview(of: []) == nil)
    }
}
