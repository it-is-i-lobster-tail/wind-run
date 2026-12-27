//
//  BikeSensor.swift
//  Wind Run
//

import CoreBluetooth
import Foundation
import Observation

/// The rider's Bluetooth speed or cadence sensor.
///
/// Bluetooth starts only when the rider adds a sensor, or when a ride or the Bike Sensor page needs the one
/// they added, so nobody else is asked for it. The connection is held only while one of those is using it.
@Observable
final class BikeSensor: NSObject {
    static let shared = BikeSensor()

    /// This iPhone's own identifier for the sensor. It means nothing on another device, so it isn't synced.
    static let idKey = "bikeSensorID"
    static let nameKey = "bikeSensorName"

    /// What needs the connection.
    enum Use: Hashable {
        case ride
        case settings
    }

    enum Status: Equatable {
        /// Nothing is using Bluetooth.
        case idle
        case connecting
        case connected
        case bluetoothOff
        case notAllowed
        case unsupported
    }

    struct Found: Identifiable, Equatable {
        let id: UUID
        let name: String
    }

    private(set) var savedID: UUID?
    private(set) var savedName: String?
    private(set) var status = Status.idle
    private(set) var isScanning = false
    /// Sensors heard while scanning, in the order they turned up.
    private(set) var found: [Found] = []
    /// The sensor's battery, 0 to 100, when it says.
    private(set) var battery: Int?
    private(set) var tracker = CyclingSensorTracker()

    /// Called with each packet's reading during a ride, and the tracker as it stood then.
    @ObservationIgnored var onReading: ((CyclingSensorTracker.Reading, CyclingSensorTracker) -> Void)?

    @ObservationIgnored private var central: CBCentralManager?
    @ObservationIgnored private var peripheral: CBPeripheral?
    /// Kept while scanning: Core Bluetooth lets go of a sensor nobody holds.
    @ObservationIgnored private var heard: [UUID: CBPeripheral] = [:]
    @ObservationIgnored private var uses: Set<Use> = []
    @ObservationIgnored private var retry: Task<Void, Never>?
    @ObservationIgnored private let defaults: UserDefaults
    #if DEBUG
    @ObservationIgnored private var demoFeed: Task<Void, Never>?
    #endif

    private static let service = CBUUID(string: "1816")
    private static let measurement = CBUUID(string: "2A5B")
    private static let batteryService = CBUUID(string: "180F")
    private static let batteryLevel = CBUUID(string: "2A19")

    var isSaved: Bool { savedID != nil }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        super.init()
        savedID = defaults.string(forKey: Self.idKey).flatMap(UUID.init(uuidString:))
        savedName = defaults.string(forKey: Self.nameKey)
        #if DEBUG
        if let demo = BikeSensorDemo.variant {
            savedID = demo.isSaved ? UUID() : nil
            savedName = demo.isSaved ? BikeSensorDemo.name : nil
        }
        #endif
    }

    // MARK: Adding and forgetting

    /// Looks for sensors. The first time, iOS asks for Bluetooth here.
    func startScanning() {
        Trace.log(.motion, "Bike sensor scan started")
        found = []
        heard = [:]
        isScanning = true
        #if DEBUG
        if BikeSensorDemo.variant != nil {
            found = [Found(id: UUID(), name: BikeSensorDemo.name)]
            return
        }
        #endif
        wakeBluetooth()
    }

    func stopScanning() {
        guard isScanning else { return }
        isScanning = false
        if central?.state == .poweredOn { central?.stopScan() }
        found = []
        heard = [:]
        if uses.isEmpty || !isSaved { status = .idle }
    }

    /// Keeps the sensor the rider picked and connects to it.
    func add(_ sensor: Found) {
        let picked = heard[sensor.id]
        stopScanning()
        savedID = sensor.id
        savedName = sensor.name
        defaults.set(sensor.id.uuidString, forKey: Self.idKey)
        defaults.set(sensor.name, forKey: Self.nameKey)
        Trace.log(.motion, "Bike sensor added")
        #if DEBUG
        if BikeSensorDemo.variant != nil { startDemoFeed(); return }
        #endif
        peripheral = picked
        if !uses.isEmpty { connect() }
    }

    func forget() {
        disconnect()
        savedID = nil
        savedName = nil
        defaults.removeObject(forKey: Self.idKey)
        defaults.removeObject(forKey: Self.nameKey)
        Trace.log(.motion, "Bike sensor forgotten")
    }

    // MARK: Using it

    /// Connects to the saved sensor and stays connected until `release`. Does nothing without one.
    func hold(for use: Use) {
        let wasHeld = !uses.isEmpty
        uses.insert(use)
        guard isSaved, !wasHeld else { return }
        #if DEBUG
        if BikeSensorDemo.variant != nil { startDemoFeed(); return }
        #endif
        connect()
    }

    func release(_ use: Use) {
        uses.remove(use)
        if uses.isEmpty { disconnect() }
    }

    private func wakeBluetooth() {
        if let central {
            bluetoothChanged(central.state)
        } else {
            // On the main queue, where this class lives. The app says so itself when Bluetooth is off.
            central = CBCentralManager(delegate: self, queue: nil, options: [CBCentralManagerOptionShowPowerAlertKey: false])
        }
    }

    private func bluetoothChanged(_ state: CBManagerState) {
        switch state {
        case .poweredOn:
            if isScanning { scan() }
            if isSaved, !uses.isEmpty { connect() } else { status = .idle }
        case .poweredOff:
            peripheral = nil
            lostConnection(status: .bluetoothOff)
        case .unauthorized:
            lostConnection(status: .notAllowed)
        case .unsupported:
            lostConnection(status: .unsupported)
        case .resetting, .unknown:
            // Another state follows by itself. Sensors from before a reset have to be asked for again.
            peripheral = nil
            lostConnection(status: .connecting)
        @unknown default:
            break
        }
    }

    private func scan() {
        guard let central else { return }
        // One connected to another app already doesn't announce itself, so it's asked for by name.
        for sensor in central.retrieveConnectedPeripherals(withServices: [Self.service]) {
            hear(sensor, name: nil)
        }
        central.scanForPeripherals(withServices: [Self.service])
    }

    private func hear(_ sensor: CBPeripheral, name: String?) {
        guard heard[sensor.identifier] == nil else { return }
        heard[sensor.identifier] = sensor
        found.append(Found(id: sensor.identifier, name: name ?? sensor.name ?? "Bike sensor"))
    }

    private func connect() {
        guard let central else {
            status = .connecting
            return wakeBluetooth()
        }
        guard central.state == .poweredOn, let savedID else { return }
        if peripheral?.identifier != savedID {
            peripheral = central.retrievePeripherals(withIdentifiers: [savedID]).first
        }
        guard let peripheral else {
            // iOS has forgotten it, such as after Bluetooth settings were reset. Hearing it again finds it.
            status = .connecting
            central.scanForPeripherals(withServices: [Self.service])
            return
        }
        peripheral.delegate = self
        guard peripheral.state != .connected else { return connected(peripheral) }
        status = .connecting
        // This never times out: it connects whenever the sensor wakes or comes back in range.
        central.connect(peripheral)
    }

    private func connected(_ peripheral: CBPeripheral) {
        status = .connected
        tracker = CyclingSensorTracker()
        peripheral.discoverServices([Self.service, Self.batteryService])
    }

    private func disconnect() {
        retry?.cancel()
        retry = nil
        #if DEBUG
        demoFeed?.cancel()
        demoFeed = nil
        #endif
        if let central, central.state == .poweredOn {
            if !isScanning { central.stopScan() }
            if let peripheral { central.cancelPeripheralConnection(peripheral) }
        }
        peripheral = nil
        lostConnection(status: .idle)
    }

    private func lostConnection(status: Status) {
        self.status = status
        tracker = CyclingSensorTracker()
        battery = nil
    }

    /// Whether `sensor` is the one in use, so word from one let go of a moment ago is ignored.
    private func isCurrent(_ sensor: CBPeripheral) -> Bool {
        sensor.identifier == savedID && !uses.isEmpty
    }

    private func receive(_ packet: CyclingSensorPacket, at date: Date) {
        let reading = tracker.record(packet, at: date, circumference: BikeWheel.meters(in: defaults))
        onReading?(reading, tracker)
    }

    #if DEBUG
    /// Sends made-up packets once a second, so the simulator, which has no Bluetooth, can show a ride.
    private func startDemoFeed() {
        guard demoFeed == nil, let demo = BikeSensorDemo.variant else { return }
        status = .connected
        battery = 80
        demoFeed = Task { [weak self] in
            var second = 0
            while !Task.isCancelled {
                self?.receive(demo.packet(second: second), at: .now)
                second += 1
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }
    #endif
}

extension BikeSensor: CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        Trace.log(.motion, "Bluetooth state", ["state": central.state.rawValue])
        bluetoothChanged(central.state)
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral, advertisementData: [String: Any], rssi RSSI: NSNumber) {
        if isScanning {
            hear(peripheral, name: advertisementData[CBAdvertisementDataLocalNameKey] as? String)
        }
        if self.peripheral == nil, isCurrent(peripheral) {
            if !isScanning { central.stopScan() }
            self.peripheral = peripheral
            connect()
        }
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        guard isCurrent(peripheral) else { return }
        Trace.log(.motion, "Bike sensor connected")
        connected(peripheral)
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: (any Error)?) {
        guard isCurrent(peripheral) else { return }
        if let error { Trace.error("Bike sensor didn't connect", error) }
        lostConnection(status: .connecting)
        // A moment first, so a sensor that keeps refusing isn't asked without a break.
        retry?.cancel()
        retry = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            guard let self, !Task.isCancelled, !self.uses.isEmpty else { return }
            self.connect()
        }
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: (any Error)?) {
        guard isCurrent(peripheral) else { return }
        Trace.log(.motion, "Bike sensor dropped out")
        lostConnection(status: .connecting)
        connect()
    }
}

extension BikeSensor: CBPeripheralDelegate {
    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: (any Error)?) {
        if let error { Trace.error("Bike sensor services", error) }
        for service in peripheral.services ?? [] {
            peripheral.discoverCharacteristics([Self.measurement, Self.batteryLevel], for: service)
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: (any Error)?) {
        if let error { Trace.error("Bike sensor characteristics", error) }
        for characteristic in service.characteristics ?? [] {
            switch characteristic.uuid {
            case Self.measurement: peripheral.setNotifyValue(true, for: characteristic)
            case Self.batteryLevel: peripheral.readValue(for: characteristic)
            default: break
            }
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic, error: (any Error)?) {
        if let error { Trace.error("Bike sensor updates", error) }
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: (any Error)?) {
        guard isCurrent(peripheral), error == nil, let data = characteristic.value else { return }
        switch characteristic.uuid {
        case Self.measurement:
            guard let packet = CyclingSensorPacket(data) else {
                Trace.log(.motion, "Bike sensor packet too short", ["bytes": data.count])
                return
            }
            receive(packet, at: .now)
        case Self.batteryLevel:
            battery = data.first.map { min(100, Int($0)) }
        default:
            break
        }
    }
}
