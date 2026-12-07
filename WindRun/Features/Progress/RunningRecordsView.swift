import SwiftUI

enum RunningRecordKind: Hashable {
    case time(Double), adjustedTime(Double), elevation, duration, distance

    static func catalog(unit: DistanceUnit) -> [Self] {
        let targets: [Double] = [unit.meters, 5_000, 10_000, 21_097.5, 42_195, 50_000, 100_000]
        return targets.flatMap { [Self.time($0), .adjustedTime($0)] } + [.elevation, .duration, .distance]
    }

    var title: String {
        switch self {
        case .time(let meters): return "Fastest " + WorkoutSearchEfforts.name(meters)
        case .adjustedTime(let meters): return WorkoutSearchEfforts.name(meters) + " adjusted time"
        case .elevation: return "Most elevation gain"
        case .duration: return "Longest moving time"
        case .distance: return "Furthest run"
        }
    }

    var attemptTitle: String {
        switch self {
        case .time(let meters), .adjustedTime(let meters): "Other " + WorkoutSearchEfforts.name(meters) + " attempts"
        default: "Other workouts"
        }
    }

    var lowerWins: Bool {
        switch self {
        case .time, .adjustedTime: true
        default: false
        }
    }

    func value(_ run: WorkoutSearchRecord, adjusted: [Int: AdjustedRecordSegment]?) -> Double? {
        switch self {
        case .time(let meters): WorkoutSearchPersonalBests.effort(run, key: WorkoutSearchEfforts.key(meters))
        case .adjustedTime(let meters): adjusted?[WorkoutSearchEfforts.key(meters)]?.seconds
        case .elevation: WorkoutSearchPersonalBests.value(.climb, of: run)
        case .distance: WorkoutSearchPersonalBests.value(.distance, of: run)
        case .duration: WorkoutSearchPersonalBests.value(.time, of: run)
        }
    }

    func gain(_ delta: Double, unit: DistanceUnit) -> String {
        let suffix: String
        switch self {
        case .time, .adjustedTime: suffix = "faster"
        case .distance: suffix = "further"
        case .duration: suffix = "longer"
        case .elevation: suffix = "more"
        }
        return format(delta, unit: unit) + " " + suffix
    }

    func format(_ value: Double, unit: DistanceUnit) -> String {
        switch self {
        case .time, .duration, .adjustedTime: RunFormat.duration(value)
        case .elevation: RunFormat.elevation(value, unit: unit)
        case .distance: RunFormat.distance(value, unit: unit)
        }
    }
}

struct RunningRecordAttempt: Identifiable {
    let run: WorkoutSearchRecord
    let value: Double
    var id: UUID { run.id }

    let elevation: (gain: Double, loss: Double)?

    @ViewBuilder func hills(unit: DistanceUnit) -> some View {
        let gain = elevation.map { RunFormat.elevation($0.gain, unit: unit) }
        let loss = elevation.map { RunFormat.elevation($0.loss, unit: unit) }
        HStack(spacing: 8) {
            Text("\(gain ?? "—") \(Image(systemName: "arrow.up"))")
            Text("\(loss ?? "—") \(Image(systemName: "arrow.down"))")
        }
        .font(.caption).foregroundStyle(.secondary)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(gain.flatMap { g in loss.map { "Elevation gain \(g), elevation loss \($0)" } } ?? "Elevation unavailable")
    }

    var workout: String { run.title.isEmpty ? (run.isCoached ? "Coach run" : "Free run") : run.title }
    var date: String {
        run.date.formatted(Date.FormatStyle(date: .abbreviated, time: .omitted, timeZone: run.timeZone ?? .current))
    }
}

struct RunningRecordRanking: Identifiable {
    let kind: RunningRecordKind
    let attempts: [RunningRecordAttempt]
    var id: RunningRecordKind { kind }
    var closestOthers: ArraySlice<RunningRecordAttempt> { attempts.dropFirst().prefix(10) }

    init(kind: RunningRecordKind, records: [WorkoutSearchRecord], facts: [UUID: WorkoutSearchFacts]) {
        self.kind = kind
        attempts = records.compactMap { run -> RunningRecordAttempt? in
            guard run.sport == WorkoutSport.running.rawValue,
                  let value = kind.value(run, adjusted: facts[run.id]?.adjustedSegments),
                  value.isFinite, value > 0 else { return nil }
            let elevation: (gain: Double, loss: Double)?
            let workoutElevation = facts[run.id]?.climb.flatMap { gain in
                facts[run.id]?.descent.map { (gain: gain, loss: $0) }
            }
            switch kind {
            case .adjustedTime(let meters):
                elevation = facts[run.id]?.adjustedSegments?[WorkoutSearchEfforts.key(meters)].map { ($0.gain, $0.loss) }
            case .time(let meters):
                let key = WorkoutSearchEfforts.key(meters)
                if run.bestEfforts?[key] == nil {
                    elevation = workoutElevation
                } else {
                    elevation = facts[run.id]?.timedSegments?[key].map { ($0.gain, $0.loss) }
                }
            case .distance, .duration, .elevation:
                elevation = workoutElevation
            }
            return RunningRecordAttempt(run: run, value: value, elevation: elevation)
        }.sorted {
            if $0.value != $1.value { return kind.lowerWins ? $0.value < $1.value : $0.value > $1.value }
            if $0.run.date != $1.run.date { return $0.run.date < $1.run.date }
            return $0.id.uuidString < $1.id.uuidString
        }
    }

    func isNew(at now: Date) -> Bool {
        guard let date = attempts.first?.run.date,
              let cutoff = Calendar.current.date(byAdding: .day, value: -30, to: now) else { return false }
        return (cutoff...now).contains(date)
    }
}

struct RunningRecordsView: View {
    let records: [WorkoutSearchRecord]
    let runs: [UUID: Run]
    let index: WorkoutSearchIndex
    @AppStorage(DistanceUnit.storageKey) private var unit = DistanceUnit.kilometers

    var body: some View {
        let rankings = RunningRecordKind.catalog(unit: unit).map {
            RunningRecordRanking(kind: $0, records: records, facts: index.facts)
        }
        let now = Date.now
        let recent = rankings.filter { $0.isNew(at: now) }
        List {
            if !recent.isEmpty {
                Section {
                    ForEach(recent) { ranking in row(ranking, isNew: true) }
                } header: {
                    Text("New")
                        .font(.headline).foregroundStyle(.tint).textCase(nil)
                } footer: { Text("Records set in the last 30 days.") }
            }
            Section {
                ForEach(rankings.filter { !$0.isNew(at: now) }) { ranking in row(ranking) }
            }
        }.navigationTitle("Personal records")
    }

    @ViewBuilder private func row(_ ranking: RunningRecordRanking, isNew: Bool = false) -> some View {
        if let best = ranking.attempts.first {
            NavigationLink {
                RunningRecordDetail(ranking: ranking, best: best, runs: runs, unit: unit)
            } label: {
                HStack {
                    if isNew {
                        Image(systemName: "trophy.fill").font(.caption).foregroundStyle(.tint)
                            .accessibilityHidden(true)
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        Text(ranking.kind.title).font(.headline)
                        Text(best.date).font(.caption).foregroundStyle(.secondary)
                        best.hills(unit: unit)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 3) {
                        Text(ranking.kind.format(best.value, unit: unit)).monospacedDigit()
                        if let previous = ranking.attempts.first(where: { $0.run.date < best.run.date }) {
                            let gain = abs(previous.value - best.value)
                            Text(ranking.kind.gain(gain, unit: unit)).font(.caption).foregroundStyle(.tint)
                        }
                    }
                }
            }
        } else {
            HStack {
                Text(ranking.kind.title)
                Spacer()
                Text("No record yet").font(.caption)
            }.foregroundStyle(.secondary)
        }
    }
}

private struct RunningRecordDetail: View {
    let ranking: RunningRecordRanking
    let best: RunningRecordAttempt
    let runs: [UUID: Run]
    let unit: DistanceUnit
    @State private var expanded = false

    var body: some View {
        List {
            Section {
                if let source = runs[best.id] {
                    NavigationLink { RunDetailView(run: source) } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            Label("Current running PR", systemImage: "star.fill")
                                .font(.subheadline.weight(.semibold)).foregroundStyle(.tint)
                            Text(ranking.kind.format(best.value, unit: unit)).font(.largeTitle.bold()).monospacedDigit()
                            if case .adjustedTime(let meters) = ranking.kind {
                                Text("Adjusted pace · \(RunFormat.pace(best.value * 1000 / meters, unit: unit))")
                                    .font(.subheadline).foregroundStyle(.secondary)
                            }
                            Text(best.workout).font(.headline)
                            Text(best.date).font(.subheadline).foregroundStyle(.secondary)
                            best.hills(unit: unit)
                        }.padding(.vertical, 5).frame(maxWidth: .infinity, alignment: .leading)
                    }.accessibilityHint("Opens the workout summary")
                }
            }
            Section("Workout totals") {
                LabeledContent("Run distance", value: RunFormat.distance(best.run.distance, unit: unit))
                LabeledContent("Moving time", value: RunFormat.duration(best.run.duration))
            }
            Section {
                DisclosureGroup(isExpanded: $expanded) {
                    ForEach(ranking.closestOthers) { attempt in
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(attempt.workout).font(.headline)
                                Text(attempt.date).font(.caption).foregroundStyle(.secondary)
                                attempt.hills(unit: unit)
                            }
                            Spacer()
                            VStack(alignment: .trailing, spacing: 3) {
                                Text(ranking.kind.format(attempt.value, unit: unit)).monospacedDigit()
                                Text(attempt.value == best.value ? "Tied PR" : ranking.kind.format(abs(best.value - attempt.value), unit: unit) + " off PR")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }.accessibilityElement(children: .combine)
                    }
                } label: {
                    Text("\(ranking.kind.attemptTitle) (\(ranking.closestOthers.count))")
                }.disabled(ranking.closestOthers.isEmpty)
            } footer: {
                if case .adjustedTime = ranking.kind {
                    Text("Adjusted time estimates how long this distance would take at the same effort on flat ground.")
                }
            }
        }.navigationTitle(ranking.kind.title)
    }
}
