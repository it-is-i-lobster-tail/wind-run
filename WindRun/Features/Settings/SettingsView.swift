//
//  SettingsView.swift
//  Wind Run
//
//  The top of Settings: one row per group, each opening its own page, laid out like PowerJack's.
//

import SwiftUI

struct SettingsView: View {
    /// Trace logging's switch, kept by `TraceFiles`, so the row shows it's on.
    @AppStorage(Trace.storageKey) private var traceIsOn = false

    @State private var path: NavigationPath
    @State private var query: String
    @State private var found: Found?

    /// A search's matching settings, and its FAQ questions once that slower search is done.
    private struct Found {
        let query: String
        let settings: [Setting]
        var questions: [String]?
    }

    private var searchText: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    init() {
        #if DEBUG
        _path = State(initialValue: NavigationPath(SettingsDemo.path))
        _query = State(initialValue: SettingsDemo.search ?? "")
        #else
        _path = State(initialValue: NavigationPath())
        _query = State(initialValue: "")
        #endif
    }

    var body: some View {
        NavigationStack(path: $path) {
            Form {
                if searchText.isEmpty {
                    groups
                } else if let found {
                    results(found)
                }
            }
            .overlay {
                if let found, found.query == searchText, found.settings.isEmpty, found.questions?.isEmpty == true {
                    ContentUnavailableView.search(text: searchText)
                }
            }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search Settings and FAQ")
            .task(id: searchText) {
                let text = searchText
                guard !text.isEmpty else { found = nil; return }
                do { try await Task.sleep(for: .milliseconds(250)) } catch { return }
                let settings = await FAQSearch.shared.settings(for: text).compactMap(Setting.init(rawValue:))
                guard !Task.isCancelled else { return }
                found = Found(query: text, settings: settings)
                let questions = await FAQSearch.shared.questions(for: text)
                guard !Task.isCancelled else { return }
                found?.questions = questions
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: SettingsPage.self) { page in
                page.destination
            }
            .navigationDestination(for: FAQ.Entry.self) { entry in
                FAQView(opening: entry.question)
            }
        }
        .traceScreen("Settings")
    }

    @ViewBuilder
    private var groups: some View {
        Section {
            NavigationLink(value: SettingsPage.personalization) {
                SettingsGroupLabel(page: .personalization)
            }
            NavigationLink(value: SettingsPage.healthAndMotion) {
                SettingsGroupLabel(page: .healthAndMotion)
            }
            NavigationLink(value: SettingsPage.appearance) {
                SettingsGroupLabel(page: .appearance)
            }
            NavigationLink(value: SettingsPage.yourData) {
                SettingsGroupLabel(page: .yourData)
            }
        }

        Section {
            NavigationLink(value: SettingsPage.faq) {
                SettingsGroupLabel(page: .faq)
            }
            NavigationLink(value: SettingsPage.legal) {
                SettingsGroupLabel(page: .legal)
            }
        }

        Section {
            NavigationLink(value: SettingsPage.developerTool) {
                // It stays on across launches, so a runner who turned it on for a report can see it is.
                LabeledContent {
                    if traceIsOn {
                        Text("Trace On")
                    }
                } label: {
                    SettingsGroupLabel(page: .developerTool)
                }
            }
        }

        Section {
            LabeledContent("Version", value: AppVersion.current)
                .textSelection(.enabled)
        } header: {
            Text("About")
        }
    }

    /// Settings first, each under the pages it's on, then the FAQ questions that answer the search.
    @ViewBuilder
    private func results(_ found: Found) -> some View {
        if !found.settings.isEmpty {
            Section("Settings") {
                ForEach(found.settings, id: \.self) { setting in
                    NavigationLink(value: setting.destination) {
                        Label {
                            Text(setting.title)
                            Text(setting.page.path)
                        } icon: {
                            Image(systemName: setting.systemImage)
                                .foregroundStyle(.tint)
                        }
                    }
                }
            }
        }

        if found.questions?.isEmpty != true {
            Section("FAQ") {
                if let questions = found.questions {
                    ForEach(FAQ.entries(for: questions), id: \.question) { entry in
                        NavigationLink(value: entry) {
                            Label(entry.question, systemImage: "questionmark.circle")
                        }
                    }
                } else {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                }
            }
        }
    }
}

/// The pages Settings can open. The top page lists the groups, then the FAQ and Legal; Legal opens its two documents.
enum SettingsPage: String, Hashable, CaseIterable {
    case personalization
    case healthAndMotion = "health"
    case bikeSensor = "bike-sensor"
    case sensorCheck = "sensors"
    case appearance
    case yourData = "data"
    case startingPoint = "starting-point"
    case faq
    case legal
    case privacyPolicy = "privacy"
    case termsAndConditions = "terms"
    case developerTool = "developer"

    var title: LocalizedStringKey { LocalizedStringKey(name) }

    /// The page's name, as its title and in search results' paths.
    var name: String {
        switch self {
        case .personalization: "Personalization"
        case .healthAndMotion: "Health & Motion"
        case .bikeSensor: "Bike Sensor"
        case .sensorCheck: "Check Sensors"
        case .appearance: "Appearance"
        case .yourData: "Your Data"
        case .startingPoint: "Starting Point"
        case .faq: "FAQ"
        case .legal: "Legal"
        case .privacyPolicy: "Privacy Policy"
        case .termsAndConditions: "Terms and Conditions"
        case .developerTool: "Developer Tool"
        }
    }

    var systemImage: String {
        switch self {
        case .personalization: "slider.horizontal.3"
        case .healthAndMotion: "heart"
        case .bikeSensor: "bicycle"
        case .sensorCheck: "stethoscope"
        case .appearance: "circle.lefthalf.filled"
        case .yourData: "externaldrive"
        case .startingPoint: "mappin.and.ellipse"
        case .faq: "questionmark.circle"
        case .legal: "doc.text"
        case .privacyPolicy: "hand.raised"
        case .termsAndConditions: "doc.text"
        case .developerTool: "hammer"
        }
    }

    @ViewBuilder
    var destination: some View {
        switch self {
        case .personalization: PersonalizationSettingsView()
        case .healthAndMotion: HealthAndMotionSettingsView()
        case .bikeSensor: BikeSensorSettingsView()
        case .sensorCheck: SensorCheckView()
        case .appearance: AppearanceSettingsView()
        case .yourData: YourDataSettingsView()
        case .startingPoint: StartingPointSettingsView()
        case .faq: FAQView()
        case .legal: LegalSettingsView()
        case .privacyPolicy: LegalDocumentView(document: .privacyPolicy)
        case .termsAndConditions: LegalDocumentView(document: .termsAndConditions)
        case .developerTool: DeveloperToolView()
        }
    }
}

/// A row on the top Settings page: just the group's name, so the list reads at a glance.
struct SettingsGroupLabel: View {
    let page: SettingsPage
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        // At accessibility sizes the icon goes, as on the Workout page, and the name stays on one line,
        // shrinking if it must, so "Personalization" isn't broken mid-word on a small phone.
        if dynamicTypeSize.isAccessibilitySize {
            Text(page.title)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
        } else {
            Label {
                Text(page.title)
            } icon: {
                Image(systemName: page.systemImage)
                    .foregroundStyle(.tint)
            }
        }
    }
}

/// A setting with a short line underneath saying what it does.
struct SettingsRowLabel<Icon: View>: View {
    let title: LocalizedStringKey
    let detail: LocalizedStringKey
    @ViewBuilder let icon: Icon

    var body: some View {
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        } icon: {
            icon
        }
    }
}

/// A link to another Settings page, named and drawn as that page is.
struct SettingsPageLink: View {
    let page: SettingsPage

    var body: some View {
        NavigationLink(value: page) {
            SettingsGroupLabel(page: page)
        }
    }
}

#Preview("Settings") {
    SettingsView()
        .environment(WindRunStore(inMemory: true))
}
