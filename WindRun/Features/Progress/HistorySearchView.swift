import SwiftData
import SwiftUI

struct HistorySearchView: View {
    @Query(sort: \Run.startDateValue, order: .reverse) private var history: [Run]
    /// A search to start with, such as workouts like one run.
    var initial: WorkoutSearchFilter? = nil
    let close: () -> Void
    private let index = WorkoutSearchIndex.shared

    var body: some View {
        let runs = Run.completedSessions(in: history)
        // Keep SwiftData projection outside the view that observes each keystroke.
        HistorySearchContent(records: runs.map { WorkoutSearchRecord(run: $0, facts: index.facts[$0.runID]) },
                             byID: Dictionary(runs.map { ($0.runID, $0) }, uniquingKeysWith: { first, _ in first }),
                             index: index, initial: initial, close: close)
            .task(id: runs.map(\.runID)) { await index.update(for: runs, pruning: true) }
    }
}

private struct HistorySearchContent: View {
    let records: [WorkoutSearchRecord]
    let byID: [UUID: Run]
    let index: WorkoutSearchIndex
    let initial: WorkoutSearchFilter?
    let close: () -> Void
    @AppStorage(DistanceUnit.storageKey) private var unit = DistanceUnit.kilometers
    @State private var recent = WorkoutSearchRecents.load()
    @State private var search = WorkoutSearchSession()
    @AppStorage(WorkoutSearchFeedback.enabledKey) private var feedbackEnabled = false
    @State private var feedbackID = UUID()
    @State private var labeled = false
    @State private var pickingWorkout = false
    @State private var saveFailed = false
    @State private var editedFilters = false
    @State private var selectedRun: Run?
    @State private var showsAllRanked = false
    @FocusState private var searchFocused: Bool
    /// "Fastest" or "longest" ranks every workout, so the top few come first.
    private static let rankedPreview = 5

    var body: some View {
        let result = WorkoutSearchEngine.search(search.intent, in: records, blockIndex: index.blockIndex)
        Group {
            List {
                if search.query.isEmpty {
                    suggestionChips
                    if !recent.isEmpty {
                        Section {
                            ForEach(recent, id: \.self) { phrase in recentRow(phrase) }
                        } header: {
                            sectionHeader("Recents") {
                                Button("Clear") { WorkoutSearchRecents.clear(); recent = [] }
                                    .font(.subheadline)
                                    .accessibilityIdentifier("clearRecentSearches")
                            }
                        }
                    }
                    Section {
                        NavigationLink { ProgressHomeView() } label: {
                            Label { Text("Workout trends and comparisons") } icon: { iconTile("chart.bar.xaxis") }
                        }
                        NavigationLink {
                            RunningRecordsView(records: records, runs: byID, index: index)
                        } label: {
                            Label { Text("Personal records") } icon: { iconTile("trophy.fill") }
                        }
                        if feedbackEnabled {
                            NavigationLink { SearchFeedbackComparison(records: records) } label: {
                                Label { Text("Compare saved search feedback") } icon: { iconTile("checklist") }
                            }
                            .disabled(index.locating || index.indexing)
                        }
                    }
                }
                filters(for: result)
                if search.pending != nil {
                    ProgressView("Interpreting search…")
                } else if let notice = search.notice {
                    Text(notice).font(.footnote).foregroundStyle(.secondary)
                }
                if !result.placeChoices.isEmpty {
                    Section {
                        ForEach(result.placeChoices, id: \.self) { place in
                            Button { editedFilters = true; search.choosePlace(place) } label: {
                                Label { Text(place).foregroundStyle(.primary) } icon: { iconTile("mappin.and.ellipse") }
                            }
                            .accessibilityLabel(place)
                        }
                    } header: {
                        sectionHeader("Which Starting Place?")
                    }
                } else {
                    if !result.ids.isEmpty || search.query.isEmpty {
                        let ranked = !search.query.isEmpty && result.appliedIntent.sort.ranks
                        // Personal bests are one row per best held, so the list is short and shows whole.
                        let previews = ranked && !showsAllRanked && result.appliedIntent.sort != .personalBests
                        let shown = previews ? Array(result.ids.prefix(Self.rankedPreview)) : result.ids
                        Section {
                            ForEach(shown, id: \.self) { id in
                                if let run = byID[id] { resultRow(run, marks: result.marks[id] ?? [], applied: result.appliedIntent) }
                            }
                            if shown.count < result.ids.count {
                                Button("Show all \(result.ids.count)") { showsAllRanked = true }
                                    .accessibilityIdentifier("showAllRanked")
                            }
                        } header: {
                            sectionHeader(search.query.isEmpty ? "All Workouts" : (ranked ? Self.sortLabel(result.appliedIntent) : "Best Matches"))
                        }
                    }
                    if !search.query.isEmpty && !result.closeIDs.isEmpty && search.pending == nil {
                        Section {
                            ForEach(result.closeIDs, id: \.self) { id in
                                if let run = byID[id] {
                                    resultRow(run, misses: result.misses[id] ?? [], marks: result.marks[id] ?? [], applied: result.appliedIntent)
                                }
                            }
                        } header: {
                            // With no best match, say so above the list, where it reads first.
                            if result.ids.isEmpty {
                                Text("No exact matches. These come close.").textCase(nil)
                            } else {
                                sectionHeader("Close Matches")
                            }
                        }
                        .accessibilityIdentifier("closeMatches")
                    } else if result.ids.isEmpty && search.pending == nil && !search.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        if index.indexing && ([.mostClimb, .bestEffort, .personalBests, .recordsSet].contains(search.intent.sort) || search.intent.filters.contains(where: { Self.needsFacts($0) })) {
                            ProgressView("Reading workout routes…")
                        } else if index.locating && (!search.intent.terms.isEmpty || search.intent.filters.contains(where: { if case .place = $0 { true } else { false } })) {
                            ProgressView("Looking up workout locations…")
                        } else {
                            if feedbackEnabled && !editedFilters {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("No matching workouts").font(.headline)
                                    Text("Your recorded workout history has no matches for this search.")
                                        .font(.subheadline).foregroundStyle(.secondary)
                                }
                                if labeled { Label("Feedback saved", systemImage: "checkmark") }
                                else {
                                    Button("No match is right") { saveFeedback(nil) }
                                    Button("I expected a workout") { pickingWorkout = true }.disabled(records.isEmpty)
                                }
                            } else {
                                ContentUnavailableView("No matching workouts", systemImage: "magnifyingglass",
                                                       description: Text("Your recorded workout history has no matches for this search."))
                            }
                        }
                    }
                }
            }
            .navigationDestination(item: $selectedRun) { run in
                SearchRunDetail(run: run).onAppear { remember(search.query) }
            }
            .sheet(isPresented: $pickingWorkout) {
                NavigationStack {
                    List(records, id: \.id) { row in
                        Button {
                            saveFeedback(row.id)
                            pickingWorkout = false
                        } label: {
                            VStack(alignment: .leading) {
                                Text(row.title.isEmpty ? row.sport.capitalized : row.title)
                                Text("\(row.date.formatted()) · \(RunFormat.distance(row.distance, unit: unit))")
                            }
                        }
                        .accessibilityIdentifier("feedbackWorkout")
                    }
                    .navigationTitle("Expected workout")
                    .toolbar { Button("Cancel") { pickingWorkout = false } }
                }
            }
            .onAppear {
                search.places = WorkoutSearchPlaceNames.known(in: records)
                if let initial, search.query.isEmpty { search.seed(initial) }
            }
            #if DEBUG
            .task {
                guard ProgressDemo.testsSearch, initial == nil, search.query.isEmpty else { return }
                try? await Task.sleep(for: .milliseconds(350))
                guard !Task.isCancelled else { return }
                searchFocused = true
            }
            #endif
            .onChange(of: WorkoutSearchPlaceNames.known(in: records)) { _, places in search.places = places }
            .onChange(of: search.query) {
                feedbackID = UUID()
                labeled = false
                editedFilters = false
                showsAllRanked = false
            }
            .alert("Could not save feedback", isPresented: $saveFailed) { Button("OK") {} }
            .listSectionSpacing(.compact)
            .contentMargins(.top, 4, for: .scrollContent)
            .navigationTitle("Search history")
            .toolbar(.hidden, for: .navigationBar)
            // The search box sits at the top with a round close button beside it, as in Apple Maps.
            .safeAreaBar(edge: .top) { searchBar }
        }
        .task(id: search.pending) {
            guard let submission = search.pending else { return }
            await search.interpret(submission) { text in
                #if DEBUG
                if ProgressDemo.testsSearch {
                    if ProcessInfo.processInfo.arguments.contains("-holdSearchInterpretation") {
                        // Editing the query cancels this task. Keep the fixture pending until
                        // that edit so the UI test does not race the simulator's event delivery.
                        let (events, continuation) = AsyncStream<Void>.makeStream()
                        defer { continuation.finish() }
                        for await _ in events {}
                    }
                    return WorkoutInterpretation(intent: WorkoutSearchEngine.parse("intervals"), status: "model", usedModel: true)
                }
                #endif
                return await WorkoutToolSearch.interpret(text, records: records)
            }
        }
    }

    /// "Fastest 5K" rather than "Fastest time", so the chip says which distance it ranks.
    private static func sortLabel(_ intent: WorkoutSearchIntent) -> String {
        if intent.sort == .bestEffort, let meters = intent.effortMeters { return "Fastest " + WorkoutSearchEfforts.name(meters) }
        return intent.sort.label
    }

    /// Filters that read route facts, which a workout only has once it has been indexed.
    private static func needsFacts(_ filter: WorkoutSearchFilter) -> Bool {
        switch filter {
        case .terrain, .climb, .heartRate, .calories, .similar: true
        default: false
        }
    }

    /// Keeps a typed search among the recent ones, on this iPhone only. A search built by the screen isn't typed.
    private func remember(_ query: String) {
        guard initial == nil || query != initial?.label else { return }
        recent = WorkoutSearchRecents.add(query)
    }

    private func saveFeedback(_ expected: UUID?) {
        guard feedbackEnabled else { return }
        do {
            try WorkoutSearchFeedback(id: feedbackID, query: search.query, date: .now,
                                      calendar: .current, expectedWorkout: expected).save()
            labeled = true
        } catch { saveFailed = true }
    }

    /// What search understood, one chip per part. Tapping a chip removes that part of the query.
    @ViewBuilder private func filters(for result: WorkoutSearchResult) -> some View {
        let applied = result.appliedIntent
        if !applied.filters.isEmpty || applied.sort != .newest || !result.notUnderstood.isEmpty || !result.meanings.isEmpty
            || !result.spelling.words.isEmpty {
            Section {
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(applied.filters, id: \.self) { filter in
                            chip(chipLabel(filter, readings: result.looseReadings, spelling: result.spelling)) {
                                editedFilters = true; search.remove(filter, from: applied)
                            }
                        }
                        if applied.sort != .newest {
                            chip(Self.sortLabel(applied)) { editedFilters = true; search.resetSorting() }
                        }
                        // A misspelled word read as its fix, such as "tempo (from tmepo)". Tapping drops it.
                        ForEach(result.spelling.words.keys.sorted(), id: \.self) { word in
                            chip("\(word) (from \(result.spelling.words[word] ?? word))") {
                                editedFilters = true; search.removeWord(word, from: applied)
                            }
                        }
                        ForEach(result.meanings.keys.sorted(), id: \.self) { word in
                            chip("\(result.meanings[word] ?? word) (from \(word))") { editedFilters = true; search.removeWord(word, from: applied) }
                        }
                        ForEach(result.notUnderstood, id: \.self) { word in
                            chip("Not understood: " + word, muted: true) { editedFilters = true; search.removeWord(word, from: applied) }
                        }
                    }
                    .padding(.horizontal, 20)
                }
                .scrollIndicators(.hidden)
                .scrollClipDisabled()
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
                .accessibilityLabel("Filters")
            }
        }
    }

    /// A place read from a near spelling says so, such as "Portland (from Portand)".
    private func chipLabel(_ filter: WorkoutSearchFilter, readings: [String: String],
                           spelling: WorkoutSearchSpelling.Fixes) -> String {
        if let fixed = spelling.filters[filter] { return fixed }
        if case .place(let name) = filter, let reading = readings[name] { return reading }
        return filter.label
    }

    private func chip(_ title: String, muted: Bool = false, remove: @escaping () -> Void) -> some View {
        Button(action: remove) {
            HStack { Text(title.prefix(1).uppercased() + title.dropFirst()); Image(systemName: "xmark.circle.fill") }
                .font(.subheadline)
                .foregroundStyle(muted ? .secondary : .primary)
                .padding(.horizontal, 14).frame(minHeight: 44)
                .background(Color(uiColor: .secondarySystemGroupedBackground), in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Remove \(title)")
    }

    private func noteEvidence(_ notes: String) -> String? {
        for case let .notes(phrase) in search.intent.filters {
            for term in phrase.split(separator: " ") {
                if let match = notes.range(of: term, options: [.caseInsensitive, .diacriticInsensitive]) {
                    let start = notes.index(match.lowerBound, offsetBy: -28, limitedBy: notes.startIndex) ?? notes.startIndex
                    return (start == notes.startIndex ? "" : "…") + notes[start...].prefix(160)
                }
            }
        }
        return nil
    }

    /// The climb, heart rate or calories a search asked about, so the row shows why it matched or ranks there.
    private func effortEvidence(_ run: Run, marks: [WorkoutSearchPersonalBests.Mark]) -> String? {
        let id = run.runID
        let applied = search.intent
        if applied.sort == .bestEffort, let meters = applied.effortMeters {
            let key = WorkoutSearchEfforts.key(meters)
            // The starred line already says the time of the best one.
            if marks.contains(where: { $0.kind == .effort(key) }) { return nil }
            // A run with no time inside its route stands for the distance when it ran it, or up to 5% over.
            let seconds = index.facts[id]?.bestEfforts?[key] ??
                (run.distanceMeters >= meters && run.distanceMeters <= meters * (1 + WorkoutSearchPersonalBests.wholeRunAllowance)
                    ? run.activeDuration() : nil)
            if let seconds { return "Best \(WorkoutSearchEfforts.name(meters)) \(RunFormat.duration(seconds))" }
        }
        guard let facts = index.facts[id] else { return nil }
        var asked = Set<String>()
        if applied.sort == .hardest || applied.sort == .easiest { asked.insert("heartRate") }
        if search.intent.sort == .mostClimb { asked.insert("climb") }
        for filter in search.intent.filters {
            switch filter {
            case .climb: asked.insert("climb")
            case .heartRate: asked.insert("heartRate")
            case .calories: asked.insert("calories")
            default: break
            }
        }
        var parts: [String] = []
        if asked.contains("climb"), let climb = facts.climb { parts.append("Climb " + RunFormat.elevation(climb, unit: unit)) }
        if asked.contains("heartRate"), let bpm = facts.heartRate { parts.append("Avg HR " + RunFormat.heartRate(bpm)) }
        if asked.contains("calories"), let kcal = facts.calories { parts.append(RunFormat.calories(kcal)) }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// The weather a search asked about or ranks by, such as "38° · Light Rain · Wind 12 mph".
    private func weatherEvidence(_ run: Run) -> String? {
        let applied = search.intent
        let asks = [.hottest, .coldest, .windiest].contains(applied.sort) || applied.filters.contains { filter in
            switch filter {
            case .sky, .temperature, .wind: true
            default: false
            }
        }
        guard asks, let weather = run.weather else { return nil }
        return [RunWeather.temperature(weather.temperature, unit: unit), weather.condition,
                "Wind " + RunWeather.wind(weather.windSpeed, unit: unit)].joined(separator: " · ")
    }

    /// What a close match fell short on, such as "5.6 km, a bit over 5 km" or "Not in Portland". Rows never show a score.
    private func shortfall(_ misses: [WorkoutSearchMiss], run: Run) -> String? {
        let parts = misses.compactMap { miss -> String? in
            if let term = miss.term {
                if case .missing = miss.kind { return "No “\(term)”" }
                if case .loose(let meaning) = miss.kind, !meaning.isEmpty { return "Says “\(meaning)”" }
                return nil
            }
            guard let filter = miss.filter else { return nil }
            let side: String? = switch miss.kind {
            case .over: "a bit over"
            case .under: "a bit under"
            default: nil
            }
            let facts = index.facts[run.runID]
            switch filter {
            case .distance(_, let target, _):
                return side.map { "\(RunFormat.distance(run.distanceMeters, unit: unit)), \($0) \(RunFormat.distance(target, unit: unit, rounding: .toNearestOrAwayFromZero))" }
            case .duration(_, let target, _):
                return side.map { "\(RunFormat.duration(run.activeDuration())), \($0) \(RunFormat.duration(target))" }
            case .pace(_, let target, _):
                let slower = miss.kind == .over
                return side.map { _ in "\(RunFormat.pace(run.pace(), unit: unit)), a bit \(slower ? "slower" : "faster") than \(RunFormat.pace(target, unit: unit))" }
            case .heartRate(_, let target, _):
                return side.map { "Avg HR \(RunFormat.heartRate(facts?.heartRate)), \($0) \(Int(target))" } ?? "No heart rate"
            case .climb(_, let target, _):
                return side.map { "Climb \(RunFormat.elevation(facts?.climb ?? 0, unit: unit)), \($0) \(RunFormat.elevation(target, unit: unit))" } ?? "No climb recorded"
            case .calories(_, let target, _):
                return side.map { "\(RunFormat.calories(facts?.calories)), \($0) \(Int(target))" } ?? "No calories recorded"
            case .place(let name):
                if case .loose = miss.kind { return nil }
                return "Not in \(name)"
            case .terrain(let terrain):
                return terrain == .flat ? "Has steep stretches" : "No \(terrain.label.components(separatedBy: " · ")[0].lowercased())"
            case .similar: return "Nearby route"
            case .sky(let sky, _):
                guard let weather = run.weather else { return "No weather saved" }
                return sky == .any ? nil : "\(weather.condition), not \(sky.label.lowercased())"
            case .temperature:
                guard let weather = run.weather else { return "No weather saved" }
                let side = miss.kind == .over ? "a bit warmer" : "a bit colder"
                return "\(RunWeather.temperature(weather.temperature, unit: unit)), \(side)"
            case .wind:
                guard let weather = run.weather else { return "No weather saved" }
                return "Wind \(RunWeather.wind(weather.windSpeed, unit: unit)), a bit \(miss.kind == .over ? "more" : "less")"
            case .type(let type): return "Not \(type == "intervals" ? "intervals" : "a \(type) workout")"
            case .title(let x), .notes(let x), .titleOrNotes(let x):
                if case .loose = miss.kind { return "Similar to “\(x)”" }
                return "No “\(x)”"
            default: return nil
            }
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    // MARK: - Apple Maps style pieces

    private var queryBinding: Binding<String> { Binding(get: { search.query }, set: { search.edit($0) }) }

    /// The search box in a glass capsule, with a round close button beside it.
    private var searchBar: some View {
        GlassEffectContainer(spacing: 10) {
            HStack(spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .font(.body.weight(.medium))
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                    TextField("Place, date or distance", text: queryBinding)
                        .focused($searchFocused)
                        .submitLabel(.search)
                        .onSubmit {
                            remember(search.query)
                            search.submitIfEnabled(WorkoutSearchSession.modelSearchEnabled)
                        }
                        .accessibilityIdentifier("historySearchField")
                    if !search.query.isEmpty {
                        Button { search.edit(""); searchFocused = true } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.secondary)
                                .frame(width: 28, height: 44)
                                .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Clear text")
                        .accessibilityIdentifier("clearSearchText")
                    }
                }
                .padding(.horizontal, 14)
                .frame(minHeight: 48)
                .glassEffect(.regular.interactive(), in: .capsule)
                Button(action: close) {
                    Image(systemName: "xmark")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.primary)
                        .frame(width: 48, height: 48)
                        .contentShape(.circle)
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.interactive(), in: .circle)
                .accessibilityLabel("Close")
                .accessibilityIdentifier("closeSearch")
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
    }

    /// Searches to try as a row of pills that scrolls sideways.
    private var suggestionChips: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 10) {
                ForEach(WorkoutSearchSuggestions.phrases(for: records, unit: unit), id: \.self) { phrase in
                    Button { search.edit(phrase) } label: {
                        HStack(spacing: 8) {
                            Image(systemName: WorkoutSearchSuggestions.symbol(for: phrase))
                                .foregroundStyle(.tint)
                                .accessibilityHidden(true)
                            Text(phrase).foregroundStyle(.primary)
                        }
                        .font(.body.weight(.semibold))
                        .padding(.horizontal, 16)
                        .frame(minHeight: 48)
                        .background(Color(uiColor: .secondarySystemGroupedBackground), in: Capsule())
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("searchSuggestion")
                }
            }
            .padding(.horizontal, 20)
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
        .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
        .listRowBackground(Color.clear)
    }

    /// A past search: tap to run it again, or remove it from the ⋯ menu or by swiping.
    private func recentRow(_ phrase: String) -> some View {
        HStack(spacing: 4) {
            Button { search.edit(phrase) } label: {
                Label {
                    Text(phrase).foregroundStyle(.primary).lineLimit(1)
                } icon: {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("recentSearch")
            Menu {
                Button("Remove", systemImage: "trash", role: .destructive) { recent = WorkoutSearchRecents.remove(phrase) }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 44, height: 44)
                    .contentShape(.rect)
            }
            .accessibilityLabel("More for \(phrase)")
        }
        .swipeActions {
            Button("Remove", role: .destructive) { recent = WorkoutSearchRecents.remove(phrase) }
        }
    }

    /// A bold section title like Apple Maps' "Recents", with an optional button at the end.
    private func sectionHeader(_ title: String) -> some View {
        sectionHeader(title) { EmptyView() }
    }

    private func sectionHeader(_ title: String, @ViewBuilder trailing: () -> some View) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.title3.bold())
                // List headers fade to grey; Apple Maps' titles stay full strength.
                .foregroundStyle(Color(uiColor: .label))
                .accessibilityAddTraits(.isHeader)
            Spacer()
            trailing()
        }
        .textCase(nil)
        .padding(.top, 6)
    }

    /// A small rounded tile in the app's teal, for links and place choices.
    private func iconTile(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Color.onAccent)
            .frame(width: 30, height: 30)
            .background(.tint, in: .rect(cornerRadius: 7))
            .accessibilityHidden(true)
    }

    /// The workout's own icon in a larger tile, where Apple Maps shows a place's photo.
    private func workoutTile(_ run: Run) -> some View {
        Image(systemName: run.intervalPlan?.workoutSymbol ?? run.sport.systemImage)
            .font(.title2.weight(.semibold))
            .foregroundStyle(.tint)
            .frame(width: 52, height: 52)
            .background(Color.accentColor.opacity(0.15), in: .rect(cornerRadius: 12))
            .accessibilityHidden(true)
    }

    private func resultRow(_ run: Run, misses: [WorkoutSearchMiss] = [], marks: [WorkoutSearchPersonalBests.Mark] = [],
                           applied: WorkoutSearchIntent) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { selectedRun = run } label: {
                HStack(alignment: .top, spacing: 12) {
                    workoutTile(run)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(run.intervalPlan?.name ?? run.coachWorkout?.title ?? ProgressGroup(run)?.type.name(for: run.sport) ?? run.sport.name)
                            .font(.headline)
                        Text("\(RunFormat.distance(run.distanceMeters, unit: unit)) · \(RunFormat.duration(run.activeDuration())) · \(RunFormat.pace(run.pace(), unit: unit))")
                            .font(.subheadline.monospacedDigit())
                        Text([RunFormat.startDateAndTime(run.startDate, in: run.recordedTimeZone), index.city(for: run.runID)]
                            .compactMap { $0 }.joined(separator: " · "))
                            .font(.subheadline).foregroundStyle(.secondary)
                        if let effort = effortEvidence(run, marks: marks) {
                            Text(effort).font(.subheadline)
                        }
                        if let weather = weatherEvidence(run) {
                            Text(weather).font(.subheadline)
                        }
                        if let shortfall = shortfall(misses, run: run) {
                            Text(shortfall).font(.subheadline).foregroundStyle(.secondary)
                                .accessibilityIdentifier("closeMatchShortfall")
                        }
                        if let excerpt = noteEvidence(run.notesValue) {
                            Text(excerpt).lineLimit(2).font(.caption)
                        }
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
                        .accessibilityHidden(true)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("workoutSearchResult")
            if !marks.isEmpty {
                HistoryRecordSummary(marks: marks, applied: applied, unit: unit,
                                     date: run.startDate, timeZone: run.recordedTimeZone)
                    .padding(.leading, 64)
            }
        }
        .padding(.vertical, 2)
    }
}

private struct HistoryRecordSummary: View {
    typealias Mark = WorkoutSearchPersonalBests.Mark
    let marks: [Mark]
    let applied: WorkoutSearchIntent
    let unit: DistanceUnit
    let date: Date
    let timeZone: TimeZone?
    @State private var expanded = false

    private var featured: Mark? {
        if applied.sort == .bestEffort, let meters = applied.effortMeters,
           let match = marks.first(where: { $0.kind == .effort(WorkoutSearchEfforts.key(meters)) }) {
            return match
        }
        return marks.filter { isEffort($0) }.max { $0.kind < $1.kind } ?? marks.first
    }

    private func isEffort(_ mark: Mark) -> Bool {
        if case .effort = mark.kind { return true }
        return false
    }

    private func scope(_ mark: Mark) -> String {
        if applied.sort == .recordsSet { return "PR set" }
        if mark.allTime { return "PR" }
        for case .date(_, let label) in applied.filters { return "Best \(label)" }
        return "Best of these"
    }

    private func fields(_ mark: Mark) -> (name: String, value: String) {
        switch mark.kind {
        case .effort(let key): (WorkoutSearchEfforts.name(Double(key)), RunFormat.duration(mark.value))
        case .distance: ("Furthest", RunFormat.distance(mark.value, unit: unit))
        case .time: ("Longest time", RunFormat.duration(mark.value))
        case .pace: ("Fastest pace", RunFormat.pace(mark.value, unit: unit))
        case .climb: ("Most climb", RunFormat.elevation(mark.value, unit: unit))
        }
    }

    var body: some View {
        if let featured {
            let fields = fields(featured)
            let title = "\(fields.name) \(scope(featured)) · \(fields.value)"
            let star = Image(systemName: featured.allTime || applied.sort == .recordsSet ? "star.fill" : "star")
            let headline = Text("\(star)  \(title)")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.tint)
                .accessibilityLabel(title)
            let others = marks.filter { $0.kind != featured.kind }
            if others.isEmpty {
                headline.accessibilityIdentifier("personalBest")
            } else {
                Button { expanded.toggle() } label: {
                    let control = Text(expanded ? "Show less" : "+\(others.count) more")
                        .font(.subheadline).foregroundStyle(.tint).fixedSize()
                    ViewThatFits(in: .horizontal) {
                        HStack { headline.fixedSize(); Spacer(minLength: 6); control }
                        VStack(alignment: .leading, spacing: 2) { headline; control }
                    }
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityValue(expanded ? "Expanded" : "Collapsed")
                .accessibilityIdentifier("personalBest")
                if expanded {
                    VStack(alignment: .leading, spacing: 8) {
                        Divider()
                        let distances = others.filter { isEffort($0) }
                        recordGroup("Distance PRs", distances)
                        recordGroup("Best Runs", others.filter { !isEffort($0) })
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func recordGroup(_ title: String, _ group: [Mark]) -> some View {
        if !group.isEmpty {
            VStack(alignment: .leading, spacing: 5) {
                Text(title).font(.subheadline.bold())
                    .accessibilityAddTraits(.isHeader)
                let sorted = group.sorted {
                    fields($0).name.localizedStandardCompare(fields($1).name) == .orderedAscending
                }
                Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 5) {
                    ForEach(sorted, id: \.kind) { mark in
                        let fields = fields(mark)
                        GridRow {
                            VStack(alignment: .leading) {
                                Text(fields.name)
                                if scope(mark) != "PR" {
                                    Text(scope(mark)).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            Text(fields.value).monospacedDigit().gridColumnAlignment(.trailing)
                            Text(date, format: Date.FormatStyle(date: .numeric, time: .omitted,
                                                                timeZone: timeZone ?? .current))
                                .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                                .gridColumnAlignment(.trailing)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                .font(.subheadline)
            }
        }
    }
}

/// SwiftUI reevaluates the search destination when the detail pushes a comparison.
/// Keep the destination input stable so rebuilding the detail cannot re-register
/// its navigation destinations on every pass through the stack.
private struct SearchRunDetail: View {
    let run: Run

    var body: some View { RunDetailView(run: run) }
}
