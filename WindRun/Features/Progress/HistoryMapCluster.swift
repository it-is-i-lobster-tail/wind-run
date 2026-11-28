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
}

struct HistoryMapScale: Equatable {
    let radius: Double
    let showsTypes: Bool

    init(rect: MKMapRect, latitude: Double, viewWidth: CGFloat) {
        let metersPerPoint = MKMetersPerMapPointAtLatitude(latitude)
        showsTypes = rect.width * metersPerPoint <= 40_000
        // Reserve room for a two-column symbol badge. Round to whole octaves so a
        // small camera adjustment doesn't reshuffle a city's pins.
        let spacing = max(12 / metersPerPoint, rect.width * 116 / max(1, viewWidth))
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
            .map { Group(type: $0.key, runs: $0.value.map(\.run)) }
            .sorted {
                if $0.runs.count != $1.runs.count { return $0.runs.count > $1.runs.count }
                if $0.type.title != $1.type.title { return $0.type.title < $1.type.title }
                return $0.runs[0].runID < $1.runs[0].runID
            }
    }

    /// Input is newest first. Each anchor stays at a recorded start and every visit
    /// belongs to exactly one pin. Check adjacent cells too, including across ±180°.
    static func make(_ starts: [HistoryMapStart], scale: HistoryMapScale) -> [Self] {
        struct Cell: Hashable {
            let x: Int
            let y: Int
        }
        let width = MKMapRect.world.width
        let columns = max(1, Int(width / scale.radius))
        var buckets: [Cell: [Int]] = [:]
        var clusters: [Self] = []
        for start in starts {
            let x = Int(floor(start.point.x / scale.radius)) % columns
            let y = Int(floor(start.point.y / scale.radius))
            var nearest: Int?
            var best = scale.radius * scale.radius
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
                clusters[nearest].starts.append(start)
            } else {
                buckets[Cell(x: x, y: y), default: []].append(clusters.count)
                clusters.append(Self(anchor: start, starts: [start]))
            }
        }
        return clusters
    }
}
