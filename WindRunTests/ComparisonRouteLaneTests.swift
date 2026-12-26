import MapKit
import Testing
@testable import WindRun

@MainActor
struct ComparisonRouteLaneTests {
    private func point(_ x: Double, _ y: Double = 0) -> CLLocationCoordinate2D {
        let origin = MKMapPoint(CLLocationCoordinate2D(latitude: 32.83, longitude: -96.71))
        let units = MKMapPointsPerMeterAtLatitude(32.83)
        return MKMapPoint(x: origin.x + x * units, y: origin.y + y * units).coordinate
    }

    @Test func sharedRoutesKeepSelectionOrderEvenWhenRunBackwards() {
        let east = [point(0), point(60), point(120)]
        let lanes = ComparisonRouteLanes(routes: [[east], [Array(east.reversed())], [east]])
        for (i, route) in lanes.routes.enumerated() {
            let midpoint = route[0][route[0].count / 2]
            #expect(midpoint.lane == Double(i - 1))
            for (width, spacing) in [(ComparisonRouteLanes.inlineWidth, 6.0), (ComparisonRouteLanes.expandedWidth, 9.0)] {
                let location = midpoint.position(at: 0.5, width: width)
                #expect(abs((location.y - midpoint.center.y) * 0.5 - Double(i - 1) * spacing) < 0.001)
            }
        }
    }

    @Test func onlyTheSharedTrailGetsLanes() {
        let routes = ComparisonRouteLanes(routes: [
            [[point(0), point(60), point(120)]],
            [[point(0), point(60)]],
            [[point(30, -40), point(30, 40)]]
        ]).routes
        #expect(routes[0][0].first?.lane == -0.5)
        #expect(routes[0][0].last?.lane == 0)
        #expect(routes[1][0].last?.lane == 0.5)
        #expect(routes[2][0].allSatisfy { $0.lane == 0 })
    }

    /// A long straight stretch reaches the map as only its two ends, and still has to be shared.
    @Test(arguments: [2_000.0, 40_000]) func longStraightRoutesShareLanesAllTheWay(meters: Double) {
        let out = [point(0), point(meters)]
        for other in [out, Array(out.reversed())] {
            let routes = ComparisonRouteLanes(routes: [[out], [other]]).routes
            #expect(routes[0][0].allSatisfy { $0.lane == -0.5 })
            #expect(routes[1][0].allSatisfy { $0.lane == 0.5 })
        }
    }

    /// A GPS error can put one fix on another continent. Filling that gap in froze the comparison page.
    @Test func aJumpAcrossTheWorldIsOneLine() {
        let astray = CLLocationCoordinate2D(latitude: 1, longitude: 1)
        let route = [point(0), point(60), astray, point(120), point(180)]
        let lanes = ComparisonRouteLanes(routes: [[route], [route]]).routes
        #expect(lanes[0][0].count < 50)
        #expect(lanes[0][0].first?.lane == -0.5)
        #expect(lanes[1][0].last?.lane == 0.5)
    }
}
