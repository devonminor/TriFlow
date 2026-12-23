import Foundation
import Combine

#if canImport(CoreBluetooth)
import CoreBluetooth
#endif

/// Discovered BLE peripheral metadata displayed in the Sensor Pairing UI.
public struct DiscoveredSensor: Identifiable, Equatable, Sendable {
    public let id: UUID
    public var name: String
    public var role: SensorRole
    public var rssi: Int
    public var supportsFTMS: Bool
    public var supportsOpenBikeControl: Bool
    public var isZwiftController: Bool

    public init(
        id: UUID,
        name: String,
        role: SensorRole,
        rssi: Int,
        supportsFTMS: Bool = false,
        supportsOpenBikeControl: Bool = false,
        isZwiftController: Bool = false
    ) {
        self.id = id
        self.name = name
        self.role = role
        self.rssi = rssi
        self.supportsFTMS = supportsFTMS
        self.supportsOpenBikeControl = supportsOpenBikeControl
        self.isZwiftController = isZwiftController
    }
}

/// Connection status for a sensor slot.
public enum SensorConnectionState: String, Equatable, Sendable {
    case disconnected = "Disconnected"
    case scanning = "Scanning"
    case connecting = "Connecting"
    case connected = "Connected"
    case simulated = "Simulator Active"
}

/// Multi-sensor CoreBluetooth central manager for:
/// 1) Wahoo KICKR CORE II (FTMS `0x1826` + CPS `0x1818`),
/// 2) Polar H10 Chest Strap (HRS `0x180D` + RR intervals + Battery `0x180F`),
/// 3) OpenBikeControl (`D273F680-...`) & Zwift Click shifters,
/// plus a zero-hardware Simulator mode for development and indoor dry-runs.
@MainActor
public final class SensorManager: NSObject, ObservableObject {
    // MARK: - Published Sensor State
    @Published public var isBluetoothPoweredOn: Bool = false
    @Published public var isScanning: Bool = false
    @Published public var useSimulator: Bool = false {
        didSet {
            if useSimulator && !BuildSimulationPolicy.isSimulationAllowedInThisBuild {
                useSimulator = false
                return
            }
            if useSimulator {
                stopScanning()
                trainerState = .simulated
                trainerName = "KICKR CORE II (Simulated)"
                heartRateState = .simulated
                heartRateName = "Polar H10 (Simulated)"
                shifterState = .simulated
                shifterName = "Virtual Click (Keyboard/Touch)"
                heartRateBatteryPercent = 94
                hasFTMSControl = true
            } else {
                if trainerState == .simulated {
                    trainerState = .disconnected
                    trainerName = nil
                    hasFTMSControl = false
                }
                if heartRateState == .simulated {
                    heartRateState = .disconnected
                    heartRateName = nil
                    heartRateBatteryPercent = nil
                }
                if shifterState == .simulated {
                    shifterState = .disconnected
                    shifterName = nil
                }
            }
        }
    }

    @Published public var discoveredSensors: [DiscoveredSensor] = []

    @Published public var trainerState: SensorConnectionState = .disconnected
    @Published public var trainerName: String?
    @Published public var hasFTMSControl: Bool = false

    @Published public var heartRateState: SensorConnectionState = .disconnected
    @Published public var heartRateName: String?
    @Published public var heartRateBatteryPercent: Int?

    @Published public var shifterState: SensorConnectionState = .disconnected
    @Published public var shifterName: String?
    @Published public var lastStatusMessage: String = "Ready to pair sensors"

    // MARK: - Live Sensor Streams
    public var latestPowerWatts: Int = 0
    public var latestCadenceRPM: Double = 0
    public var latestTrainerSpeedMPS: Double = 0
    public var latestChestHR: Int?
    public var latestRRIntervalsMs: [Double] = []

    public let controllerActionSubject = PassthroughSubject<ControllerAction, Never>()
    public var isCurrentlyInERGMode: Bool = true

    public let simulator = MockTrainerSimulator()

    // MARK: - CoreBluetooth Internals
    #if canImport(CoreBluetooth) && !os(watchOS)
    private var centralManager: CBCentralManager?
    private var discoveredPeripherals: [UUID: CBPeripheral] = [:]
    private var trainerPeripheral: CBPeripheral?
    private var hrPeripheral: CBPeripheral?
    private var shifterPeripheral: CBPeripheral?

    private var ftmsControlPointChar: CBCharacteristic?
    private var zwiftSyncRXChar: CBCharacteristic?
    private var zwiftKeepaliveTimer: Timer?
    private var zwiftDecoder = ZwiftClickDecoder()
    private var pendingFTMSQueue: [Data] = []
    private var isAwaitingFTMSIndication: Bool = false
    #endif

    public override init() {
        super.init()
        #if canImport(CoreBluetooth) && !os(watchOS)
        self.centralManager = CBCentralManager(delegate: self, queue: nil)
        #endif
    }

    // MARK: - Public Control API

    public func startScanning() {
        #if canImport(CoreBluetooth) && !os(watchOS)
        guard let central = centralManager, central.state == .poweredOn else {
            lastStatusMessage = "Turn on Bluetooth or enable Simulator Mode."
            return
        }
        discoveredSensors.removeAll()
        isScanning = true
        lastStatusMessage = "Scanning for KICKR CORE II, Polar H10 & shifters..."

        let serviceUUIDs = [
            CBUUID(string: BLEUUIDs.ftmsService),
            CBUUID(string: BLEUUIDs.cyclingPowerService),
            CBUUID(string: BLEUUIDs.heartRateService),
            CBUUID(string: BLEUUIDs.openBikeControlService),
            CBUUID(string: BLEUUIDs.zwiftServiceShort),
            CBUUID(string: BLEUUIDs.zwiftServiceLegacy)
        ]
        central.scanForPeripherals(
            withServices: serviceUUIDs,
            options: [CBCentralManagerScanOptionAllowDuplicatesKey: false]
        )
        #else
        lastStatusMessage = "CoreBluetooth scanning is unavailable on this platform."
        #endif
    }

    public func stopScanning() {
        #if canImport(CoreBluetooth) && !os(watchOS)
        centralManager?.stopScan()
        #endif
        isScanning = false
    }

    public func connect(sensor: DiscoveredSensor) {
        #if canImport(CoreBluetooth) && !os(watchOS)
        guard let peripheral = discoveredPeripherals[sensor.id], let central = centralManager else { return }
        useSimulator = false
        switch sensor.role {
        case .smartTrainer:
            trainerPeripheral = peripheral
            trainerState = .connecting
            trainerName = sensor.name
        case .heartRateStrap:
            hrPeripheral = peripheral
            heartRateState = .connecting
            heartRateName = sensor.name
        case .shifterController:
            shifterPeripheral = peripheral
            shifterState = .connecting
            shifterName = sensor.name
        }
        peripheral.delegate = self
        central.connect(peripheral, options: nil)
        lastStatusMessage = "Connecting to \(sensor.name)..."
        #endif
    }

    public func disconnect(role: SensorRole) {
        #if canImport(CoreBluetooth) && !os(watchOS)
        switch role {
        case .smartTrainer:
            if let p = trainerPeripheral { centralManager?.cancelPeripheralConnection(p) }
            trainerPeripheral = nil
            ftmsControlPointChar = nil
            hasFTMSControl = false
            trainerState = .disconnected
            trainerName = nil
        case .heartRateStrap:
            if let p = hrPeripheral { centralManager?.cancelPeripheralConnection(p) }
            hrPeripheral = nil
            heartRateState = .disconnected
            heartRateName = nil
            heartRateBatteryPercent = nil
            latestChestHR = nil
        case .shifterController:
            zwiftKeepaliveTimer?.invalidate()
            zwiftKeepaliveTimer = nil
            if let p = shifterPeripheral { centralManager?.cancelPeripheralConnection(p) }
            shifterPeripheral = nil
            zwiftSyncRXChar = nil
            shifterState = .disconnected
            shifterName = nil
        }
        #endif
    }

    // MARK: - FTMS Trainer Commands (ERG / SIM / Resistance / Release)

    public func sendTargetPower(watts: Int) {
        isCurrentlyInERGMode = true
        if useSimulator {
            simulator.setTargetPower(watts)
            return
        }
        enqueueFTMSCommand(FTMSCodec.encodeSetTargetPower(watts: watts))
    }

    public func sendResistance(percent: Double) {
        isCurrentlyInERGMode = false
        if useSimulator {
            simulator.setResistancePercent(percent)
            return
        }
        enqueueFTMSCommand(FTMSCodec.encodeSetTargetResistance(percent: percent))
    }

    public func sendIndoorBikeSimulation(gradePercent: Double, windSpeedMPS: Double = 0.0) {
        isCurrentlyInERGMode = false
        if useSimulator {
            simulator.setSimulationGrade(gradePercent)
            return
        }
        enqueueFTMSCommand(
            FTMSCodec.encodeIndoorBikeSimulation(
                windSpeedMPS: windSpeedMPS,
                gradePercent: gradePercent
            )
        )
    }

    public func releaseTrainerControl() {
        if useSimulator { return }
        enqueueFTMSCommand(FTMSCodec.encodeStopOrPause(stop: true))
    }

    private func enqueueFTMSCommand(_ payload: Data) {
        #if canImport(CoreBluetooth) && !os(watchOS)
        // Coalesce repeated ERG/SIM setpoint writes so queue never backs up
        if let firstByte = payload.first,
           (firstByte == FTMSCodec.OpCode.setTargetPower.rawValue
            || firstByte == FTMSCodec.OpCode.setIndoorBikeSimulationParameters.rawValue
            || firstByte == FTMSCodec.OpCode.setTargetResistanceLevel.rawValue) {
            pendingFTMSQueue.removeAll { $0.first == firstByte }
        }
        pendingFTMSQueue.append(payload)
        flushFTMSQueueIfReady()
        #endif
    }

    #if canImport(CoreBluetooth) && !os(watchOS)
    private func flushFTMSQueueIfReady() {
        guard !isAwaitingFTMSIndication,
              let trainer = trainerPeripheral,
              let controlChar = ftmsControlPointChar,
              !pendingFTMSQueue.isEmpty else { return }

        let next = pendingFTMSQueue.removeFirst()
        isAwaitingFTMSIndication = true
        trainer.writeValue(next, for: controlChar, type: .withResponse)

        // Safety watchdog in case a trainer misses an indication
        Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(900))
            guard let self else { return }
            if self.isAwaitingFTMSIndication {
                self.isAwaitingFTMSIndication = false
                self.flushFTMSQueueIfReady()
            }
        }
    }
    #endif
}

// MARK: - CoreBluetooth Delegates
#if canImport(CoreBluetooth) && !os(watchOS)
extension SensorManager: CBCentralManagerDelegate, CBPeripheralDelegate {
    nonisolated public func centralManagerDidUpdateState(_ central: CBCentralManager) {
        let poweredOn = central.state == .poweredOn
        Task { @MainActor in
            self.isBluetoothPoweredOn = poweredOn
            if !poweredOn {
                self.isScanning = false
                self.lastStatusMessage = "Bluetooth is off — enable Bluetooth or turn on Simulator Mode."
            }
        }
    }

    nonisolated public func centralManager(
        _ central: CBCentralManager,
        didDiscover peripheral: CBPeripheral,
        advertisementData: [String: Any],
        rssi RSSI: NSNumber
    ) {
        let name = peripheral.name ?? (advertisementData[CBAdvertisementDataLocalNameKey] as? String) ?? "Unknown Sensor"
        let serviceUUIDs = (advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID]) ?? []
        let uuidStrings = Set(serviceUUIDs.map { $0.uuidString.uppercased() })

        let isFTMS = uuidStrings.contains(BLEUUIDs.ftmsService) || name.localizedCaseInsensitiveContains("KICKR")
        let isCPS = uuidStrings.contains(BLEUUIDs.cyclingPowerService)
        let isHRS = uuidStrings.contains(BLEUUIDs.heartRateService) || name.localizedCaseInsensitiveContains("POLAR")
        let isOBC = uuidStrings.contains(BLEUUIDs.openBikeControlService)
        let isZwift = uuidStrings.contains(BLEUUIDs.zwiftServiceShort)
            || uuidStrings.contains(BLEUUIDs.zwiftServiceLegacy)
            || name.localizedCaseInsensitiveContains("ZWIFT CLICK")
            || name.localizedCaseInsensitiveContains("ZWIFT PLAY")

        let role: SensorRole
        if isFTMS || isCPS {
            role = .smartTrainer
        } else if isHRS {
            role = .heartRateStrap
        } else if isOBC || isZwift {
            role = .shifterController
        } else {
            return
        }

        let sensor = DiscoveredSensor(
            id: peripheral.identifier,
            name: name,
            role: role,
            rssi: RSSI.intValue,
            supportsFTMS: isFTMS,
            supportsOpenBikeControl: isOBC,
            isZwiftController: isZwift
        )

        Task { @MainActor in
            self.discoveredPeripherals[peripheral.identifier] = peripheral
            if let existingIdx = self.discoveredSensors.firstIndex(where: { $0.id == sensor.id }) {
                self.discoveredSensors[existingIdx] = sensor
            } else {
                self.discoveredSensors.append(sensor)
            }
        }
    }

    nonisolated public func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        Task { @MainActor in
            if peripheral.identifier == self.trainerPeripheral?.identifier {
                self.trainerState = .connected
                self.lastStatusMessage = "Connected to \(peripheral.name ?? "Smart Trainer")"
                peripheral.discoverServices([
                    CBUUID(string: BLEUUIDs.ftmsService),
                    CBUUID(string: BLEUUIDs.cyclingPowerService)
                ])
            } else if peripheral.identifier == self.hrPeripheral?.identifier {
                self.heartRateState = .connected
                self.lastStatusMessage = "Connected to \(peripheral.name ?? "Heart Rate Strap")"
                peripheral.discoverServices([
                    CBUUID(string: BLEUUIDs.heartRateService),
                    CBUUID(string: BLEUUIDs.batteryService)
                ])
            } else if peripheral.identifier == self.shifterPeripheral?.identifier {
                self.shifterState = .connected
                self.lastStatusMessage = "Connected to \(peripheral.name ?? "Shifter Controller")"
                peripheral.discoverServices([
                    CBUUID(string: BLEUUIDs.openBikeControlService),
                    CBUUID(string: BLEUUIDs.zwiftServiceShort),
                    CBUUID(string: BLEUUIDs.zwiftServiceLegacy)
                ])
            }
        }
    }

    nonisolated public func centralManager(
        _ central: CBCentralManager,
        didDisconnectPeripheral peripheral: CBPeripheral,
        error: Error?
    ) {
        Task { @MainActor in
            if peripheral.identifier == self.trainerPeripheral?.identifier {
                self.trainerState = .disconnected
                self.hasFTMSControl = false
                self.ftmsControlPointChar = nil
                self.lastStatusMessage = "Trainer disconnected — attempting reconnect..."
                central.connect(peripheral, options: nil)
            } else if peripheral.identifier == self.hrPeripheral?.identifier {
                self.heartRateState = .disconnected
                self.latestChestHR = nil
                central.connect(peripheral, options: nil)
            } else if peripheral.identifier == self.shifterPeripheral?.identifier {
                self.shifterState = .disconnected
                self.zwiftKeepaliveTimer?.invalidate()
                self.zwiftKeepaliveTimer = nil
            }
        }
    }

    nonisolated public func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard let services = peripheral.services else { return }
        for service in services {
            peripheral.discoverCharacteristics(nil, for: service)
        }
    }

    nonisolated public func peripheral(
        _ peripheral: CBPeripheral,
        didDiscoverCharacteristicsFor service: CBService,
        error: Error?
    ) {
        guard let chars = service.characteristics else { return }
        Task { @MainActor in
            for char in chars {
                let uuid = char.uuid.uuidString.uppercased()
                switch uuid {
                case BLEUUIDs.ftmsIndoorBikeData, BLEUUIDs.ftmsStatus, BLEUUIDs.cyclingPowerMeasurement:
                    peripheral.setNotifyValue(true, for: char)

                case BLEUUIDs.ftmsControlPoint:
                    self.ftmsControlPointChar = char
                    peripheral.setNotifyValue(true, for: char)
                    // Request FTMS control & start session immediately
                    self.enqueueFTMSCommand(FTMSCodec.encodeRequestControl())
                    self.enqueueFTMSCommand(FTMSCodec.encodeStartOrResume())

                case BLEUUIDs.heartRateMeasurement:
                    peripheral.setNotifyValue(true, for: char)

                case BLEUUIDs.batteryLevel:
                    peripheral.readValue(for: char)
                    peripheral.setNotifyValue(true, for: char)

                case BLEUUIDs.openBikeControlButtonState:
                    peripheral.setNotifyValue(true, for: char)

                case BLEUUIDs.openBikeControlAppInfo:
                    let info = OpenBikeControlCodec.encodeAppInfo()
                    peripheral.writeValue(info, for: char, type: .withResponse)

                case BLEUUIDs.zwiftAsyncChar, BLEUUIDs.zwiftSyncTXChar:
                    peripheral.setNotifyValue(true, for: char)

                case BLEUUIDs.zwiftSyncRXChar:
                    self.zwiftSyncRXChar = char
                    for frame in ZwiftClickDecoder.activationFrames {
                        peripheral.writeValue(frame, for: char, type: .withoutResponse)
                    }
                    self.zwiftKeepaliveTimer?.invalidate()
                    self.zwiftKeepaliveTimer = Timer.scheduledTimer(withTimeInterval: 3.0, repeats: true) { [weak self, weak peripheral, weak char] _ in
                        guard let self, let p = peripheral, let c = char else { return }
                        Task { @MainActor in
                            if self.shifterState == .connected {
                                p.writeValue(ZwiftClickDecoder.rideOnHandshake, for: c, type: .withoutResponse)
                            }
                        }
                    }

                default:
                    break
                }
            }
        }
    }

    nonisolated public func peripheral(
        _ peripheral: CBPeripheral,
        didUpdateValueFor characteristic: CBCharacteristic,
        error: Error?
    ) {
        guard let data = characteristic.value else { return }
        let uuid = characteristic.uuid.uuidString.uppercased()

        Task { @MainActor in
            switch uuid {
            case BLEUUIDs.ftmsIndoorBikeData:
                if let decoded = FTMSCodec.decodeIndoorBikeData(data) {
                    if let p = decoded.instantaneousPowerWatts { self.latestPowerWatts = p }
                    if let c = decoded.instantaneousCadenceRPM { self.latestCadenceRPM = c }
                    if let s = decoded.instantaneousSpeedMPS { self.latestTrainerSpeedMPS = s }
                    // Use KICKR Bridge HR only if dedicated Polar H10 isn't connected
                    if self.hrPeripheral == nil, let hr = decoded.heartRateBPM {
                        self.latestChestHR = hr
                    }
                }

            case BLEUUIDs.cyclingPowerMeasurement:
                if let p = FTMSCodec.decodeCyclingPowerMeasurement(data) {
                    self.latestPowerWatts = p
                }

            case BLEUUIDs.ftmsControlPoint:
                if let resp = FTMSCodec.decodeControlPointResponse(data) {
                    if resp.requestOpCode == FTMSCodec.OpCode.requestControl.rawValue && resp.resultCode == .success {
                        self.hasFTMSControl = true
                        self.lastStatusMessage = "FTMS control active on \(peripheral.name ?? "Trainer")"
                    } else if resp.resultCode == .controlNotPermitted {
                        self.lastStatusMessage = "Another app controls the trainer — close Zwift first."
                    }
                }
                self.isAwaitingFTMSIndication = false
                self.flushFTMSQueueIfReady()

            case BLEUUIDs.heartRateMeasurement:
                if let hr = HeartRateCodec.decode(data) {
                    self.latestChestHR = hr.bpm
                    if !hr.rrIntervalsMs.isEmpty {
                        self.latestRRIntervalsMs = hr.rrIntervalsMs
                    }
                }

            case BLEUUIDs.batteryLevel:
                if let first = data.first {
                    self.heartRateBatteryPercent = Int(first)
                }

            case BLEUUIDs.openBikeControlButtonState:
                let actions = OpenBikeControlCodec.decodeButtonState(data, isERGMode: self.isCurrentlyInERGMode)
                for action in actions {
                    self.controllerActionSubject.send(action)
                }

            case BLEUUIDs.zwiftAsyncChar:
                let actions = self.zwiftDecoder.decodeNotification(data, isERGMode: self.isCurrentlyInERGMode)
                for action in actions {
                    self.controllerActionSubject.send(action)
                }

            default:
                break
            }
        }
    }
}
#endif
