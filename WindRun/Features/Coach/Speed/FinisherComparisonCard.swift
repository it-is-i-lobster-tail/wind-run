//
//  FinisherComparisonCard.swift
//  Wind Run
//

import SwiftUI

/// "How does this compare?": where a time sits among race finishers, with the info button that says where the
/// numbers come from (the owner, 2026-12-01). All finishers by default; tapping the card opens "Compare with
/// runners like you" for a birthday and sex, which stay on this iPhone.
struct FinisherComparisonCard: View {
    let distance: SpeedDistance
    /// The time the sentence is about: the target in setup.
    let time: TimeInterval
    /// The time now, for the second line, if there is one.
    var now: TimeInterval?
    var screen = "Speed setup"

    @State private var profile = RunnerProfile.load()
    @State private var editingProfile = false

    private var age: Double? { profile.age().map(Double.init) }

    private var fasterThan: Double {
        FinisherPercentiles.fasterThan(time, distance: distance, sex: profile.sex, age: age)
    }

    /// "10K finishers", "women's 10K finishers", "men 35 to 39".
    private var field: String {
        let ageBand = profile.age().map(FinisherPercentiles.ageBand)
        switch (profile.sex, ageBand) {
        case (nil, nil): return "\(distance.name) finishers"
        case (let sex?, nil): return "\(sex.plural)'s \(distance.name) finishers"
        case (nil, let band?): return "\(distance.name) finishers \(band)"
        case (let sex?, let band?): return "\(sex.plural) \(band)"
        }
    }

    var body: some View {
        let tier = FinisherTier(fasterThan: fasterThan)
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(tier.label)
                    .font(.headline)
                Spacer()
                FinisherSourcesButton(screen: screen)
            }
            Text("\(SpeedFormat.time(time)) is faster than \(Self.percent(fasterThan)) of \(field).")
                .font(.title3.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
            Text(tier.sentence)
                .foregroundStyle(.secondary)
            if let now, now > 0 {
                let then = FinisherPercentiles.fasterThan(now, distance: distance, sex: profile.sex, age: age)
                Text("Today, at \(SpeedFormat.time(now)), you're ahead of \(Self.percent(then)).")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Button {
                Trace.tap(screen, "Compare with")
                editingProfile = true
            } label: {
                HStack {
                    Text("Compare with")
                    Spacer()
                    Text(profile.isEmpty ? "All finishers" : "Runners like you")
                        .foregroundStyle(.secondary)
                    Image(systemName: "chevron.right")
                        .font(.footnote)
                        .foregroundStyle(.tertiary)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .padding(.top, 4)
        }
        .accessibilityElement(children: .contain)
        .sheet(isPresented: $editingProfile) {
            RunnerProfileSheet(profile: $profile)
                .presentationDetents([.medium, .large])
        }
    }

    /// "84%", or "99.5%" at the top.
    static func percent(_ share: Double) -> String {
        share >= 99.5 ? "99.5%" : "\(Int(share.rounded(.down)))%"
    }
}

/// "Compare with runners like you": birthday and sex, filled in from Apple Health when the runner taps for it,
/// and kept only on this iPhone.
struct RunnerProfileSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var profile: RunnerProfile

    @State private var birthday: Date
    @State private var hasBirthday: Bool
    @State private var sex: FinisherSex?
    @State private var reading = false
    @State private var healthNote: String?

    init(profile: Binding<RunnerProfile>) {
        _profile = profile
        let range = RunnerProfile.birthdayRange()
        let fallback = Calendar.current.date(byAdding: .year, value: -35, to: .now) ?? range.upperBound
        _birthday = State(initialValue: profile.wrappedValue.birthday ?? fallback)
        _hasBirthday = State(initialValue: profile.wrappedValue.birthday != nil)
        _sex = State(initialValue: profile.wrappedValue.sex)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Button {
                        Trace.tap("Compare with runners like you", "Fill in from Apple Health")
                        Task { await fillFromHealth() }
                    } label: {
                        HStack {
                            Label("Fill in from Apple Health", systemImage: "heart.text.square")
                            Spacer()
                            if reading { ProgressView() }
                        }
                    }
                    .disabled(reading)
                } footer: {
                    if let healthNote { Text(healthNote) }
                }

                Section {
                    Toggle("Birthday", isOn: $hasBirthday)
                    if hasBirthday {
                        DatePicker("Birthday", selection: $birthday, in: RunnerProfile.birthdayRange(), displayedComponents: .date)
                            .labelsHidden()
                    }
                    Picker("Sex", selection: $sex) {
                        Text("Not set").tag(FinisherSex?.none)
                        ForEach(FinisherSex.allCases, id: \.self) { Text($0.name).tag(FinisherSex?.some($0)) }
                    }
                } footer: {
                    Label("Your birthday and sex never leave this iPhone. They're only used to compare your times with runners like you, and aren't synced, exported or logged.", systemImage: "info.circle")
                }

                if !profile.isEmpty {
                    Section {
                        Button("Clear", role: .destructive) {
                            Trace.tap("Compare with runners like you", "Clear")
                            profile = RunnerProfile()
                            profile.save()
                            dismiss()
                        }
                    } footer: {
                        Text("Compares with all finishers again.")
                    }
                }
            }
            .navigationTitle("Compare with Runners Like You")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        Trace.tap("Compare with runners like you", "Cancel")
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Compare") {
                        // Only whether each is set, never the values.
                        Trace.tap("Compare with runners like you", "Compare", ["birthday": hasBirthday, "sex": sex != nil])
                        profile = RunnerProfile(birthday: hasBirthday ? birthday : nil, sex: sex)
                        profile.save()
                        dismiss()
                    }
                }
            }
        }
        .traceScreen("Compare with runners like you")
    }

    private func fillFromHealth() async {
        reading = true
        defer { reading = false }
        let read = await RunnerProfileHealth.read()
        if let date = read.birthday {
            birthday = date.clamped(to: RunnerProfile.birthdayRange())
            hasBirthday = true
        }
        if let readSex = read.sex { sex = readSex }
        healthNote = switch (read.birthday != nil, read.sex != nil) {
        case (true, true): "Filled in from Apple Health. Change either if it's off."
        case (true, false), (false, true): "Apple Health had only one of them. Add the other here if you like."
        case (false, false): "Apple Health didn't share a birthday or sex. Add them here, or turn access on in the Health app under Sharing › Apps › Wind Run."
        }
    }
}

private extension Date {
    func clamped(to range: ClosedRange<Date>) -> Date {
        min(max(self, range.lowerBound), range.upperBound)
    }
}
