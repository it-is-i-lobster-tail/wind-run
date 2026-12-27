//
//  BikeSensorSettingsView.swift
//  Wind Run
//
//  Adds a Bluetooth speed or cadence sensor, shows what it's sending, and sets the wheel size.
//

import SwiftUI

struct BikeSensorSettingsView: View {
    @AppStorage(DistanceUnit.storageKey) private var unit = DistanceUnit.kilometers
    var sensor: BikeSensor = .shared

    @State private var isConfirmingForget = false
    /// Ticks each second, so a stopped wheel reads 0 without another packet.
    @State private var now = Date.now
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Form {
            if sensor.isSaved {
                savedSection
            } else {
                addSection
            }
            BikeWheelSection()
        }
        .navigationTitle("Bike Sensor")
        .navigationBarTitleDisplayMode(.inline)
        .traceScreen("Bike Sensor")
        .onAppear { sensor.hold(for: .settings) }
        .onDisappear {
            sensor.stopScanning()
            sensor.release(.settings)
        }
        // Nothing is looked for or read for this page in the background. A ride keeps its own hold.
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                sensor.hold(for: .settings)
            } else if phase == .background {
                sensor.stopScanning()
                sensor.release(.settings)
            }
        }
        .task {
            while !Task.isCancelled {
                now = .now
                try? await Task.sleep(for: .seconds(1))
            }
        }
        .alert("Forget This Sensor?", isPresented: $isConfirmingForget) {
            Button("Forget", role: .destructive) {
                Trace.tap("Bike Sensor", "Forget confirmed")
                sensor.forget()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Rides go back to GPS for speed and distance. Past rides don't change.")
        }
    }

    // MARK: Adding one

    private var addSection: some View {
        Section {
            ForEach(sensor.found) { found in
                Button {
                    Trace.tap("Bike Sensor", "Pick a sensor")
                    sensor.add(found)
                } label: {
                    HStack {
                        Label(found.name, systemImage: "sensor.tag.radiowaves.forward")
                        Spacer()
                        Text("Add")
                            .foregroundStyle(.secondary)
                    }
                }
            }
            if sensor.isScanning, problem == nil {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Looking for sensors…")
                        .foregroundStyle(.secondary)
                }
            }
            problemRow
            Button(sensor.isScanning ? "Stop Looking" : "Add Sensor", systemImage: sensor.isScanning ? "stop.fill" : "plus") {
                Trace.tap("Bike Sensor", sensor.isScanning ? "Stop Looking" : "Add Sensor")
                if sensor.isScanning { sensor.stopScanning() } else { sensor.startScanning() }
            }
        } header: {
            Text("Sensor")
        } footer: {
            Text("Works with standard Bluetooth speed and cadence sensors. Spin the wheel or the pedals to wake yours up, and close any other app that's connected to it.")
        }
    }

    // MARK: The one added

    private var savedSection: some View {
        Section {
            LabeledContent {
                Text(statusText)
            } label: {
                Label(sensor.savedName ?? "Bike sensor", systemImage: "sensor.tag.radiowaves.forward")
            }
            problemRow
            if sensor.status == .connected {
                if sensor.tracker.isCadenceOnly {
                    Label {
                        Text("This sensor is sending cadence, not speed. If it can do both, change it to speed mode in its maker's app, such as XOSS. Until then, GPS measures your speed.")
                    } icon: {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                    }
                    .font(.footnote)
                } else {
                    LabeledContent("Speed", value: speedText)
                        .monospacedDigit()
                }
                if let cadence = sensor.tracker.cadence(at: now) {
                    LabeledContent("Pedal cadence", value: "\(Int(cadence.rounded())) rpm")
                        .monospacedDigit()
                }
                if let battery = sensor.battery {
                    LabeledContent("Battery", value: (Double(battery) / 100).formatted(.percent.precision(.fractionLength(0))))
                }
            }
            Button("Forget Sensor", role: .destructive) {
                Trace.tap("Bike Sensor", "Forget Sensor")
                isConfirmingForget = true
            }
        } header: {
            Text("Sensor")
        } footer: {
            Text("Rides you start on this iPhone connect by themselves and use the sensor for speed and distance. If it drops out, GPS takes over until it's back.")
        }
    }

    private var statusText: String {
        switch sensor.status {
        case .connected: "Connected"
        case .connecting: "Looking for it…"
        case .idle, .bluetoothOff, .notAllowed, .unsupported: "Not connected"
        }
    }

    private var speedText: String {
        guard let speed = sensor.tracker.speed(at: now) else { return "Spin the wheel" }
        return RunFormat.speed(metersPerSecond: speed, unit: unit)
    }

    /// Why Bluetooth can't be used, or nil when it can.
    private var problem: String? {
        switch sensor.status {
        case .bluetoothOff: "Bluetooth is off. Turn it on in Control Center or Settings."
        case .notAllowed: "Wind Run isn't allowed to use Bluetooth. Rides still work with GPS."
        case .unsupported: "This device can't connect to Bluetooth sensors."
        case .idle, .connecting, .connected: nil
        }
    }

    @ViewBuilder private var problemRow: some View {
        if let problem {
            Label(problem, systemImage: "exclamationmark.triangle.fill")
                .font(.footnote)
            if sensor.status == .notAllowed {
                Button("Open Settings") {
                    Trace.tap("Bike Sensor", "Open Settings")
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
            }
        }
    }
}

/// The wheel's circumference: picked by tire size, or typed in.
private struct BikeWheelSection: View {
    @AppStorage(BikeWheel.storageKey) private var millimeters = BikeWheel.standard

    var body: some View {
        Section {
            Picker("Tire size", selection: Binding(
                get: { BikeWheel.sizes.first { $0.millimeters == millimeters } },
                set: { if let size = $0 { millimeters = size.millimeters } }
            )) {
                if !BikeWheel.sizes.contains(where: { $0.millimeters == millimeters }) {
                    Text("Custom").tag(BikeWheel.Size?.none)
                }
                ForEach(BikeWheel.sizes) { size in
                    Text(size.name).tag(BikeWheel.Size?.some(size))
                }
            }
            CircumferenceField(millimeters: $millimeters)
        } header: {
            Text("Wheel size")
        } footer: {
            Text("Pick the size printed on the side of your tire, and the circumference fills in for you.\n\nCircumference is how far the bike rolls in one full turn of the wheel. To be more exact, measure that yourself and type it in.")
        }
    }
}

private struct CircumferenceField: View {
    @Binding var millimeters: Double
    @State private var text = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        HStack {
            Text("Circumference (mm)")
                .accessibilityHidden(true)
            Spacer()
            TextField("mm", text: $text)
                .keyboardType(.numberPad)
                .multilineTextAlignment(.trailing)
                .focused($isFocused)
                .accessibilityLabel("Circumference in millimeters")
        }
        .onAppear { show() }
        .onChange(of: text) {
            // Part way through typing, such as the 21 of 2105, isn't a wheel yet.
            guard isFocused, let typed = Double(text), BikeWheel.range.contains(typed) else { return }
            millimeters = typed
        }
        .onChange(of: millimeters) { if !isFocused { show() } }
        // Anything left unfinished goes back to the size in use.
        .onChange(of: isFocused) { if !isFocused { show() } }
    }

    private func show() {
        text = "\(Int(millimeters.rounded()))"
    }
}

#Preview("Bike Sensor") {
    NavigationStack { BikeSensorSettingsView() }
}
