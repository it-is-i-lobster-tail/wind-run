import CoreLocation
import Foundation

nonisolated struct WorkoutRoutePoint: Codable, Equatable, Sendable {
    let latitude: Double
    let longitude: Double

    func meters(to other: Self) -> Double {
        CLLocation(latitude: latitude, longitude: longitude)
            .distance(from: CLLocation(latitude: other.latitude, longitude: other.longitude))
    }

    func interpolated(to other: Self, fraction: Double) -> Self {
        var delta = other.longitude - longitude
        if abs(delta) > 180 { delta += delta > 0 ? -360 : 360 }
        var lon = longitude + fraction * delta
        if abs(lon) > 180 { lon += lon > 0 ? -360 : 360 }
        return Self(latitude: latitude + fraction * (other.latitude - latitude), longitude: lon)
    }
}

nonisolated struct WorkoutBlock: Codable, Hashable, Comparable, Sendable {
    let band: Int
    let row: Int
    let column: Int

    static func < (lhs: Self, rhs: Self) -> Bool {
        (lhs.band, lhs.row, lhs.column) < (rhs.band, rhs.row, rhs.column)
    }
}

nonisolated struct WorkoutBlockPair: Codable, Hashable, Sendable {
    let first: WorkoutBlock
    let second: WorkoutBlock

    init(_ a: WorkoutBlock, _ b: WorkoutBlock) {
        first = min(a, b)
        second = max(a, b)
    }
}

/// A roughly kilometer-long section of the parallel shared by two starting-latitude bands.
nonisolated struct WorkoutBandBoundary: Codable, Hashable, Sendable {
    let latitude: Int
    let column: Int

    private static func columns(at latitude: Int) -> Int {
        let radians = Double(latitude) * .pi / 180
        let metersPerDegree = 111_412.84 * cos(radians) - 93.5 * cos(3 * radians) + 0.118 * cos(5 * radians)
        return Int(floor(360 * metersPerDegree / 1_000))
    }

    func neighbor(_ offset: Int) -> Self {
        let count = Self.columns(at: latitude)
        return Self(latitude: latitude, column: (column + offset + count) % count)
    }

    static func visit(_ from: WorkoutRoutePoint, _ to: WorkoutRoutePoint, band: Int, keys: inout Set<Self>) {
        // Only the two parallels bounding the workout's home grid can join it to an adjacent grid.
        let sign = from.latitude + to.latitude < 0 ? -1 : 1
        for edge in band...(band + 1) where edge > 0 && edge < 18 {
            let latitude = sign * edge * 5
            let offset = Double(latitude) - from.latitude
            let dy = to.latitude - from.latitude
            guard min(abs(offset), abs(offset - dy)) < 0.01 || offset * (offset - dy) <= 0 else { continue }
            let radians = Double(latitude) * .pi / 180
            let metersPerDegree = 111_132.92 - 559.82 * cos(2 * radians) + 1.175 * cos(4 * radians)
            let radius = 1_000 / metersPerDegree
            var first = 0.0, last = 1.0
            if dy == 0 {
                guard abs(offset) <= radius else { continue }
            } else {
                let a = (offset - radius) / dy, b = (offset + radius) / dy
                first = max(0, min(a, b))
                last = min(1, max(a, b))
                guard first <= last else { continue }
            }
            let count = columns(at: latitude)
            // Unwrap before clipping so a crossing at 180° only visits local sections.
            var dx = to.longitude - from.longitude
            if abs(dx) > 180 { dx += dx > 0 ? -360 : 360 }
            let a = (from.longitude + dx * first) * Double(count) / 360
            let b = (from.longitude + dx * last) * Double(count) / 360
            for col in Int(floor(min(a, b)))...Int(floor(max(a, b))) {
                keys.insert(Self(latitude: latitude, column: (col % count + count) % count))
            }
        }
    }
}

nonisolated struct WorkoutRouteProfile: Codable, Equatable, Sendable {
    struct Fix {
        let point: WorkoutRoutePoint
        let meters: Double
        let stretch: Int
    }

    let blocks: Set<WorkoutBlock>
    let borders: Set<WorkoutBlockPair>
    // Optional for indexes saved before cross-band matching.
    let boundaries: Set<WorkoutBandBoundary>?
    let lowerBandCells: [Int64]?
    var band: Int { Int(abs(start.latitude) / 5) }
    let start: WorkoutRoutePoint
    let end: WorkoutRoutePoint
    let center: WorkoutRoutePoint
    let midway: WorkoutRoutePoint

    init?(fixes: [Fix]) {
        guard let first = fixes.first, let last = fixes.last else { return nil }
        let grid = WorkoutBlockGrid(startLatitude: first.point.latitude)
        var visited = Set<WorkoutBlock>()
        var nearby = Set<WorkoutBlockPair>()
        var seams = Set<WorkoutBandBoundary>()
        var previous = first
        let halfway = (first.meters + last.meters) / 2
        var mid: WorkoutRoutePoint?
        for fix in fixes {
            let from = previous.stretch == fix.stretch ? previous : fix
            grid.visit(from.point, fix.point, blocks: &visited, borders: &nearby)
            WorkoutBandBoundary.visit(from.point, fix.point, band: grid.band, keys: &seams)
            if mid == nil, fix.meters >= halfway {
                let length = fix.meters - from.meters
                mid = length > 0 ? from.point.interpolated(to: fix.point, fraction: (halfway - from.meters) / length) : fix.point
            }
            previous = fix
        }
        boundaries = seams
        if seams.contains(where: { abs($0.latitude) == grid.band * 5 }) {
            lowerBandCells = WorkoutSearchSimilarity.cells(latitudes: fixes.map { $0.point.latitude },
                longitudes: fixes.map { $0.point.longitude }, band: Int64(grid.band - 1))
        } else {
            lowerBandCells = nil
        }
        blocks = visited
        borders = nearby
        start = first.point
        end = last.point
        center = start.interpolated(to: end, fraction: 0.5)
        midway = mid ?? end
    }
}

/// Local kilometer coordinates in the same five-degree starting-latitude bands as the cell grid.
private nonisolated struct WorkoutBlockGrid {
    let band: Int
    let columns: Int
    private static let degreesPerKm = 0.009

    init(startLatitude: Double) {
        band = Int(abs(startLatitude) / 5)
        let middle = (Double(band) * 5 + 2.5) * .pi / 180
        columns = Int((360 / Self.degreesPerKm * max(0.2, cos(middle))).rounded())
    }

    func block(_ x: Int, _ y: Int) -> WorkoutBlock {
        WorkoutBlock(band: band, row: y, column: (x % columns + columns) % columns)
    }

    func visit(_ from: WorkoutRoutePoint, _ to: WorkoutRoutePoint,
               blocks: inout Set<WorkoutBlock>, borders: inout Set<WorkoutBlockPair>) {
        let x = from.longitude / 360 * Double(columns), y = from.latitude / Self.degreesPerKm
        var dx = (to.longitude - from.longitude) / 360 * Double(columns)
        if abs(dx) > Double(columns) / 2 { dx += dx > 0 ? -Double(columns) : Double(columns) }
        let dy = (to.latitude - from.latitude) / Self.degreesPerKm
        var cuts = [0.0, 1.0]
        // Split sparse GPS segments exactly where they cross a grid line.
        for (origin, delta) in [(x, dx), (y, dy)] where delta != 0 {
            let low = Int(floor(min(origin, origin + delta))) + 1
            let high = Int(ceil(max(origin, origin + delta))) - 1
            if low <= high {
                for boundary in low...high { cuts.append((Double(boundary) - origin) / delta) }
            }
        }
        cuts.sort()
        // An endpoint exactly on a grid line belongs to its half-open block as well.
        if (dx > 0 && x + dx == floor(x + dx)) || (dy > 0 && y + dy == floor(y + dy)) {
            cuts.append(1)
        }
        for (a, b) in zip(cuts, cuts.dropFirst()) where b > a || a == 1 {
            let t = (a + b) / 2
            let col = Int(floor(x + t * dx)), row = Int(floor(y + t * dy))
            let home = block(col, row)
            blocks.insert(home)
            let ax = x + a * dx - Double(col), ay = y + a * dy - Double(row)
            let bx = x + b * dx - Double(col), by = y + b * dy - Double(row)
            let offsetsX = neighbors(min(ax, bx), max(ax, bx))
            let offsetsY = neighbors(min(ay, by), max(ay, by))
            for ox in offsetsX {
                for oy in offsetsY where ox != 0 || oy != 0 {
                    if ox != 0 && oy != 0 {
                        let cx = ox > 0 ? 1.0 : 0, cy = oy > 0 ? 1.0 : 0
                        let vx = bx - ax, vy = by - ay, squared = vx * vx + vy * vy
                        let projection = squared > 0 ? ((cx - ax) * vx + (cy - ay) * vy) / squared : 0
                        let u = min(1, max(0, projection))
                        guard hypot(ax + u * vx - cx, ay + u * vy - cy) <= 0.150 else { continue }
                    }
                    borders.insert(WorkoutBlockPair(home, block(col + ox, row + oy)))
                }
            }
        }
    }

    private func neighbors(_ low: Double, _ high: Double) -> [Int] {
        var offsets = [0]
        if low <= 0.150 { offsets.append(-1) }
        if high >= 0.850 { offsets.append(1) }
        return offsets
    }
}

/// Forward memberships are persisted with each workout. Reverse tables are rebuilt on load and updated on edits.
nonisolated struct WorkoutBlockIndex {
    private(set) var blockWorkouts: [WorkoutBlock: Set<UUID>] = [:]
    private(set) var nearNeighborWorkouts: [WorkoutBlockPair: Set<UUID>] = [:]

    private var nearBoundaryWorkouts: [WorkoutBandBoundary: [Int: Set<UUID>]] = [:]

    mutating func insert(_ id: UUID, _ profile: WorkoutRouteProfile) {
        for key in profile.boundaries ?? [] { nearBoundaryWorkouts[key, default: [:]][profile.band, default: []].insert(id) }
        for key in profile.blocks { blockWorkouts[key, default: []].insert(id) }
        for key in profile.borders { nearNeighborWorkouts[key, default: []].insert(id) }
    }

    mutating func remove(_ id: UUID, _ profile: WorkoutRouteProfile) {
        for key in profile.boundaries ?? [] {
            nearBoundaryWorkouts[key]?[profile.band]?.remove(id)
            if nearBoundaryWorkouts[key]?[profile.band]?.isEmpty == true { nearBoundaryWorkouts[key]?[profile.band] = nil }
            if nearBoundaryWorkouts[key]?.isEmpty == true { nearBoundaryWorkouts[key] = nil }
        }
        for key in profile.blocks {
            blockWorkouts[key]?.remove(id)
            if blockWorkouts[key]?.isEmpty == true { blockWorkouts[key] = nil }
        }
        for key in profile.borders {
            nearNeighborWorkouts[key]?.remove(id)
            if nearNeighborWorkouts[key]?.isEmpty == true { nearNeighborWorkouts[key] = nil }
        }
    }

    func candidates(for profile: WorkoutRouteProfile) -> Set<UUID> {
        var found = Set<UUID>()
        for key in profile.blocks { if let ids = blockWorkouts[key] { found.formUnion(ids) } }
        for key in profile.borders { if let ids = nearNeighborWorkouts[key] { found.formUnion(ids) } }
        for key in profile.boundaries ?? [] {
            let higherBand = abs(key.latitude) / 5
            let otherBand = profile.band == higherBand ? higherBand - 1 : higherBand
            for offset in -1...1 {
                if let ids = nearBoundaryWorkouts[key.neighbor(offset)]?[otherBand] { found.formUnion(ids) }
            }
        }
        return found
    }
}
