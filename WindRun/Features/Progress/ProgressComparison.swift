import Charts
import MapKit
import SwiftData
import SwiftUI

private enum ComparisonPalette {
    case standard, colorBlind

    private static let standardColors = [
        Color(red: 0, green: 109 / 255, blue: 128 / 255),
        Color(red: 183 / 255, green: 70 / 255, blue: 117 / 255),
        Color(red: 36 / 255, green: 38 / 255, blue: 49 / 255)
    ]
    private static let colorBlindColors = [
        Color(red: 0, green: 68 / 255, blue: 136 / 255),
        Color(red: 221 / 255, green: 170 / 255, blue: 51 / 255),
        Color(red: 187 / 255, green: 85 / 255, blue: 102 / 255)
    ]

    subscript(_ index: Int) -> Color {
        let colors = self == .colorBlind ? Self.colorBlindColors : Self.standardColors
        if index < colors.count { return colors[index] }
        return Color(hue: (Double(index) * 0.618034).truncatingRemainder(dividingBy: 1), saturation: 0.65, brightness: 0.85)
    }
}

private let chartStrokes = [
    StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round),
    StrokeStyle(lineWidth: 2, dash: [6, 6]),
    StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round, dash: [1, 6])
]

struct ComparisonSuggestions {
    let startingRunID: UUID?
    let latestID: UUID?
    let previousID: UUID?
    let bestID: UUID?

    init(group: ProgressGroup, runs: [Run], startingRunID: UUID? = nil) {
        self.startingRunID = startingRunID
        latestID = runs.first?.runID
        let reference = runs.first { $0.runID == startingRunID } ?? runs.first
        previousID = reference.flatMap { current in runs.first { $0.startDate < current.startDate }?.runID }
        bestID = runs.compactMap { run in group.rank(run).map { (run.runID, $0) } }.min { $0.1 < $1.1 }?.0
    }

    func role(_ run: Run) -> String {
        if run.runID == startingRunID { return run.runID == bestID ? "Current · Best" : "Current" }
        var roles: [String] = []
        if latestID == run.runID { roles.append("Latest") }
        if run.runID == previousID { roles.append("Previous") }
        if run.runID == bestID { roles.append("Best") }
        return roles.joined(separator: " · ")
    }
}

struct ProgressComparison: View {
    let group: ProgressGroup
    let importLabels: [UUID: String]?
    let runs: [Run]
    @AppStorage(DistanceUnit.storageKey) private var unit = DistanceUnit.kilometers
    @State private var selected: [UUID] = []
    @State private var suggestions: ComparisonSuggestions?
    @State private var series: [ComparisonSeries] = []
    @State private var showsEntireIntervalRun = false
    @State private var cursor: Double?
    @State private var picking = false
    @AppStorage(RunChartColor.colorBlindKey) private var colorBlind = false
    private var palette: ComparisonPalette { colorBlind ? .colorBlind : .standard }
    @State private var expandsRoutes = false
    @AppStorage(BodyWeight.storageKey) private var bodyWeight: Double = 0

    @Query(sort: \Run.startDateValue, order: .reverse) private var history: [Run]
    private var completed: [Run] { Run.completedSessions(in: history) }
    private var mixed: Bool { series.contains { ProgressGroup($0.run) != group } }

    init(group: ProgressGroup, runs: [Run], suggestions: ComparisonSuggestions? = nil,
         initialSeries: [ComparisonSeries] = [], importLabels: [UUID: String]? = nil) {
        self.importLabels = importLabels
        self.group = group
        self.runs = runs
        _suggestions = State(initialValue: suggestions)
        _selected = State(initialValue: initialSeries.map(\.id))
        _series = State(initialValue: initialSeries)
    }

    /// The line over the charts: a saved workout is a "Workout", as on its run page, and a distance or timed
    /// run is named by its type.
    static func caption(for group: ProgressGroup) -> String {
        if case .plan = group { return "Workout" }
        return group.type.name(for: group.sport)
    }

    private var axis: ComparisonAxis {
        if mixed { return .time }
        switch group.type {
        case .intervals: return showsEntireIntervalRun ? .time : .rep
        case .distance: return .distance
        default: return .time
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LayoutMetrics.sectionSpacing) {
                if let importLabels {
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(Array(series.enumerated()), id: \.element.id) { index, session in
                            HStack(alignment: .firstTextBaseline) {
                                Text("\(index + 1)").font(.caption.bold().monospacedDigit())
                                    .frame(width: 24, height: 24).background(.quaternary, in: Circle())
                                Text(importLabels[session.id] ?? "").font(.subheadline)
                            }
                        }
                    }
                    summary
                } else {
                    HStack {
                        Text(mixed ? "Selected workouts" : (group.isOpen ? group.title(unit) : Self.caption(for: group)))
                            .font(.subheadline).foregroundStyle(.secondary)
                        Spacer()
                        Button("Change sessions", systemImage: "slider.horizontal.3") {
                            picking = true
                        }.font(.subheadline)
                    }
                }
                if importLabels == nil || series.contains(where: { !$0.coordinates.isEmpty }) { routes }
                if !mixed && group.type == .intervals {
                    Picker("Workout detail", selection: $showsEntireIntervalRun) {
                        Text("Work reps").tag(false)
                        Text("Entire run").tag(true)
                    }.pickerStyle(.segmented)
                }
                ForEach([RunChartMetric.pace, .elevation, .heart, .cadence], id: \.self) { metric in
                    if importLabels == nil || series.contains(where: { !($0.lines[metric] ?? []).isEmpty }) {
                        ComparisonPlot(metric: metric, axis: axis, unit: unit, series: series, palette: palette, cursor: $cursor) { legend }
                    }
                }
                if importLabels == nil { summary }
            }.padding()
        }
        .navigationTitle(importLabels == nil ? (mixed ? "Compare sessions" : group.title(unit)) : "Workout details")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: axis) { cursor = nil }
        .task {
            guard selected.isEmpty else { return }
            let defaults = ComparisonSuggestions(group: group, runs: runs)
            suggestions = defaults
            var ids = Array(runs.prefix(group.isOpen ? 1 : 2).map(\.runID))
            if let best = defaults.bestID, !ids.contains(best) { ids.append(best) }
            apply(ids)
            if group.isOpen && runs.count > 1 { picking = true }
        }
        .sheet(isPresented: $picking) {
            SessionPicker(runs: completed, unit: unit, role: { suggestions?.role($0) ?? "" }, initial: selected, apply: apply)
        }
        .traceScreen("Compare runs")
    }

    private func apply(_ ids: [UUID]) {
        let previous = Dictionary(series.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let chosen = ids.compactMap { id in completed.first { $0.runID == id } }
        selected = chosen.map(\.runID)
        series = chosen.map { previous[$0.runID] ?? ComparisonSeries.cached($0) }
        cursor = nil
    }

    private var legend: some View { sessionLegend(routes: false) }

    private func sessionLegend(routes: Bool) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: 18) { legendItems(routes: routes) }.fixedSize(horizontal: true, vertical: false)
            VStack(alignment: .leading, spacing: 8) { legendItems(routes: routes) }
        }
    }

    @ViewBuilder private func legendItems(routes: Bool) -> some View {
        ForEach(Array(series.enumerated()), id: \.element.id) { index, session in
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    sessionLine(index, routes: routes)
                    if importLabels != nil { Text("#\(index + 1)") }
                    Text(RunFormat.distance(session.run.distanceMeters, unit: unit))
                }.font(.subheadline.bold())
                Text(session.run.startDate, format: .dateTime.month().day().hour().minute())
                    .font(.caption).foregroundStyle(.secondary)
                if let role = suggestions?.role(session.run), !role.isEmpty {
                    Text(role).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }

    private func sessionLine(_ index: Int, routes: Bool = false) -> some View {
        Path { path in
            path.move(to: CGPoint(x: 0, y: 3))
            path.addLine(to: CGPoint(x: 20, y: 3))
        }
        .stroke(palette[index], style: routes ? StrokeStyle(lineWidth: ComparisonRouteLanes.inlineWidth, lineCap: .round) : chartStrokes[index % chartStrokes.count])
        .frame(width: 20, height: 6)
        .accessibilityHidden(true)
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Session summaries").font(.headline)
            ViewThatFits(in: .horizontal) {
                summaryGrid
                ScrollView(.horizontal) { summaryGrid.fixedSize(horizontal: true, vertical: false) }
            }
        }
        .windRunCard()
    }

    private var summaryGrid: some View {
        Grid(alignment: .trailing, horizontalSpacing: 8, verticalSpacing: 0) {
            GridRow(alignment: .bottom) {
                Text("Metric").font(.caption.bold()).gridColumnAlignment(.leading)
                ForEach(Array(series.enumerated()), id: \.element.id) { index, session in
                    VStack(alignment: .trailing, spacing: 4) {
                        sessionLine(index)
                        if importLabels != nil { Text("#\(index + 1)") }
                        Text(session.run.startDate, format: .dateTime.month().day())
                        if series.contains(where: { $0.id != session.id && Calendar.current.isDate($0.run.startDate, inSameDayAs: session.run.startDate) }) {
                            Text(session.run.startDate, format: .dateTime.hour().minute()).font(.caption2)
                        }
                    }
                    .font(.caption.bold())
                }
            }
            tableHeading("Run totals")
            row("Distance") { RunFormat.distance($0.run.distanceMeters, unit: unit) }
            if importLabels != nil {
                row("Elapsed time") { session in
                    session.run.endDate.map { RunFormat.duration($0.timeIntervalSince(session.run.startDate)) } ?? "—"
                }
            }
            row("Moving time") { RunFormat.duration($0.run.activeDuration()) }
            row("Paused") { RunFormat.duration($0.run.pausedDuration()) }
            row("Average pace") { RunFormat.pace($0.run.pace(), unit: unit) }
            if series.contains(where: { !$0.work.isEmpty }) {
                tableHeading("Work intervals")
                row("Work time") { s in s.work.isEmpty ? "—" : RunFormat.duration(s.work.reduce(0) { $0 + $1.seconds }) }
            }
            if !mixed && group.type == .intervals, case .plan(let plan) = group {
                let work = plan.timeline.enumerated().filter { $0.element.kind == .work && !$0.element.isWalk }
                ForEach(Array(work.enumerated()), id: \.element.offset) { index, step in
                    row("Rep \(index + 1)") { session in
                        guard let rep = session.work.first(where: { $0.id == step.offset }) else { return "—" }
                        if case .time = step.element.goal { return RunFormat.distance(rep.meters, unit: unit) }
                        return RunFormat.duration(rep.seconds)
                    }
                }
            }
            if importLabels == nil || series.contains(where: { $0.heartStats != nil }) {
                tableHeading("Heart rate")
                row("Average") { RunFormat.heartRate($0.heartStats?.mean) }
                row("Minimum") { RunFormat.heartRate($0.heartStats?.minimum) }
                row("Maximum") { RunFormat.heartRate($0.heartStats?.maximum) }
                row("Variance") { $0.heartStats.map { RunFormat.heartRateVariance($0.variance) } ?? "—" }
            }
            if importLabels == nil || series.contains(where: { $0.steps != nil }) {
                tableHeading("Stride")
                row("Cadence") { RunFormat.cadence(Run.meanCadence(steps: $0.steps, seconds: $0.run.activeDuration())) }
                row("Steps") { $0.steps.map { RunFormat.steps($0) } ?? "—" }
            }
            tableHeading("Elevation and energy")
            row("Climb") { ($0.run.importedClimbMetersValue ?? $0.elevation?.gain).map { RunFormat.elevation($0, unit: unit) } ?? "—" }
            row("Descent") { $0.elevation.map { RunFormat.elevation($0.loss, unit: unit) } ?? "—" }
            row("Calories") { RunFormat.calories($0.calories(bodyWeight: bodyWeight)) }
            row("Hill calories") { session in
                guard let calories = session.calories(bodyWeight: bodyWeight), let energy = session.energy else { return "—" }
                let adjustment = Int((calories * energy.hillShare).rounded())
                return "\(adjustment.formatted(.number.sign(strategy: .always(includingZero: false)))) kcal"
            }
            if importLabels == nil {
                GridRow {
                    Text("Full run").padding(.top, 8)
                    ForEach(series) { session in
                        NavigationLink("Open") { RunDetailView(run: session.run) }
                            .padding(.top, 8)
                            .accessibilityLabel("Open run from \(session.run.startDate.formatted())")
                    }
                }
            }
        }
        .backgroundPreferenceValue(MetricRowBounds.self) { bounds in
            GeometryReader { proxy in
                ForEach(bounds.indices.filter { !$0.isMultiple(of: 2) }, id: \.self) { index in
                    let rect = proxy[bounds[index]]
                    Rectangle().fill(Color(uiColor: .quaternarySystemFill))
                        .frame(width: proxy.size.width, height: rect.height)
                        .position(x: proxy.size.width / 2, y: rect.midY)
                }
            }.accessibilityHidden(true).allowsHitTesting(false)
        }
        .font(.footnote.monospacedDigit())
    }

    private func tableHeading(_ name: String) -> some View {
        Text(name)
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 12)
            .padding(.bottom, 4)
            .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder
    private func row(_ name: String, value: @escaping (ComparisonSeries) -> String) -> some View {
        GridRow {
            Text(name).padding(.vertical, 6)
                .frame(maxHeight: .infinity)
                .anchorPreference(key: MetricRowBounds.self, value: .bounds) { [$0] }
                .gridColumnAlignment(.leading)
            ForEach(series) { session in
                let reading = value(session)
                Text(reading)
                    .fixedSize(horizontal: true, vertical: false)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .accessibilityLabel("\(session.run.startDate.formatted(date: .abbreviated, time: .shortened)), \(name), \(reading)")
            }
        }
        Divider().gridCellUnsizedAxes(.horizontal)
    }

    private var routes: some View {
        VStack(alignment: .leading, spacing: LayoutMetrics.compactSpacing) {
            HStack {
                Text("Routes").font(.headline)
                Spacer()
                if series.contains(where: { !$0.coordinates.isEmpty }) {
                    ExpandChartButton(title: "Routes") { expandsRoutes = true }
                }
            }
            if series.allSatisfy({ $0.coordinates.isEmpty }) { ContentUnavailableView("No recorded routes", systemImage: "map") }
            else {
                routeMap(interactive: false)
                .frame(height: 220)
                .clipShape(.rect(cornerRadius: LayoutMetrics.compactCornerRadius))
                    .simultaneousGesture(TapGesture().onEnded { expandsRoutes = true })
                sessionLegend(routes: true)
                ForEach(series.filter { $0.coordinates.isEmpty }) { session in
                    Text("\(session.run.startDate.formatted(.dateTime.month().day())) · No recorded route")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .windRunCard()
        .chartFullScreenCover(isPresented: $expandsRoutes) {
            FullScreenChart(title: "Routes", unit: nil, detail: nil, showsZoomHint: false) {
                VStack(alignment: .leading) {
                    sessionLegend(routes: true)
                    routeMap(interactive: true)
                }
            }
        }
    }

    /// Only the full-screen map pans and zooms. Inline it stays still so swipes and scrolling on the page keep working.
    private func routeMap(interactive: Bool) -> some View {
        ComparisonRouteMap(series: series, interactive: interactive, palette: palette)
            .id(palette)
            .id(selected)
    }
}

private struct ComparisonRouteMap: UIViewRepresentable {
    let series: [ComparisonSeries]
    let interactive: Bool
    let palette: ComparisonPalette

    func makeCoordinator() -> Coordinator {
        Coordinator(palette: palette, width: interactive ? ComparisonRouteLanes.expandedWidth : ComparisonRouteLanes.inlineWidth)
    }

    // The parent keys this view by selection so an unrelated update preserves the camera.
    func makeUIView(context: Context) -> MKMapView {
        let map = MKMapView()
        map.delegate = context.coordinator
        map.pointOfInterestFilter = .excludingAll
        map.isScrollEnabled = interactive
        map.isZoomEnabled = interactive
        map.isPitchEnabled = false
        map.isRotateEnabled = false
        let lanes = ComparisonRouteLanes(routes: series.map(\.coordinates))
        var bounds = MKMapRect.null
        for (index, session) in series.enumerated() {
            for (stretchIndex, stretch) in session.coordinates.enumerated() {
                guard let first = stretch.first else { continue }
                let overlay: MKShape & MKOverlay
                if stretch.count == 1 {
                    overlay = MKCircle(center: first, radius: 6)
                } else {
                    let vertices = lanes.routes[index][stretchIndex]
                    overlay = MKPolyline(points: vertices.map(\.point), count: vertices.count)
                    context.coordinator.lanes[ObjectIdentifier(overlay)] = vertices
                }
                context.coordinator.styles[ObjectIdentifier(overlay)] = index
                map.addOverlay(overlay)
                bounds = bounds.union(overlay.boundingMapRect)
            }
        }
        if !bounds.isNull {
            map.setVisibleMapRect(bounds, edgePadding: UIEdgeInsets(top: 24, left: 24, bottom: 24, right: 24), animated: false)
        }
        return map
    }

    func updateUIView(_ map: MKMapView, context: Context) {}

    final class Coordinator: NSObject, MKMapViewDelegate {
        let palette: ComparisonPalette
        let width: CGFloat

        init(palette: ComparisonPalette, width: CGFloat) {
            self.palette = palette
            self.width = width
        }

        var lanes: [ObjectIdentifier: [ComparisonRouteLanes.Vertex]] = [:]
        var styles: [ObjectIdentifier: Int] = [:]

        func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            guard let index = styles[ObjectIdentifier(overlay)] else { return MKOverlayRenderer(overlay: overlay) }
            let color = palette[index]
            if let circle = overlay as? MKCircle {
                let renderer = MKCircleRenderer(circle: circle)
                renderer.fillColor = UIColor(color)
                return renderer
            }
            guard let line = overlay as? MKPolyline else { return MKOverlayRenderer(overlay: overlay) }
            return RouteStrokeRenderer(line, vertices: lanes[ObjectIdentifier(line)] ?? [], color: UIColor(color), width: width, outlined: palette == .colorBlind && index == 1)
        }
    }

    private final class RouteStrokeRenderer: MKOverlayRenderer {
        private let vertices: [ComparisonRouteLanes.Vertex]
        private let width: CGFloat
        private let outlined: Bool
        private let color: CGColor

        init(_ line: MKPolyline, vertices: [ComparisonRouteLanes.Vertex], color: UIColor, width: CGFloat, outlined: Bool) {
            self.width = width
            self.outlined = outlined
            self.vertices = vertices
            self.color = color.cgColor
            super.init(overlay: line)
        }

        override func draw(_ mapRect: MKMapRect, zoomScale: MKZoomScale, in context: CGContext) {
            context.setStrokeColor(color)
            context.setLineWidth(width / zoomScale)
            context.setLineCap(.round)
            context.setLineJoin(.round)
            context.beginPath()
            for (i, vertex) in vertices.enumerated() {
                let p = point(for: vertex.position(at: zoomScale, width: width))
                if i == 0 { context.move(to: p) } else { context.addLine(to: p) }
            }
            if outlined, let path = context.path {
                context.setStrokeColor(UIColor(white: 0.18, alpha: 1).cgColor)
                context.setLineWidth(width / zoomScale)
                context.strokePath()
                context.addPath(path)
                context.setStrokeColor(color)
                context.setLineWidth((width - 1) / zoomScale)
            }
            context.strokePath()
        }
    }
}

private struct MetricRowBounds: PreferenceKey {
    static var defaultValue: [Anchor<CGRect>] { [] }
    static func reduce(value: inout [Anchor<CGRect>], nextValue: () -> [Anchor<CGRect>]) {
        value.append(contentsOf: nextValue())
    }
}

struct SessionPicker: View {
    let runs: [Run]
    let unit: DistanceUnit
    let role: (Run) -> String
    let apply: ([UUID]) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    private let index = WorkoutSearchIndex.shared
    @State private var editing: [UUID]

    init(runs: [Run], unit: DistanceUnit, role: @escaping (Run) -> String,
         initial: [UUID], apply: @escaping ([UUID]) -> Void) {
        self.runs = runs
        self.unit = unit
        self.role = role
        self.apply = apply
        _editing = State(initialValue: initial)
    }

    var body: some View {
        NavigationStack {
            List {
                let pinned = editing.compactMap { id in runs.first { $0.runID == id } }
                Section("Selected · \(pinned.count) of 3") { ForEach(pinned) { row($0) } }
                let suggestions = runs.filter { !editing.contains($0.runID) && !role($0).isEmpty }
                if !suggestions.isEmpty {
                    Section("Suggestions") { ForEach(suggestions) { row($0) } }
                }
                let searching = !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                let intent = WorkoutSearchEngine.parse(query)
                let records = runs.map { WorkoutSearchRecord(run: $0, facts: index.facts[$0.runID]) }
                let result = WorkoutSearchEngine.search(intent, in: records, blockIndex: index.blockIndex)
                let byID = Dictionary(runs.map { ($0.runID, $0) }, uniquingKeysWith: { first, _ in first })
                let matches = Self.matchingIDs(result, in: records).compactMap { byID[$0] }.filter { run in
                    !editing.contains(run.runID) && !suggestions.contains { $0.runID == run.runID }
                }
                Section(!searching ? "All workouts" : (intent.sort.ranks ? intent.sort.label : "Matching workouts")) {
                    ForEach(matches) { row($0) }
                    if searching && matches.isEmpty { Text("No additional matches").foregroundStyle(.secondary) }
                }
            }
            .searchable(text: $query, prompt: "Search all workouts")
            .task(id: runs.map(\.runID)) { await index.update(for: runs) }
            .navigationTitle("Compare sessions")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Compare") { apply(editing); dismiss() }.disabled(editing.isEmpty)
                }
            }
        }.allowsLandscape().scrollEdgeEffectStyle(.soft, for: .all)
    }
    /// A city in more than one state lists the workouts from each of them here; History asks which.
    private static func matchingIDs(_ result: WorkoutSearchResult, in records: [WorkoutSearchRecord]) -> [UUID] {
        guard !result.placeChoices.isEmpty else { return result.ids }
        let found = Set(result.placeChoices.flatMap { choice in
            var one = result.appliedIntent
            one.filters.removeAll { if case .place = $0 { true } else { false } }
            one.filters.append(.place(choice))
            return WorkoutSearchEngine.search(one, in: records).ids
        })
        return records.map(\.id).filter(found.contains)
    }

    private func row(_ run: Run) -> some View {
        let checked = editing.contains(run.runID)
        return Button {
            if checked { editing.removeAll { $0 == run.runID } }
            else if editing.count < 3 { editing.append(run.runID) }
        } label: {
            HStack {
                VStack(alignment: .leading) {
                    Text(run.intervalPlan?.name ?? run.coachWorkout?.title ?? ProgressGroup(run)?.type.name(for: run.sport) ?? run.sport.name).font(.headline)
                    Text(run.startDate, format: .dateTime.month().day().year().hour().minute())
                    Text("\(RunFormat.distance(run.distanceMeters, unit: unit)) · \(RunFormat.duration(run.activeDuration()))")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer()
                Text(role(run)).font(.caption)
                Image(systemName: checked ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(checked ? Color.accentColor : .secondary)
            }
        }.disabled(!checked && editing.count == 3)
        .accessibilityAddTraits(checked ? .isSelected : [])
    }

}

private struct ComparisonPlot<Legend: View>: View {
    let metric: RunChartMetric
    let axis: ComparisonAxis
    let unit: DistanceUnit
    let series: [ComparisonSeries]
    let palette: ComparisonPalette
    @Binding var cursor: Double?
    @ViewBuilder let legend: Legend
    private func points(_ s: ComparisonSeries) -> [ComparisonPoint] {
        if axis == .distance && s.coordinates.isEmpty { return [] }
        return (axis == .rep ? s.reps : s.lines)[metric] ?? []
    }

    private var domain: ClosedRange<Double> {
        switch axis {
        case .rep: return 1...Double(max(2, series.map(\.repCount).max() ?? 2))
        case .time: return 0...max(1, (series.map { $0.run.activeDuration() }.max() ?? 0) / 60)
        case .distance: return 0...max(0.1, (series.map { $0.run.distanceMeters }.max() ?? 0) / unit.meters)
        }
    }

    private var minimumSpan: Double {
        switch axis {
        case .time, .rep: 1
        case .distance: 100 / unit.meters
        }
    }

    private var title: String { metric == .elevation ? "Elevation from start" : metric.rawValue }

    var body: some View {
        let datasets = series.map(points)
        return MetricChartCard(metric: metric, unit: unit, name: title, axis: chartAxis,
                               hasData: datasets.contains { !$0.isEmpty },
                               distributions: {
            series.enumerated().map { index, session in
                DistributionSeries(name: session.run.startDate.formatted(.dateTime.month().day()),
                                   rawValues: datasets[index].map(\.value), metric: metric, unit: unit,
                                   color: palette[index], dash: chartStrokes[index % chartStrokes.count].dash)
            }
        }, legend: { legend }) { expanded in
            plot(expanded: expanded, datasets: datasets)
        }
    }

    private var chartAxis: MetricChartAxis {
        switch axis {
        case .rep: .reps
        case .time: .time
        case .distance: .distance
        }
    }

    private func plot(expanded: Bool, datasets: [[ComparisonPoint]]) -> some View {
        let values = datasets.flatMap { $0.map { metric.value($0.value, unit: unit) } }
        let minY = values.min() ?? 0, maxY = values.max() ?? 1
        let pad = max((maxY - minY) * 0.15, 1)
        return VStack(alignment: .leading, spacing: LayoutMetrics.compactSpacing) {
            if let cursor {
                Text(xLabel(cursor)).font(.caption).foregroundStyle(.secondary)
            }
            if values.isEmpty {
                Text("No recorded \(metric.rawValue.lowercased()) for this comparison.")
                    .font(.subheadline).foregroundStyle(.secondary)
            } else {
                ZoomableChart(domain: domain, minimumSpan: minimumSpan, plotInset: 8) { window in
                    Chart {
                        ForEach(datasets.indices, id: \.self) { i in
                            ForEach(datasets[i]) { p in
                                let x = axis.x(p, unit: unit)
                                let y = metric.value(p.value, unit: unit)
                                LineMark(x: .value("Position", x), y: .value(metric.rawValue, y),
                                         series: .value("Session segment", "\(i)-\(p.segment)"))
                                    .foregroundStyle(palette[i])
                                    .lineStyle(StrokeStyle(lineWidth: 2.2, dash: chartStrokes[i % chartStrokes.count].dash))
                                if axis == .rep {
                                    PointMark(x: .value("Rep", x), y: .value(metric.rawValue, y))
                                        .foregroundStyle(palette[i]).symbolSize(30)
                                }
                            }
                        }
                        if let cursor { RuleMark(x: .value("Selection", cursor)).foregroundStyle(.secondary.opacity(0.5)) }
                    }
                    .chartXScale(domain: window, range: .plotDimension(startPadding: 8, endPadding: 8))
                    .chartYScale(domain: (minY - pad)...(maxY + pad))
                    .chartYAxis {
                        AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { value in
                            AxisGridLine()
                            if let v = value.as(Double.self) { AxisValueLabel { Text(metric.label(v)) } }
                        }
                    }
                    .chartXAxis {
                        if axis == .rep { AxisMarks(values: .stride(by: max(1, ((window.upperBound - window.lowerBound) / 8).rounded(.up)))) { AxisValueLabel(centered: false) } }
                        else { AxisMarks(values: .automatic(desiredCount: 4)) }
                    }
                    .chartXAxisLabel(axis == .rep ? "Work rep" : axis == .time ? "Moving time (min)" : "Distance (\(unit.symbol))")
                    .chartXSelection(value: Binding(get: { cursor }, set: { if let x = $0 { cursor = axis == .rep ? x.rounded() : x } }))
                }
                .frame(height: expanded ? nil : 148)
                if cursor != nil || datasets.contains(where: \.isEmpty) {
                    ChartReadouts {
                        ForEach(series.indices, id: \.self) { index in
                            if let cursor, let first = datasets[index].first, let last = datasets[index].last,
                               cursor >= axis.x(first, unit: unit), cursor <= axis.x(last, unit: unit),
                               let nearest = datasets[index].min(by: { abs(axis.x($0, unit: unit) - cursor) < abs(axis.x($1, unit: unit) - cursor) }) {
                                Text("\(series[index].run.startDate.formatted(.dateTime.month().day())) · \(metric.label(metric.value(nearest.value, unit: unit))) \(metric.unit(unit))").font(.caption)
                            } else if datasets[index].isEmpty {
                                Text("\(series[index].run.startDate.formatted(.dateTime.month().day())) · No data").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        }
    }

    private func xLabel(_ x: Double) -> String {
        switch axis {
        case .rep: "Rep \(Int(x.rounded()))"
        case .time: RunFormat.duration(max(0, x * 60))
        case .distance: RunFormat.distance(max(0, x * unit.meters), unit: unit)
        }
    }
}
