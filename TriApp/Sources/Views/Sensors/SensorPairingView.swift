import SwiftUI
import TriCore

/// Bluetooth LE sensor pairing sheet for Wahoo KICKR CORE II, Polar H10, OpenBikeControl / Zwift Click, and Simulator Mode.
public struct SensorPairingView: View {
    @EnvironmentObject private var store: TriFlowStore
    @ObservedObject var sensors: SensorManager

    public init(sensors: SensorManager) {
        self._sensors = ObservedObject(wrappedValue: sensors)
    }

    public var body: some View {
        List {
            if BuildSimulationPolicy.isSimulationAllowedInThisBuild {
                Section("Testing Without Hardware (TestFlight Only)") {
                    Toggle("Built-in Trainer & Polar H10 Simulator", isOn: Binding(
                        get: { store.settings.allowSimulatedTrainer && sensors.useSimulator },
                        set: { enabled in
                            store.settings.allowSimulatedTrainer = enabled
                            sensors.useSimulator = enabled
                        }
                    ))
                    Text("Simulates realistic KICKR CORE II ERG/SIM power and Polar H10 HR for testing without hardware. Disabled in Release builds.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Section("Paired Slots") {
                sensorSlotRow(
                    title: "Smart Trainer (FTMS)",
                    subtitle: sensors.trainerName ?? "Wahoo KICKR CORE II",
                    state: sensors.trainerState,
                    detail: sensors.hasFTMSControl ? "FTMS Control Active" : nil,
                    role: .smartTrainer
                )
                sensorSlotRow(
                    title: "Heart Rate Strap",
                    subtitle: sensors.heartRateName ?? "Polar H10",
                    state: sensors.heartRateState,
                    detail: sensors.heartRateBatteryPercent.map { "Battery \($0)%" },
                    role: .heartRateStrap
                )
                sensorSlotRow(
                    title: "Virtual Shifter",
                    subtitle: sensors.shifterName ?? "OpenBikeControl / Zwift Click",
                    state: sensors.shifterState,
                    detail: nil,
                    role: .shifterController
                )
            }

            Section {
                HStack {
                    Button(sensors.isScanning ? "Stop Scan" : "Scan Bluetooth Sensors") {
                        if sensors.isScanning {
                            sensors.stopScanning()
                        } else {
                            sensors.startScanning()
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    Spacer()
                    if sensors.isScanning {
                        ProgressView()
                    }
                }

                if sensors.discoveredSensors.isEmpty {
                    Text(sensors.lastStatusMessage)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(sensors.discoveredSensors) { device in
                        HStack {
                            VStack(alignment: .leading) {
                                Text(device.name).font(.headline)
                                Text("\(device.role.displayName) • RSSI \(device.rssi) dBm")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button("Connect") {
                                sensors.connect(sensor: device)
                            }
                            .buttonStyle(.bordered)
                        }
                    }
                }
            } header: {
                Text("Nearby Bluetooth Devices")
            } footer: {
                Text("Tip: Close Zwift before connecting so your KICKR CORE II releases FTMS control. For Zwift Click v2, you can connect directly (after Zwift's 24h unlock) or via an OpenBikeControl bridge like BikeControl.")
            }
        }
        .navigationTitle("Sensors")
    }

    private func sensorSlotRow(
        title: String,
        subtitle: String,
        state: SensorConnectionState,
        detail: String?,
        role: SensorRole
    ) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.headline)
                Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
                if let detail {
                    Text(detail).font(.caption).foregroundStyle(.green)
                }
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 4) {
                Text(state.rawValue)
                    .font(.caption.bold())
                    .foregroundStyle(state == .connected || state == .simulated ? .green : .secondary)
                if state == .connected {
                    Button("Disconnect", role: .destructive) {
                        sensors.disconnect(role: role)
                    }
                    .font(.caption)
                }
            }
        }
    }
}
