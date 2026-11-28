import MapKit
import Testing
@testable import WindRun

@MainActor
struct HistoryMapClusterTests {
    private func scale(widthMeters: Double) -> HistoryMapScale {
        let width = widthMeters / MKMetersPerMapPointAtLatitude(45)
        return HistoryMapScale(rect: .init(x: 0, y: 0, width: width, height: width),
                               latitude: 45, viewWidth: 400)
    }

    private func visit(_ sport: WorkoutSport = .running, longitude: Double = -122,
                       goal: RunGoal? = nil, plan: IntervalPlan? = nil) throws -> HistoryMapStart {
        let run = Run(kind: plan == nil ? .free : .intervals, sport: sport)
        run.goal = goal
        run.intervalPlanValue = plan
        run.routeSamplesValue = [.init(timestamp: run.startDate, latitude: 45, longitude: longitude)]
        run.statusValue = .complete
        return try #require(HistoryMapStart(run))
    }

    @Test func fiveNearbyVisitsKeepFourWorkoutSymbolsAtCityScale() throws {
        let plan = IntervalPlan(name: "Bomb")
        plan.iconValue = "burst.fill"
        let visits = try [visit(), visit(longitude: -122.0002), visit(.hiking),
                          visit(goal: .time(seconds: 60)), visit(plan: plan)]
        let city = scale(widthMeters: 20_000)
        #expect(city.showsTypes)
        let pins = HistoryMapCluster.make(visits, scale: city)
        let pin = try #require(pins.count == 1 ? pins.first : nil)
        let counts = Dictionary(uniqueKeysWithValues: pin.groups.map { ($0.type.symbol, $0.runs.count) })
        #expect(counts == ["figure.run": 2, "figure.hiking": 1, "timer": 1, "burst.fill": 1])
        #expect(pin.groups.first?.runs.map(\.runID) == visits.prefix(2).map(\.run.runID))
    }

    @Test func regionalZoomMergesHomeAndDistantStartsWithoutLosingVisits() throws {
        let home = try (0..<300).map { _ in try visit() }
        let acrossTown = try visit(longitude: -122.2)
        let farAway = try visit(longitude: -125)
        let visits = home + [acrossTown, farAway]
        let cityPins = HistoryMapCluster.make(visits, scale: scale(widthMeters: 12_000))
        #expect(cityPins.map(\.starts.count) == [300, 1, 1])
        let regional = scale(widthMeters: 100_000)
        #expect(!regional.showsTypes)
        let regionalPins = HistoryMapCluster.make(visits, scale: regional)
        #expect(regionalPins.map(\.starts.count) == [301, 1])
        #expect(Set(regionalPins.flatMap(\.starts).map(\.run.runID)) == Set(visits.map(\.run.runID)))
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
}
