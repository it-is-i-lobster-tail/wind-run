import MapKit

enum HistoryWorkoutType: Hashable {
    // Watch recordings keep separate copies of a plan with its original creation date.
    case saved(created: Date, title: String, symbol: String)
    case standard(WorkoutType, WorkoutSport)
    case coached

    init(_ run: Run) {
        if let plan = run.intervalPlan {
            self = .saved(created: plan.createdDateValue, title: plan.name, symbol: plan.workoutSymbol ?? plan.sport.systemImage)
        } else if run.kind == .coached {
            self = .coached
        } else {
            let type: WorkoutType = switch run.goal {
            case .time: .time
            case .distance: .distance
            case nil: run.kind == .intervals ? .intervals : .free
            }
            self = .standard(type, run.sport)
        }
    }

    var title: String {
        switch self {
        case .saved(_, let title, _): title
        case .standard(.free, let sport): "Open \(sport.noun)"
        case .standard(let type, let sport): type.name(for: sport)
        case .coached: "Coach workout"
        }
    }

    var symbol: String {
        switch self {
        case .saved(_, _, let symbol): symbol
        case .standard(.free, let sport): sport.systemImage
        case .standard(let type, _): type.systemImage
        case .coached: "flag.checkered"
        }
    }
}

struct HistoryMapStart {
    let run: Run
    let point: MKMapPoint
    let type: HistoryWorkoutType

    init?(_ run: Run) {
        guard let coordinate = run.startLocation?.coordinate else { return nil }
        self.run = run
        point = MKMapPoint(coordinate)
        type = HistoryWorkoutType(run)
    }

    /// The part of the map with every start in it, and some room around them. Nil without any.
    static func overview(of starts: [Self]) -> MKMapRect? {
        guard let first = starts.first?.point else { return nil }
        var (left, right, top, bottom) = (first.x, first.x, first.y, first.y)
        for start in starts {
            left = min(left, start.point.x)
            right = max(right, start.point.x)
            top = min(top, start.point.y)
            bottom = max(bottom, start.point.y)
        }
        let middle = MKMapPoint(x: (left + right) / 2, y: (top + bottom) / 2)
        // A single start still shows its neighborhood.
        let smallest = 2_000 * MKMapPointsPerMeterAtLatitude(middle.coordinate.latitude)
        let width = max(smallest, (right - left) * 1.4)
        let height = max(smallest, (bottom - top) * 1.4)
        return MKMapRect(x: middle.x - width / 2, y: middle.y - height / 2, width: width, height: height)
    }
}

struct HistoryMapScale: Equatable {
    let radius: Double

    init(mapWidth: Double, viewWidth: CGFloat) {
        // Keep roughly a marker and its caption between neighbouring anchors on screen.
        let spacing = max(1, mapWidth * 56 / max(1, viewWidth))
        radius = min(MKMapRect.world.width, pow(2, ceil(log2(spacing))))
    }
}

struct HistoryMapCluster: Identifiable {
    let anchor: HistoryMapStart
    private(set) var starts: [HistoryMapStart]
    var id: UUID { anchor.run.runID }

    struct Group: Identifiable, Hashable {
        let type: HistoryWorkoutType
        let runs: [Run]
        var id: HistoryWorkoutType { type }
    }

    var groups: [Group] {
        Dictionary(grouping: starts, by: \.type)
            .map { type, visits in
                Group(type: type, runs: visits.map(\.run).sorted {
                    if $0.startDate != $1.startDate { return $0.startDate > $1.startDate }
                    return $0.runID < $1.runID
                })
            }
            .sorted {
                if $0.runs.count != $1.runs.count { return $0.runs.count > $1.runs.count }
                let lhs = $0.runs[0].startDate
                let rhs = $1.runs[0].startDate
                if lhs != rhs { return lhs > rhs }
                return $0.runs[0].runID < $1.runs[0].runID
            }
    }

    /// Input is newest first. Each anchor stays at a recorded start and every visit
    /// belongs to exactly one pin. Check adjacent cells too, including across ±180°.
    static func make(_ starts: [HistoryMapStart], scale: HistoryMapScale) -> [Self] {
        var pins = starts.map { Self(anchor: $0, starts: [$0]) }
        // Merge whole pins at each zoom level so zooming back in reveals exactly
        // the starts behind the parent. Coincident starts share a pin at every level.
        var radius = 1.0
        while radius <= scale.radius && pins.count > 1 {
            pins = merge(pins, radius: radius)
            radius *= 2
        }
        return pins
    }

    private static func merge(_ pins: [Self], radius: Double) -> [Self] {
        struct Cell: Hashable {
            let x: Int
            let y: Int
        }
        let width = MKMapRect.world.width
        let columns = max(1, Int(width / radius))
        var buckets: [Cell: [Int]] = [:]
        var clusters: [Self] = []
        for pin in pins {
            let start = pin.anchor
            let x = Int(floor(start.point.x / radius)) % columns
            let y = Int(floor(start.point.y / radius))
            var nearest: Int?
            var best = radius * radius
            for row in (y - 1)...(y + 1) {
                for column in (x - 1)...(x + 1) {
                    let cell = Cell(x: (column + columns) % columns, y: row)
                    for index in buckets[cell] ?? [] {
                        let point = clusters[index].anchor.point
                        let dx = abs(point.x - start.point.x)
                        let wrapped = min(dx, width - dx)
                        let dy = point.y - start.point.y
                        let distance = wrapped * wrapped + dy * dy
                        if distance <= best {
                            best = distance
                            nearest = index
                        }
                    }
                }
            }
            if let nearest {
                clusters[nearest].starts.append(contentsOf: pin.starts)
            } else {
                buckets[Cell(x: x, y: y), default: []].append(clusters.count)
                clusters.append(pin)
            }
        }
        return clusters
    }
}
