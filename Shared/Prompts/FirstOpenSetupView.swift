//
//  FirstOpenSetupView.swift
//  Wind Run
//

import SwiftUI
#if os(iOS)
import DeclaredAgeRange
#endif

/// The first-open setup page: every first-open choice on one screen, with Continue and Not Now.
struct FirstOpenSetupView: View {
    @Bindable var setup: FirstOpenSetup
    let queue: PromptQueue

    @Environment(\.dynamicTypeSize) private var typeSize
    #if os(iOS)
    @FocusState private var isTypingWeight: Bool
    @Environment(\.requestAgeRange) private var requestAgeRange
    /// True while Apple's age sheet is up, before Continue or Not Now goes on.
    @State private var isCheckingAge = false
    /// Apple's answer when it was neither a yes nor a no, said under the age line.
    @State private var ageProblem: AgeCheck.Answer?
    #endif

    var body: some View {
        ScrollViewReader { proxy in
            form(proxy)
        }
    }

    private func form(_ proxy: ScrollViewProxy) -> some View {
        Form {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Welcome to Wind Run")
                        .font(Self.titleFont)
                    Text("A few choices before your first run. You can change any of them in Settings.")
                        .font(Self.introFont)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .listRowBackground(Color.clear)
                // In line with the section headers below.
                .listRowInsets(EdgeInsets(top: 4, leading: 20, bottom: 0, trailing: 20))
            }

            #if os(iOS)
            // Continue and Not Now both ask Apple first, so nobody under 18 gets past this page.
            Section {
                HStack(alignment: .top, spacing: 12) {
                    icon("person.crop.circle.badge.checkmark", color: .accentColor)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("18 and older")
                        Text(AgeCheckView.askMessage)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
            } header: {
                Text("Age")
            } footer: {
                if let ageProblem, let text = AgeCheckView.problemText(ageProblem) {
                    Text(text)
                        .foregroundStyle(.red)
                }
            }

            Section("Units") {
                Picker("Units", selection: $setup.unit) {
                    ForEach(DistanceUnit.allCases) { unit in
                        Text("\(unit.systemName) (\(unit.shortExamples))").tag(unit)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            }
            #endif

            if setup.offersHealth {
                Section {
                    switchRow("Heart rate during runs", isOn: $setup.heartRate, detail: Self.heartRateDetail, systemImage: "heart.fill", color: .red)
                    switchRow("Save workouts to Health", isOn: $setup.saveRuns, detail: "With each workout's route and calories, so Fitness counts it.", systemImage: "heart.text.square.fill", color: .pink)
                } header: {
                    Text("Apple Health")
                } footer: {
                    Text("Apple asks once for everything you turn on here. Your health data stays on your devices, and is never sent to us.")
                }
            }

            Section {
                if setup.countsSteps {
                    switchRow("Steps, cadence and auto-pause", isOn: $setup.motion, detail: Self.motionDetail, systemImage: "figure.run", color: .green)
                } else {
                    switchRow("Auto-pause", isOn: $setup.motion, detail: "Stops the clock when you stand still, using GPS.", systemImage: "pause.circle.fill", color: .green)
                }
            } header: {
                Text(Self.deviceHeader)
            } footer: {
                Text(setup.countsSteps
                    ? "Apple asks about Motion & Fitness and your location when you start your first run."
                    : "Apple asks about your location when you start your first run.")
            }

            #if os(iOS)
            Section {
                HStack(spacing: 12) {
                    icon("scalemass.fill", color: .indigo)
                    Text("Weight")
                    Spacer()
                    TextField(setup.usesHealth ? "From Health" : "Optional", text: $setup.weightText)
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                        .monospacedDigit()
                        .focused($isTypingWeight)
                        .frame(maxWidth: 120)
                        .accessibilityLabel(setup.unit == .miles ? "Weight in pounds" : "Weight in kilograms")
                    Text(setup.unit.weightSymbol)
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                }
                .id(Self.weightRow)
            } header: {
                Text("For calories")
            } footer: {
                VStack(alignment: .leading, spacing: 4) {
                    // Says why Continue is greyed out, such as a weight typed in stone.
                    if let problem = setup.weightProblem {
                        Text(problem)
                            .foregroundStyle(.red)
                    }
                    Text(setup.usesHealth
                        ? "Wind Run works out the calories each workout burns from your weight. Leave it empty to use the one in Health."
                        : "Wind Run works out the calories each workout burns from your weight. You can add it later in Settings.")
                }
            }
            #endif

            #if os(watchOS)
            // The watch has no room below the form, so the buttons scroll with it.
            Section {
                buttons
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
            }
            #endif
        }
        #if os(iOS)
        // A glass bar: the form scrolls under it.
        .safeAreaBar(edge: .bottom) {
            Group {
                // While the weight is typed, one Done takes the buttons' place: a number pad has no return key,
                // and the keyboard's own bar would cover the field.
                if isTypingWeight {
                    Button {
                        isTypingWeight = false
                    } label: {
                        Text("Done")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                } else {
                    buttons
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 10)
            .padding(.bottom, 6)
        }
        // Brings the weight and its note up above the keyboard.
        .onChange(of: isTypingWeight) { _, isTyping in
            guard isTyping else { return }
            Task {
                try? await Task.sleep(for: .milliseconds(350))
                withAnimation { proxy.scrollTo(Self.weightRow, anchor: .center) }
            }
        }
        #endif
        #if os(iOS)
        .disabled(queue.isAccepting || isCheckingAge)
        #else
        .disabled(queue.isAccepting)
        #endif
    }

    private var buttons: some View {
        VStack(spacing: Self.buttonSpacing) {
            PromptAcceptButton(title: "Continue", isAccepting: queue.isAccepting || isCheckingAge) {
                Task {
                    guard await confirmAge() else { return }
                    await queue.accept(FirstOpenSetup.id)
                }
            }
            .disabled(!setup.canContinue)

            Button {
                Task {
                    guard await confirmAge() else { return }
                    queue.decline(FirstOpenSetup.id)
                }
            } label: {
                Text("Not Now")
                    .frame(maxWidth: .infinity)
            }
            #if os(iOS)
            .buttonStyle(.borderless)
            .controlSize(.large)
            #endif
        }
    }

    #if os(iOS)
    /// Asks Apple whether the person is 18 or older, unless this iPhone already knows. Under 18, the app closes
    /// behind this page and the age page takes its place.
    private func confirmAge() async -> Bool {
        if AgeCheck.status() == .adult { return true }
        guard !isCheckingAge else { return false }
        isCheckingAge = true
        ageProblem = nil
        let answer = await AgeCheck.run(requestAgeRange)
        isCheckingAge = false
        if answer != .adult && answer != .minor { ageProblem = answer }
        return answer == .adult
    }
    #else
    /// The watch can't ask Apple: its app waits for the iPhone's answer.
    private func confirmAge() async -> Bool { true }
    #endif

    /// A switch with a line saying what it does. At the accessibility text sizes the switch goes under the words
    /// and the icon goes, so the words get the whole width.
    @ViewBuilder
    private func switchRow(_ title: LocalizedStringKey, isOn: Binding<Bool>, detail: LocalizedStringKey, systemImage: String, color: Color) -> some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 8) {
                row(title, detail: detail, systemImage: nil, color: color)
                Toggle(title, isOn: isOn)
                    .labelsHidden()
            }
        } else {
            Toggle(isOn: isOn) {
                row(title, detail: detail, systemImage: systemImage, color: color)
            }
        }
    }

    private func row(_ title: LocalizedStringKey, detail: LocalizedStringKey, systemImage: String?, color: Color) -> some View {
        HStack(spacing: 12) {
            #if os(iOS)
            if let systemImage {
                icon(systemImage, color: color)
            }
            #endif
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(detail)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func icon(_ systemImage: String, color: Color) -> some View {
        Image(systemName: systemImage)
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 30, height: 30)
            .background(color, in: .rect(cornerRadius: 8))
            .accessibilityHidden(true)
    }

    private static let weightRow = "weight"

    #if os(watchOS)
    private static let titleFont = Font.headline
    private static let introFont = Font.footnote
    private static let buttonSpacing: CGFloat = 6
    private static let deviceHeader: LocalizedStringKey = "This watch"
    private static let heartRateDetail: LocalizedStringKey = "Kept with each run."
    private static let motionDetail: LocalizedStringKey = "Uses Motion & Fitness."
    #else
    private static let titleFont = Font.largeTitle.bold()
    private static let introFont = Font.subheadline
    private static let buttonSpacing: CGFloat = 4
    private static let deviceHeader: LocalizedStringKey = "This iPhone"
    private static let heartRateDetail: LocalizedStringKey = "From Apple Watch, AirPods Pro 3, Powerbeats Pro 2 or a Bluetooth strap, kept with each run."
    private static let motionDetail: LocalizedStringKey = "Uses Motion & Fitness, and the barometer to measure hills for climb and calories."
    #endif
}

private extension DistanceUnit {
    /// "km, kg" or "mi, lb", short enough for a segmented control.
    var shortExamples: String {
        switch self {
        case .kilometers: "km, kg"
        case .miles: "mi, lb"
        }
    }
}

#Preview("First-open setup") {
    let setup = FirstOpenSetup(offersHealth: true, countsSteps: true)
    FirstOpenSetupView(setup: setup, queue: PromptQueue(prompts: [.settingUp(setup)]))
}
