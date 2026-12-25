import MapKit
import SwiftUI

/// A shared trail has one centerline and a screen-space lane for each run.
struct ComparisonRouteLanes {
    static let inlineWidth: CGFloat = 5
    static let expandedWidth: CGFloat = 8
    /// A longer gap between two fixes is a GPS error, not a trail to share, so it's drawn as one line. Cutting
    /// one across an ocean into lane-sized pieces froze the page. Kept well above any straight road, since a
    /// straight stretch reaches here as only its two ends.
    static let longestSharedMeters: Double = 50_000

    struct Vertex {
        let point: MKMapPoint
        let center: MKMapPoint
        let normal: CGVector
        let lane: Double
        let spread: Double

        func position(at scale: MKZoomScale, width: CGFloat) -> MKMapPoint {
            let spacing = width + 1
            // At street-level zoom, let distinct GPS tracks resolve to their recorded positions.
            let separation = spread * scale
            let blend = max(0, min(1, 2 - separation / spacing))
            let offset = lane * spacing / scale
            return MKMapPoint(x: point.x + blend * (center.x - point.x + normal.dx * offset),
                              y: point.y + blend * (center.y - point.y + normal.dy * offset))
        }
    }

    let routes: [[[Vertex]]]

    init(routes coordinates: [[[CLLocationCoordinate2D]]]) {
        let latitude = coordinates.lazy.flatMap { $0 }.compactMap(\.first).first?.latitude ?? 0
        let tolerance = 12 * MKMapPointsPerMeterAtLatitude(latitude)
        let longest = Self.longestSharedMeters * MKMapPointsPerMeterAtLatitude(latitude)
        let routes = coordinates.map { route in route.map { Self.sample($0, step: tolerance, longest: longest) } }
        var index = SegmentIndex(cellSize: tolerance * 2)
        for (run, stretches) in routes.enumerated() {
            for points in stretches {
                for (a, b) in zip(points, points.dropFirst()) {
                    index.add(a, b, run: run)
                }
            }
        }
        self.routes = routes.enumerated().map { run, stretches in
            stretches.map { points in
                points.indices.map { i in
                    let before = points[max(0, i - 1)]
                    let after = points[min(points.count - 1, i + 1)]
                    return index.vertex(at: points[i], from: before, to: after, run: run, tolerance: tolerance)
                }
            }
        }
    }

    /// Bound segment lengths so lanes can join and split between sparse GPS fixes.
    private static func sample(_ coordinates: [CLLocationCoordinate2D], step: Double, longest: Double) -> [MKMapPoint] {
        guard let first = coordinates.first else { return [] }
        var points = [MKMapPoint(first)]
        for coordinate in coordinates.dropFirst() {
            let a = points[points.count - 1], b = MKMapPoint(coordinate)
            let dx = b.x - a.x, dy = b.y - a.y
            let distance = hypot(dx, dy)
            guard distance > 0 else { continue }
            let count = distance > longest ? 1 : Int(ceil(distance / step))
            for i in 1...count {
                let t = Double(i) / Double(count)
                points.append(MKMapPoint(x: a.x + t * dx, y: a.y + t * dy))
            }
        }
        return points
    }

    private struct SegmentIndex {
        struct Cell: Hashable { let x: Int; let y: Int }
        struct Segment {
            let a: MKMapPoint
            let unit: CGVector
            let length: Double
            let run: Int
        }
        struct Match {
            let point: MKMapPoint
            let normal: CGVector
            let distance: Double
        }

        let cellSize: Double
        var cells: [Cell: [Segment]] = [:]

        mutating func add(_ a: MKMapPoint, _ b: MKMapPoint, run: Int) {
            let dx = b.x - a.x, dy = b.y - a.y
            let length = hypot(dx, dy)
            let segment = Segment(a: a, unit: CGVector(dx: dx / length, dy: dy / length), length: length, run: run)
            let cell = Cell(x: Int((a.x + b.x) / (2 * cellSize)), y: Int((a.y + b.y) / (2 * cellSize)))
            cells[cell, default: []].append(segment)
        }

        func vertex(at p: MKMapPoint, from a: MKMapPoint, to b: MKMapPoint, run: Int, tolerance: Double) -> Vertex {
            let dx = b.x - a.x, dy = b.y - a.y
            let length = hypot(dx, dy)
            var matches: [Int: Match] = [:]
            let col = Int(p.x / cellSize), row = Int(p.y / cellSize)
            for x in (col - 1)...(col + 1) {
                for y in (row - 1)...(row + 1) {
                    for segment in cells[Cell(x: x, y: y)] ?? [] {
                        let u = segment.unit
                        // Opposing travel on the same trail shares lanes; a crossing does not.
                        guard abs(u.dx * dx + u.dy * dy) >= 0.8 * length else { continue }
                        let t = min(segment.length, max(0, (p.x - segment.a.x) * u.dx + (p.y - segment.a.y) * u.dy))
                        let q = MKMapPoint(x: segment.a.x + t * u.dx, y: segment.a.y + t * u.dy)
                        let distance = hypot(p.x - q.x, p.y - q.y)
                        guard distance <= tolerance, distance < (matches[segment.run]?.distance ?? .infinity) else { continue }
                        matches[segment.run] = Match(point: q, normal: CGVector(dx: -u.dy, dy: u.dx), distance: distance)
                    }
                }
            }
            let members = matches.keys.sorted()
            guard members.count > 1, let slot = members.firstIndex(of: run),
                  let anchor = matches[members[0]] else {
                return Vertex(point: p, center: p, normal: .zero, lane: 0, spread: 0)
            }
            return Vertex(point: p, center: anchor.point, normal: anchor.normal,
                          lane: Double(slot) - Double(members.count - 1) / 2,
                          spread: matches.values.map(\.distance).max() ?? 0)
        }
    }
}
