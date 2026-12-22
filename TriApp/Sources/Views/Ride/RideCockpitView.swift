import SwiftUI
import Charts
import TriCore

/// Primary live indoor cycling cockpit combining:
/// - Switchable Virtual World (SceneKit 3D), Live World (MapKit 3D Flyover), and Data HUD
/// - Instant ERG target control (e.g. 180W) + 1-tap Free Ride / SIM override
/// - 24-speed Zwift Cog virtual shifting paddles (+ Mac keyboard shortcuts)
/// - Live Polar H10 chest strap vs Apple Watch optical HR comparison
/// - Real-time Swift Charts power & heart rate stream
public struct RideCockpitView: View {
    @EnvironmentObject private var store: TriFlowStore
    @ObservedObject private var engine: RideSessionEngine
    @ObservedObject private var sensors: SensorManager

    @State private var showSensorSheet = false
    @State private var showQuickERGAlert = false
    @State private var quickERGInput: String = "180"
    @State private var liveCameraStyle: LiveWorldCameraStyle = .detailed3D

    public init(engine: RideSessionEngine, sensors: SensorManager) {
        self._engine = ObservedObject(wrappedValue: engine)
        self._sensors = ObservedObject(wrappedValue: sensors)
    }

    private var units: UnitSystem { store.settings.unitSystem }

    private var displayedWatts: Int {
        store.settings.threeSecondPowerSmoothing
            ? engine.telemetry.threeSecondPowerWatts
            : engine.telemetry.instantPowerWatts
    }

    private var currentZone: PowerZone {
        PowerZone.zone(forWatts: displayedWatts, ftp: store.settings.ftpWatts)
    }

    public var body: some View {
        ZStack {
            worldBackground
                .ignoresSafeArea(edges: .bottom)

            VStack(spacing: 10) {
                topControlBar

                if engine.worldMode == .liveMap3D {
                    liveCameraStyleBar
                }

                if let cue = engine.activeCoachCue, engine.isRiding {
                    Text(cue)
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                        .background(.ultraThinMaterial, in: Capsule())
                }

                Spacer()

                if engine.isRiding {
                    liveMetricsGrid
                    if engine.worldMode != .dataOnly {
                        compactChartStrip
                    } else {
                        expandedChartPanel
                    }
                    rideActionControls
                } else {
                    readyToRideCard
                }
            }
            .padding()
        }
        .sheet(isPresented: $showSensorSheet) {
            NavigationStack {
                SensorPairingView(sensors: sensors)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { showSensorSheet = false }
                        }
                    }
            }
            .frame(minWidth: 420, minHeight: 480)
        }
        .alert("Set Quick ERG Target", isPresented: $showQuickERGAlert) {
            TextField("Target Watts (e.g. 180)", text: $quickERGInput)
                #if os(iOS)
                .keyboardType(.numberPad)
                #endif
            Button("Hold Watts") {
                if let watts = Int(quickERGInput.trimmingCharacters(in: .whitespaces)) {
                    engine.manualERGTargetWatts = max(50, min(1200, watts))
                    if !engine.isRiding {
                        engine.startRide(workout: nil, route: engine.activeRoute, mode: .erg, world: engine.worldMode)
                    } else {
                        engine.setControlMode(.erg)
                    }
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Your Wahoo KICKR CORE II will automatically hold this wattage in ERG mode. You can override or switch to Free Ride anytime.")
        }
    }

    // MARK: - World Background Stage

    @ViewBuilder
    private var worldBackground: some View {
        switch engine.worldMode {
        case .virtual3D:
            VirtualWorldSceneView(
                theme: engine.activeRoute.virtualTheme,
                speedMPS: engine.telemetry.speedMetersPerSecond,
                gradePercent: engine.telemetry.currentGradePercent,
                distanceMeters: engine.telemetry.distanceMeters,
                powerZoneHex: currentZone.hexColor,
                showUpcomingGate: engine.activeWorkout != nil
            )
            .overlay(
                LinearGradient(
                    colors: [Color.black.opacity(0.45), Color.clear, Color.black.opacity(0.65)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
        case .liveMap3D:
            LiveWorldMapView(
                route: engine.activeRoute,
                riderLatitude: engine.telemetry.latitude ?? engine.activeRoute.points.first?.latitude ?? 40.67162,
                riderLongitude: engine.telemetry.longitude ?? engine.activeRoute.points.first?.longitude ?? -73.97018,
                riderHeading: engine.telemetry.headingDegrees ?? engine.activeRoute.points.first?.headingDegrees ?? 215,
                cameraStyle: liveCameraStyle,
                isRiding: engine.isRiding && !engine.isPaused,
                cadenceRPM: engine.telemetry.cadenceRPM,
                gradePercent: engine.telemetry.currentGradePercent
            )
            .overlay(
                LinearGradient(
                    colors: [Color.black.opacity(0.38), Color.clear, Color.black.opacity(0.68)],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .allowsHitTesting(false)
            )
        case .dataOnly:
            Color(white: 0.08)
        }
    }

    private var liveCameraStyleBar: some View {
        HStack(spacing: 6) {
            ForEach(LiveWorldCameraStyle.allCases) { style in
                let isSelected = (liveCameraStyle == style)
                Button {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                        liveCameraStyle = style
                    }
                } label: {
                    Label(style.rawValue, systemImage: style.icon)
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            isSelected ? AnyShapeStyle(Color.cyan.opacity(0.9)) : AnyShapeStyle(.ultraThinMaterial),
                            in: Capsule()
                        )
                        .foregroundStyle(isSelected ? .black : .primary)
                }
                .buttonStyle(.plain)
            }
            Spacer()
        }
    }

    // MARK: - Top Control Bar

    private var topControlBar: some View {
        HStack(spacing: 10) {
            Picker("World", selection: $engine.worldMode) {
                ForEach(WorldDisplayMode.allCases) { mode in
                    Text(mode.displayName).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .frame(maxWidth: 320)

            Spacer()

            Button {
                showSensorSheet = true
            } label: {
                HStack(spacing: 6) {
                    Circle()
                        .fill(trainerStatusColor)
                        .frame(width: 8, height: 8)
                    Text(sensors.useSimulator ? "Sim" : (sensors.trainerState == .connected ? "KICKR" : "Sensors"))
                        .font(.caption.weight(.semibold))
                    if sensors.heartRateState == .connected || sensors.heartRateState == .simulated {
                        Image(systemName: "heart.fill")
                            .font(.caption2)
                            .foregroundStyle(.red)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(.ultraThinMaterial, in: Capsule())
            }
            .buttonStyle(.plain)
        }
    }

    private var trainerStatusColor: Color {
        switch sensors.trainerState {
        case .connected: return .green
        case .simulated: return .cyan
        case .connecting, .scanning: return .orange
        case .disconnected: return .red
        }
    }

    // MARK: - Ready Card (Before Starting Ride)

    private var readyToRideCard: some View {
        VStack(spacing: 16) {
            VStack(spacing: 4) {
                Text(engine.activeWorkout?.title ?? engine.activeRoute.name)
                    .font(.title2.bold())
                    .multilineTextAlignment(.center)
                Text(engine.activeWorkout != nil
                     ? "Structured ERG Workout • \(engine.activeRoute.name)"
                     : "\(engine.worldMode.displayName) • \(String(format: "%.1f", units.formatDistance(meters: engine.activeRoute.totalDistanceMeters))) \(units.distanceSymbol)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 12) {
                Button {
                    engine.startRide(workout: engine.activeWorkout, route: engine.activeRoute, mode: engine.activeWorkout != nil ? .erg : .sim, world: engine.worldMode)
                } label: {
                    Label("Start Ride", systemImage: "play.fill")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                }
                .buttonStyle(.borderedProminent)

                Button {
                    quickERGInput = "\(engine.manualERGTargetWatts)"
                    showQuickERGAlert = true
                } label: {
                    Label("ERG \(engine.manualERGTargetWatts)W", systemImage: "bolt.fill")
                        .font(.headline)
                        .padding(.vertical, 10)
                }
                .buttonStyle(.bordered)
            }

            if sensors.trainerState == .disconnected {
                Text("No trainer paired yet — tapping Start Ride activates the realistic KICKR CORE II & Polar H10 Simulator automatically, or tap Sensors above to pair via Bluetooth.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(20)
        .frame(maxWidth: 520)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20))
    }

    // MARK: - Live Telemetry HUD

    private var liveMetricsGrid: some View {
        VStack(spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                // Primary Power Card
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("POWER")
                            .font(.caption2.bold())
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(currentZone.shortCode)
                            .font(.caption2.bold())
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(zoneColor(currentZone).opacity(0.25), in: Capsule())
                            .foregroundStyle(zoneColor(currentZone))
                    }

                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text("\(displayedWatts)")
                            .font(.system(size: 46, weight: .heavy, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(zoneColor(currentZone))
                        Text("W")
                            .font(.headline)
                            .foregroundStyle(.secondary)
                    }

                    if let target = engine.telemetry.targetPowerWatts, engine.controlMode == .erg {
                        HStack(spacing: 4) {
                            Image(systemName: engine.isERGRecoveryGuardActive ? "exclamationmark.triangle.fill" : "lock.fill")
                                .font(.caption2)
                            Text(engine.isERGRecoveryGuardActive ? "Guard \(target)W" : "ERG \(target)W")
                                .font(.caption.bold())
                        }
                        .foregroundStyle(engine.isERGRecoveryGuardActive ? .yellow : .cyan)
                    } else {
                        Text("\(engine.controlMode.displayName) • Gear \(engine.virtualGear)/\(store.settings.virtualShifting.totalGears)")
                            .font(.caption.bold())
                            .foregroundStyle(.orange)
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))

                // Dual Heart Rate Comparison Card (Polar H10 Chest vs Apple Watch Wrist)
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Label("HEART RATE", systemImage: "heart.fill")
                            .font(.caption2.bold())
                            .foregroundStyle(.red)
                        Spacer()
                        if let delta = engine.telemetry.watchVsChestHeartRateDelta {
                            Text("Watch \(delta >= 0 ? "+\(delta)" : "\(delta)")")
                                .font(.caption2.bold())
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(abs(delta) <= 3 ? Color.green.opacity(0.25) : Color.orange.opacity(0.25), in: Capsule())
                                .foregroundStyle(abs(delta) <= 3 ? .green : .orange)
                        }
                    }

                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(engine.telemetry.chestHeartRateBPM.map(String.init) ?? "--")
                            .font(.system(size: 46, weight: .heavy, design: .rounded))
                            .monospacedDigit()
                        Text("bpm")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    HStack(spacing: 8) {
                        Text("H10 Chest")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        if let watchHR = engine.telemetry.watchHeartRateBPM {
                            Text("• Watch \(watchHR)")
                                .font(.caption2.bold())
                                .foregroundStyle(.pink)
                        }
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
            }

            // Secondary Telemetry Row
            HStack(spacing: 8) {
                metricPill(title: "CADENCE", value: "\(Int(engine.telemetry.cadenceRPM.rounded()))", unit: "rpm")
                metricPill(
                    title: "SPEED",
                    value: String(format: "%.1f", units.formatSpeed(metersPerSecond: engine.telemetry.speedMetersPerSecond)),
                    unit: units.speedSymbol
                )
                metricPill(
                    title: "DIST",
                    value: String(format: "%.2f", units.formatDistance(meters: engine.telemetry.distanceMeters)),
                    unit: units.distanceSymbol
                )
                metricPill(
                    title: "GRADE",
                    value: String(format: "%+.1f%%", engine.telemetry.currentGradePercent),
                    unit: ""
                )
                metricPill(title: "TIME", value: formatClock(engine.telemetry.elapsedSeconds), unit: "")
            }
        }
    }

    private func metricPill(title: String, value: String, unit: String) -> some View {
        VStack(spacing: 2) {
            Text(title)
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(value)
                    .font(.subheadline.bold().monospacedDigit())
                if !unit.isEmpty {
                    Text(unit)
                        .font(.system(size: 9))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
    }

    // MARK: - Live Telemetry Chart

    private var compactChartStrip: some View {
        Chart(engine.recentSamples, id: \.elapsedSeconds) { sample in
            AreaMark(
                x: .value("Time", sample.elapsedSeconds),
                y: .value("Watts", sample.powerWatts)
            )
            .foregroundStyle(LinearGradient(colors: [.cyan.opacity(0.45), .clear], startPoint: .top, endPoint: .bottom))

            LineMark(
                x: .value("Time", sample.elapsedSeconds),
                y: .value("Watts", sample.powerWatts)
            )
            .foregroundStyle(.cyan)

            if let hr = sample.chestHeartRateBPM {
                LineMark(
                    x: .value("Time", sample.elapsedSeconds),
                    y: .value("HR", hr)
                )
                .foregroundStyle(.red)
            }
        }
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .frame(height: 64)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14))
    }

    private var expandedChartPanel: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Live Power (Cyan) & Polar H10 Heart Rate (Red)")
                .font(.caption.bold())
                .foregroundStyle(.secondary)
            Chart(engine.recentSamples, id: \.elapsedSeconds) { sample in
                LineMark(
                    x: .value("Time", sample.elapsedSeconds),
                    y: .value("Watts", sample.powerWatts)
                )
                .foregroundStyle(.cyan)
                if let hr = sample.chestHeartRateBPM {
                    LineMark(
                        x: .value("Time", sample.elapsedSeconds),
                        y: .value("HR", hr)
                    )
                    .foregroundStyle(.red)
                }
            }
            .frame(height: 180)
        }
        .padding(12)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
    }

    // MARK: - Ride Action Controls (ERG Override + 24-Speed Virtual Shifting + Finish)

    private var rideActionControls: some View {
        VStack(spacing: 10) {
            // Mode Switcher (ERG vs SIM vs Free Ride)
            Picker("Control Mode", selection: Binding(
                get: { engine.controlMode },
                set: { engine.setControlMode($0) }
            )) {
                ForEach(TrainerControlMode.allCases) { mode in
                    Text(mode.displayName).tag(mode)
                }
            }
            .pickerStyle(.segmented)

            HStack(spacing: 10) {
                if engine.controlMode == .erg {
                    Button {
                        engine.adjustTargetPower(deltaWatts: -5)
                    } label: {
                        Label("-5W", systemImage: "minus.circle.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .keyboardShortcut(.downArrow, modifiers: [])

                    Button {
                        engine.adjustTargetPower(deltaWatts: 5)
                    } label: {
                        Label("+5W", systemImage: "plus.circle.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .keyboardShortcut(.upArrow, modifiers: [])
                } else {
                    // 24-Speed Virtual Shifting Paddles for Zwift Cog
                    Button {
                        engine.shiftGear(delta: -1)
                    } label: {
                        Label("Gear −", systemImage: "chevron.down.circle.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .keyboardShortcut("[", modifiers: [])

                    Text("G\(engine.virtualGear)")
                        .font(.headline.monospacedDigit())
                        .frame(minWidth: 44)

                    Button {
                        engine.shiftGear(delta: 1)
                    } label: {
                        Label("Gear +", systemImage: "chevron.up.circle.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .keyboardShortcut("]", modifiers: [])
                }

                Button {
                    engine.togglePause()
                } label: {
                    Image(systemName: engine.isPaused ? "play.fill" : "pause.fill")
                        .frame(width: 44, height: 32)
                }
                .buttonStyle(.borderedProminent)
                .tint(engine.isPaused ? .green : .orange)
                .keyboardShortcut(.space, modifiers: [])

                Button(role: .destructive) {
                    if let completed = engine.finishRide() {
                        store.pendingSummaryRide = completed
                    }
                } label: {
                    Image(systemName: "stop.fill")
                        .frame(width: 44, height: 32)
                }
                .buttonStyle(.borderedProminent)
                .tint(.red)
            }
        }
        .padding(12)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18))
    }

    private func zoneColor(_ zone: PowerZone) -> Color {
        switch zone {
        case .recovery: return .gray
        case .endurance: return .blue
        case .tempo: return .green
        case .threshold: return .yellow
        case .vo2Max: return .orange
        case .anaerobic: return .pink
        }
    }

    private func formatClock(_ seconds: TimeInterval) -> String {
        let total = Int(seconds)
        let h = total / 3600
        let m = (total % 3600) / 60
        let s = total % 60
        if h > 0 { return String(format: "%d:%02d:%02d", h, m, s) }
        return String(format: "%02d:%02d", m, s)
    }
}
