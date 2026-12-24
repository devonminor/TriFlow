import SwiftUI
import Charts
import TriCore
#if os(iOS)
import UIKit
#endif

/// Primary live indoor cycling cockpit combining:
/// - Switchable Virtual World (SceneKit 3D), Live World (MapKit 3D Park / Satellite / Rider POV), and Data HUD
/// - Clean uncluttered HUD: Camera, Lighting, Audio & Spotify controls stay hidden until long-pressing the screen or pulling/tapping Quick Controls
/// - Condensed low-profile live telemetry dashboard keeping all metrics & charts clear of the cyclist
/// - Instant ERG target control (e.g. 180W) + 1-tap Free Ride override
/// - Clean single-line 24-speed Zwift Cog virtual shifting paddles (+ Mac keyboard shortcuts)
/// - Live Polar H10 chest strap vs Apple Watch optical HR comparison
/// - Smooth dual-series Swift Charts power & heart rate stream
public struct RideCockpitView: View {
    @EnvironmentObject private var store: TriFlowStore
    @ObservedObject private var engine: RideSessionEngine
    @ObservedObject private var sensors: SensorManager
    @ObservedObject private var osmScenery = OSMRouteSceneryService.shared

    @State private var showSensorSheet = false
    @State private var showQuickERGAlert = false
    @State private var showWorkoutPlanSheet = false
    @State private var showWorkoutLibrarySheet = false
    @State private var showRouteLibrarySheet = false
    @State private var showQuickControlsDrawer = false
    @State private var quickERGInput: String = "180"
    @State private var liveCameraStyle: LiveWorldCameraStyle = .detailed3D
    @State private var virtualCameraMode: VirtualCameraMode = .motoChase
    @State private var virtualLightingMode: VirtualLightingMode = .daylight
    @State private var isMiniHUD: Bool = false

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

    private func triggerQuickControlsHaptic() {
        #if os(iOS)
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        #endif
    }

    private func toggleQuickControlsDrawer() {
        triggerQuickControlsHaptic()
        withAnimation(.spring(response: 0.30, dampingFraction: 0.84)) {
            showQuickControlsDrawer.toggle()
        }
    }

    public var body: some View {
        ZStack {
            worldBackground
                .ignoresSafeArea(edges: .bottom)
                .contentShape(Rectangle())
                .onLongPressGesture(minimumDuration: 0.35) {
                    toggleQuickControlsDrawer()
                }

            VStack(spacing: 6) {
                topControlBar

                // Interrupted Ride Recovery Banner (shown pre-ride if a prior session was interrupted)
                if !engine.isRiding, let checkpoint = engine.recoverableCheckpoint {
                    interruptedRideRecoveryBanner(checkpoint)
                }

                // Non-overlapping row: active GPX/coach/gate cue on the left + Upcoming Slope Pill on the right
                if engine.worldMode != .dataOnly || (engine.isRiding && (engine.activeCoachCue != nil || engine.activeRouteCue != nil || engine.upcomingIntervalGate != nil)) {
                    HStack(alignment: .top, spacing: 8) {
                        if engine.isRiding {
                            VStack(alignment: .leading, spacing: 6) {
                                if let gate = engine.upcomingIntervalGate {
                                    upcomingGateBadge(gate)
                                }
                                activeCueBanner
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        } else {
                            Spacer(minLength: 0)
                        }

                        if engine.worldMode != .dataOnly {
                            UpcomingSlopePill(
                                route: engine.activeRoute,
                                distanceMeters: engine.telemetry.distanceMeters,
                                currentGradePercent: engine.telemetry.currentGradePercent
                            )
                            .allowsHitTesting(false)
                        }
                    }
                }

                if engine.isRiding {
                    Spacer(minLength: 6)
                    if isMiniHUD {
                        compactMiniHUDStrip
                    } else if engine.worldMode == .dataOnly {
                        liveMetricsGrid
                        expandedChartPanel
                        rideActionControls
                    } else {
                        condensedLiveDashboard
                    }
                } else if engine.worldMode == .dataOnly {
                    dataHUDPreRideView
                } else {
                    Spacer(minLength: 10)
                    readyToRideCard
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)

            // On-demand Quick Controls Drawer (Camera, Lighting, Pacers, Audio & Spotify DJ)
            // Revealed by long-pressing the screen, swiping/holding up on controls, or tapping the Controls button
            if showQuickControlsDrawer {
                Color.black.opacity(0.42)
                    .ignoresSafeArea()
                    .onTapGesture {
                        withAnimation(.spring(response: 0.26, dampingFraction: 0.86)) {
                            showQuickControlsDrawer = false
                        }
                    }
                    .transition(.opacity)

                VStack {
                    Spacer(minLength: 0)
                    quickControlsDrawer
                        .padding(.horizontal, 12)
                        .padding(.bottom, 12)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .zIndex(20)
            }
        }
        .preferredColorScheme(.dark)
        .task(id: engine.activeRoute.id) {
            _ = await osmScenery.loadScenery(for: engine.activeRoute)
        }
        .onAppear {
            if store.spotifyService.isConnected {
                store.spotifyService.startPolling()
            }
        }
        .onDisappear {
            store.spotifyService.stopPolling()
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
            #if os(macOS)
            .frame(minWidth: 460, minHeight: 500)
            #endif
        }
        .sheet(isPresented: $showWorkoutPlanSheet) {
            if let workout = engine.activeWorkout {
                WorkoutPlanPreviewSheet(
                    workout: workout,
                    ftpWatts: store.settings.ftpWatts,
                    onStartRide: {
                        engine.startRide(workout: workout, route: engine.activeRoute, mode: .erg, world: engine.worldMode)
                    }
                )
                #if os(macOS)
                .frame(minWidth: 460, minHeight: 560)
                #endif
            }
        }
        .sheet(isPresented: $showWorkoutLibrarySheet) {
            NavigationStack {
                WorkoutLibraryView(onSelectionComplete: {
                    showWorkoutLibrarySheet = false
                })
                .environmentObject(store)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Done") { showWorkoutLibrarySheet = false }
                    }
                }
            }
            #if os(macOS)
            .frame(minWidth: 500, minHeight: 600)
            #endif
        }
        .sheet(isPresented: $showRouteLibrarySheet) {
            NavigationStack {
                RouteLibraryView(onSelectionComplete: {
                    showRouteLibrarySheet = false
                })
                .environmentObject(store)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Done") { showRouteLibrarySheet = false }
                    }
                }
            }
            #if os(macOS)
            .frame(minWidth: 500, minHeight: 600)
            #endif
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
                route: engine.activeRoute,
                theme: engine.activeRoute.virtualTheme,
                speedMPS: engine.telemetry.speedMetersPerSecond,
                cadenceRPM: engine.telemetry.cadenceRPM,
                gradePercent: engine.telemetry.currentGradePercent,
                distanceMeters: engine.telemetry.distanceMeters,
                powerWatts: displayedWatts,
                ftpWatts: store.settings.ftpWatts,
                powerZoneHex: currentZone.hexColor,
                showUpcomingGate: engine.activeWorkout != nil,
                upcomingGate: engine.upcomingIntervalGate,
                cameraMode: virtualCameraMode,
                lightingMode: virtualLightingMode,
                showPacers: store.settings.showVirtualPacers,
                scenery: osmScenery.activeScenery?.routeID == engine.activeRoute.id ? osmScenery.activeScenery : nil,
                isRiding: engine.isRiding && !engine.isPaused
            )
            .overlay(
                LinearGradient(
                    colors: [Color.black.opacity(0.26), Color.clear, Color.black.opacity(0.45)],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .allowsHitTesting(false)
            )
        case .liveMap3D:
            LiveWorldMapView(
                route: engine.activeRoute,
                distanceMeters: engine.telemetry.distanceMeters,
                speedMPS: engine.telemetry.speedMetersPerSecond,
                cameraStyle: liveCameraStyle,
                isRiding: engine.isRiding && !engine.isPaused,
                cadenceRPM: engine.telemetry.cadenceRPM,
                gradePercent: engine.telemetry.currentGradePercent
            )
            .overlay(
                LinearGradient(
                    colors: [Color.black.opacity(0.24), Color.clear, Color.black.opacity(0.45)],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .allowsHitTesting(false)
            )
        case .dataOnly:
            TriTheme.heroBackground
        }
    }

    // MARK: - Top Control Bar & On-Demand Quick Controls Drawer

    private var topControlBar: some View {
        HStack(spacing: 7) {
            Picker("World", selection: $engine.worldMode) {
                ForEach(WorldDisplayMode.allCases) { mode in
                    Text(mode.shortLabel).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .frame(maxWidth: 204)

            Spacer(minLength: 4)

            // Compact Quick Controls trigger (Camera, Lighting, Audio & Spotify DJ)
            Button {
                toggleQuickControlsDrawer()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "slider.horizontal.3")
                        .font(.caption.weight(.bold))
                    if store.spotifyService.playback.isPlaying {
                        Circle()
                            .fill(Color(red: 0.11, green: 0.73, blue: 0.33))
                            .frame(width: 6, height: 6)
                    }
                }
                .foregroundStyle(showQuickControlsDrawer ? .black : .white)
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(
                    showQuickControlsDrawer
                        ? Color.cyan
                        : Color(red: 0.05, green: 0.08, blue: 0.14).opacity(0.84),
                    in: Capsule()
                )
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Camera, Audio & Spotify Controls")

            if engine.isRiding {
                Button {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                        isMiniHUD.toggle()
                    }
                } label: {
                    Image(systemName: isMiniHUD ? "rectangle.expand.vertical" : "rectangle.compress.vertical")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(isMiniHUD ? .cyan : .white)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 7)
                        .background(Color(red: 0.05, green: 0.08, blue: 0.14).opacity(0.84), in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isMiniHUD ? "Expand HUD" : "Mini HUD")
            }

            Button {
                showSensorSheet = true
            } label: {
                HStack(spacing: 5) {
                    Circle()
                        .fill(trainerStatusColor)
                        .frame(width: 8, height: 8)
                    Text(sensors.useSimulator ? "Sim" : (sensors.trainerState == .connected ? "KICKR" : "Sensors"))
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                    if sensors.heartRateState == .connected || sensors.heartRateState == .simulated {
                        Image(systemName: "heart.fill")
                            .font(.caption2)
                            .foregroundStyle(.red)
                    }
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 7)
                .background(Color(red: 0.05, green: 0.08, blue: 0.14).opacity(0.84), in: Capsule())
            }
            .buttonStyle(.plain)
        }
    }

    private var quickControlsDrawer: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Ride Controls", systemImage: "slider.horizontal.3")
                    .font(.subheadline.bold())
                    .foregroundStyle(.white)
                Spacer()
                Text("Long-press screen anytime")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Button {
                    withAnimation(.spring(response: 0.26, dampingFraction: 0.86)) {
                        showQuickControlsDrawer = false
                    }
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }

            // Camera Views Section
            if engine.worldMode == .virtual3D {
                VStack(alignment: .leading, spacing: 6) {
                    Text("CAMERA ANGLE")
                        .font(.system(size: 10, weight: .bold))
                        .tracking(0.8)
                        .foregroundStyle(.secondary)
                    virtualWorldCameraStrip
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("WORLD & AUDIO")
                        .font(.system(size: 10, weight: .bold))
                        .tracking(0.8)
                        .foregroundStyle(.secondary)
                    virtualWorldOptionsStrip
                }
            } else if engine.worldMode == .liveMap3D {
                VStack(alignment: .leading, spacing: 6) {
                    Text("MAP CAMERA & AUDIO")
                        .font(.system(size: 10, weight: .bold))
                        .tracking(0.8)
                        .foregroundStyle(.secondary)
                    liveCameraStyleBar
                }
            } else {
                HStack {
                    Text("AUDIO")
                        .font(.system(size: 10, weight: .bold))
                        .tracking(0.8)
                        .foregroundStyle(.secondary)
                    Spacer()
                    rideAudioMenu
                }
            }

            Divider().overlay(Color.white.opacity(0.12))

            // Spotify DJ Section (hidden from main ride HUD until summoned here!)
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Label("SPOTIFY DJ", systemImage: "music.note")
                        .font(.system(size: 10, weight: .bold))
                        .tracking(0.8)
                        .foregroundStyle(Color(red: 0.11, green: 0.73, blue: 0.33))
                    Spacer()
                    Button {
                        showQuickControlsDrawer = false
                        store.showSpotifySheet = true
                    } label: {
                        Text("Playlists & Albums")
                            .font(.caption2.bold())
                            .foregroundStyle(.cyan)
                    }
                    .buttonStyle(.plain)
                }

                if store.spotifyService.isConnected || store.spotifyService.playback.hasTrack {
                    SpotifyRideMiniBar(spotify: store.spotifyService) {
                        showQuickControlsDrawer = false
                        store.showSpotifySheet = true
                    }
                } else {
                    Button {
                        showQuickControlsDrawer = false
                        store.showSpotifySheet = true
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "music.note.list")
                                .foregroundStyle(Color(red: 0.11, green: 0.73, blue: 0.33))
                            Text("Open Spotify DJ & Curated Playlists")
                                .font(.caption.bold())
                                .foregroundStyle(.white)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(14)
        .frame(maxWidth: 520)
        .background(Color(red: 0.06, green: 0.09, blue: 0.16).opacity(0.95), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Color.cyan.opacity(0.35), lineWidth: 1.2))
        .shadow(color: .black.opacity(0.45), radius: 18, y: 8)
    }

    private var virtualWorldCameraStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(VirtualCameraMode.allCases) { mode in
                    let isSelected = (virtualCameraMode == mode)
                    Button {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                            virtualCameraMode = mode
                        }
                    } label: {
                        Label(mode.rawValue, systemImage: mode.icon)
                            .font(.caption.weight(.bold))
                            .lineLimit(1)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(
                                isSelected ? AnyShapeStyle(Color.cyan.opacity(0.95)) : AnyShapeStyle(Color.white.opacity(0.10)),
                                in: Capsule()
                            )
                            .foregroundStyle(isSelected ? .black : .white)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var virtualWorldOptionsStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                Menu {
                    ForEach(VirtualLightingMode.allCases) { light in
                        Button {
                            virtualLightingMode = light
                        } label: {
                            Label(light.rawValue, systemImage: light.icon)
                        }
                    }
                } label: {
                    Label(virtualLightingMode.rawValue, systemImage: virtualLightingMode.icon)
                        .font(.caption.weight(.bold))
                        .lineLimit(1)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(Color.white.opacity(0.10), in: Capsule())
                        .foregroundStyle(.yellow)
                }

                Button {
                    store.settings.showVirtualPacers.toggle()
                } label: {
                    Label("Pacers", systemImage: "person.2.fill")
                        .font(.caption.weight(.bold))
                        .lineLimit(1)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(
                            store.settings.showVirtualPacers
                                ? AnyShapeStyle(Color.green.opacity(0.28))
                                : AnyShapeStyle(Color.white.opacity(0.10)),
                            in: Capsule()
                        )
                        .foregroundStyle(store.settings.showVirtualPacers ? .green : .secondary)
                }
                .buttonStyle(.plain)

                rideAudioMenu

                if engine.activeRoute.isRealWorldGPX {
                    if osmScenery.isLoading {
                        HStack(spacing: 4) {
                            ProgressView()
                                .controlSize(.mini)
                            Text("OSM 3D")
                                .font(.caption2.weight(.bold))
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(Color.white.opacity(0.10), in: Capsule())
                        .foregroundStyle(.cyan)
                    } else if let s = osmScenery.activeScenery, s.routeID == engine.activeRoute.id, s.isLiveOSM {
                        Label("OSM \(s.buildings.count)B·\(s.lakes.count)L", systemImage: "building.2.fill")
                            .font(.caption2.weight(.bold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(Color.cyan.opacity(0.22), in: Capsule())
                            .foregroundStyle(.cyan)
                    }
                }
            }
        }
    }

    private var rideAudioMenu: some View {
        let anyAudioOn = store.settings.spokenTextCuesEnabled || store.settings.rideAudioCuesEnabled || store.settings.rideAmbientAudioEnabled
        return Menu {
            Toggle("Speak Text Cues", isOn: $store.settings.spokenTextCuesEnabled)
            if store.settings.spokenTextCuesEnabled {
                Picker("Coach Voice", selection: $store.settings.coachVoiceStyle) {
                    ForEach(CoachVoiceStyle.allCases) { voice in
                        Text(voice.shortName).tag(voice)
                    }
                }
            }
            Toggle("3-2-1-GO & Shift Chimes", isOn: $store.settings.rideAudioCuesEnabled)
            Toggle("Ambient Wind", isOn: $store.settings.rideAmbientAudioEnabled)
        } label: {
            HStack(spacing: 4) {
                Image(systemName: anyAudioOn ? "speaker.wave.2.fill" : "speaker.slash.fill")
                    .font(.caption.weight(.bold))
                Text(store.settings.spokenTextCuesEnabled ? store.settings.coachVoiceStyle.shortName : "Audio")
                    .font(.caption.weight(.bold))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(Color.white.opacity(0.10), in: Capsule())
            .foregroundStyle(anyAudioOn ? .cyan : .secondary)
        }
        .accessibilityLabel("Ride Audio Settings")
    }

    private func interruptedRideRecoveryBanner(_ cp: RideRecoveryCheckpoint) -> some View {
        let mins = Int(cp.elapsedSeconds) / 60
        let secs = Int(cp.elapsedSeconds) % 60
        let distText = String(format: "%.2f %@", units.formatDistance(meters: cp.distanceMeters), units.distanceSymbol)
        return HStack(spacing: 10) {
            Image(systemName: "arrow.counterclockwise.circle.fill")
                .font(.title3)
                .foregroundStyle(.yellow)
            VStack(alignment: .leading, spacing: 2) {
                Text("Resume Interrupted Ride")
                    .font(.caption.bold())
                    .foregroundStyle(.white)
                Text("\(cp.workout?.title ?? cp.route.name) • \(String(format: "%d:%02d", mins, secs)) • \(distText)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            Button("Discard") {
                engine.discardRecoverableCheckpoint()
            }
            .font(.caption2.weight(.semibold))
            .buttonStyle(.bordered)
            Button("Resume") {
                engine.resumeFromCheckpoint()
            }
            .font(.caption2.bold())
            .buttonStyle(.borderedProminent)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(Color(red: 0.08, green: 0.11, blue: 0.18).opacity(0.94), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color.yellow.opacity(0.45), lineWidth: 1.2))
    }

    private func upcomingGateBadge(_ gate: UpcomingIntervalGate) -> some View {
        HStack(spacing: 6) {
            Image(systemName: gate.isFinishGate ? "flag.checkered" : "door.left.hand.open")
                .font(.caption.bold())
                .foregroundStyle(.cyan)
            Text(gate.isFinishGate ? "FINISH GATE" : "NEXT: \(gate.nextStepName)")
                .font(.caption.bold())
                .lineLimit(1)
            Text("\(max(1, Int(ceil(gate.secondsRemaining))))s")
                .font(.caption.bold().monospacedDigit())
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Color.cyan.opacity(0.25), in: Capsule())
                .foregroundStyle(.cyan)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(Color(red: 0.05, green: 0.08, blue: 0.14).opacity(0.88), in: Capsule())
        .overlay(Capsule().stroke(Color.cyan.opacity(0.55), lineWidth: 1.2))
    }

    private var compactMiniHUDStrip: some View {
        HStack(spacing: 10) {
            // Power + Target
            VStack(alignment: .leading, spacing: 1) {
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text("\(displayedWatts)")
                        .font(.system(size: 26, weight: .black, design: .rounded).monospacedDigit())
                        .foregroundStyle(TriTheme.zoneColor(currentZone))
                    Text("W")
                        .font(.caption2.bold())
                        .foregroundStyle(.secondary)
                }
                if let target = engine.telemetry.targetPowerWatts {
                    Text("TGT \(target)W")
                        .font(.system(size: 10, weight: .bold).monospacedDigit())
                        .foregroundStyle(.yellow)
                } else {
                    Text("GEAR \(engine.virtualGear)/\(store.settings.virtualShifting.totalGears)")
                        .font(.system(size: 10, weight: .bold).monospacedDigit())
                        .foregroundStyle(.cyan)
                }
            }

            Divider().frame(height: 28)

            // HR & Cadence
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Image(systemName: "heart.fill")
                        .font(.system(size: 9))
                        .foregroundStyle(.red)
                    Text(engine.telemetry.chestHeartRateBPM.map { "\($0)" } ?? "--")
                        .font(.caption.bold().monospacedDigit())
                }
                HStack(spacing: 4) {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(.system(size: 9))
                        .foregroundStyle(.cyan)
                    Text("\(Int(engine.telemetry.cadenceRPM.rounded())) rpm")
                        .font(.caption2.weight(.semibold).monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }

            Spacer(minLength: 4)

            // Elapsed time
            Text(formatRideElapsed(engine.telemetry.elapsedSeconds))
                .font(.caption.bold().monospacedDigit())
                .foregroundStyle(.white)

            // Compact Pause / Finish / Expand controls
            Button {
                engine.togglePause()
            } label: {
                Image(systemName: engine.isPaused ? "play.fill" : "pause.fill")
                    .font(.caption.bold())
                    .frame(width: 32, height: 32)
                    .background(Color.white.opacity(0.14), in: Circle())
            }
            .buttonStyle(.plain)

            Button {
                if let record = engine.finishRide() {
                    store.pendingSummaryRide = record
                }
            } label: {
                Image(systemName: "stop.fill")
                    .font(.caption.bold())
                    .foregroundStyle(.red)
                    .frame(width: 32, height: 32)
                    .background(Color.red.opacity(0.18), in: Circle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Color(red: 0.05, green: 0.08, blue: 0.14).opacity(0.90), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(TriTheme.zoneColor(currentZone).opacity(0.45), lineWidth: 1.2))
    }

    private func formatRideElapsed(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds))
        let h = total / 3600
        let m = (total % 3600) / 60
        let s = total % 60
        if h > 0 {
            return String(format: "%d:%02d:%02d", h, m, s)
        }
        return String(format: "%02d:%02d", m, s)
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
                        .lineLimit(1)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            isSelected ? AnyShapeStyle(Color.cyan.opacity(0.92)) : AnyShapeStyle(.ultraThinMaterial),
                            in: Capsule()
                        )
                        .foregroundStyle(isSelected ? .black : .primary)
                }
                .buttonStyle(.plain)
            }
            Spacer()
            rideAudioMenu
        }
    }

    /// Displays on-screen GPX waypoint/landmark cues OR structured workout coach prompts cleanly near the top.
    @ViewBuilder
    private var activeCueBanner: some View {
        if let coachCue = engine.activeCoachCue, !coachCue.isEmpty {
            HStack(spacing: 8) {
                Image(systemName: "megaphone.fill")
                    .font(.caption.bold())
                    .foregroundStyle(.yellow)
                Text(coachCue)
                    .font(.caption.weight(.semibold))
                    .lineLimit(2)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color.yellow.opacity(0.4), lineWidth: 1))
            .transition(.move(edge: .top).combined(with: .opacity))
        } else if let routeCue = engine.activeRouteCue {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "signpost.right.fill")
                    .font(.caption.bold())
                    .foregroundStyle(.cyan)
                    .padding(.top, 2)
                VStack(alignment: .leading, spacing: 2) {
                    Text(routeCue.title)
                        .font(.caption.bold())
                        .foregroundStyle(.cyan)
                    if !routeCue.message.isEmpty {
                        Text(routeCue.message)
                            .font(.caption2)
                            .foregroundStyle(.primary)
                            .lineLimit(2)
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color.cyan.opacity(0.4), lineWidth: 1))
            .transition(.move(edge: .top).combined(with: .opacity))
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

    // MARK: - Rich Pre-Ride Data HUD View (Fixes Blank Screen Before Starting!)

    private var dataHUDPreRideView: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                // Sensor & Trainer Readiness Strip
                TriGlassCard(accent: TriTheme.electricCyan) {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Label("Trainer & Sensors", systemImage: "antenna.radiowaves.left.and.right")
                                .font(.subheadline.bold())
                            Spacer()
                            Button("Configure") { showSensorSheet = true }
                                .font(.caption.bold())
                                .foregroundStyle(TriTheme.electricCyan)
                                .buttonStyle(.plain)
                        }

                        HStack(spacing: 8) {
                            sensorBadge(
                                title: "Trainer",
                                value: sensors.useSimulator
                                    ? "Simulator"
                                    : (sensors.trainerState == .connected
                                       ? "KICKR"
                                       : ((BuildSimulationPolicy.isSimulationAllowedInThisBuild && store.settings.allowSimulatedTrainer) ? "Auto-Sim" : "Not Paired")),
                                ok: sensors.useSimulator || sensors.trainerState == .connected
                            )
                            sensorBadge(
                                title: "Heart Rate",
                                value: sensors.heartRateState == .connected ? "Polar H10" : (sensors.useSimulator ? "Sim H10" : "Ready"),
                                ok: sensors.heartRateState == .connected || sensors.useSimulator
                            )
                            sensorBadge(
                                title: "FTP",
                                value: "\(store.settings.ftpWatts) W",
                                ok: true
                            )
                        }
                    }
                }

                // Active Workout Plan OR Route Preview Card
                if let workout = engine.activeWorkout {
                    TriGlassCard(accent: TriTheme.coralOrange) {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("STRUCTURED WORKOUT")
                                        .font(.caption2.bold())
                                        .tracking(1.0)
                                        .foregroundStyle(TriTheme.coralOrange)
                                    Text(workout.title)
                                        .font(.headline)
                                }
                                Spacer()
                                Button("Full Plan") { showWorkoutPlanSheet = true }
                                    .font(.caption.bold())
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(TriTheme.coralOrange.opacity(0.2), in: Capsule())
                                    .foregroundStyle(TriTheme.coralOrange)
                                    .buttonStyle(.plain)
                            }

                            WorkoutIntervalProfileBar(workout: workout, ftpWatts: store.settings.ftpWatts, height: 64)

                            HStack(spacing: 14) {
                                Label("\(Int(workout.totalDurationSeconds / 60)) min", systemImage: "clock")
                                Label(String(format: "%.0f TSS", workout.estimatedTSS(ftpWatts: store.settings.ftpWatts)), systemImage: "flame")
                                Label("\(workout.steps.count) steps", systemImage: "list.bullet")
                                Spacer()
                                Button("Workouts") { showWorkoutLibrarySheet = true }
                                    .font(.caption.bold())
                                    .foregroundStyle(TriTheme.electricCyan)
                                    .buttonStyle(.plain)
                            }
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        }
                    }
                } else {
                    TriGlassCard {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("SELECTED COURSE")
                                        .font(.caption2.bold())
                                        .tracking(1.0)
                                        .foregroundStyle(TriTheme.electricCyan)
                                    Text(engine.activeRoute.name)
                                        .font(.headline)
                                }
                                Spacer()
                                Button("Routes & GPX") { showRouteLibrarySheet = true }
                                    .font(.caption.bold())
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(TriTheme.electricCyan.opacity(0.2), in: Capsule())
                                    .foregroundStyle(TriTheme.electricCyan)
                                    .buttonStyle(.plain)
                            }

                            if engine.activeRoute.points.count >= 2 {
                                Chart(engine.activeRoute.points, id: \.distanceMeters) { pt in
                                    AreaMark(
                                        x: .value("Dist", units.formatDistance(meters: pt.distanceMeters)),
                                        y: .value("Elev", units.formatElevation(meters: pt.elevationMeters))
                                    )
                                    .foregroundStyle(LinearGradient(colors: [TriTheme.electricCyan.opacity(0.45), .clear], startPoint: .top, endPoint: .bottom))
                                    LineMark(
                                        x: .value("Dist", units.formatDistance(meters: pt.distanceMeters)),
                                        y: .value("Elev", units.formatElevation(meters: pt.elevationMeters))
                                    )
                                    .foregroundStyle(TriTheme.electricCyan)
                                }
                                .chartXAxis(.hidden)
                                .chartYAxis(.hidden)
                                .frame(height: 62)
                            }

                            HStack(spacing: 12) {
                                Label(String(format: "%.1f %@", units.formatDistance(meters: engine.activeRoute.totalDistanceMeters), units.distanceSymbol), systemImage: "road.lanes")
                                Label(String(format: "+%.0f %@", units.formatElevation(meters: engine.activeRoute.totalElevationGainMeters), units.elevationSymbol), systemImage: "mountain.2")
                                if !engine.activeRoute.cues.isEmpty {
                                    Label("\(engine.activeRoute.cues.count) cues", systemImage: "signpost.right.fill")
                                }
                                Spacer()
                                Button("Workouts") { showWorkoutLibrarySheet = true }
                                    .font(.caption.bold())
                                    .foregroundStyle(TriTheme.coralOrange)
                                    .buttonStyle(.plain)
                            }
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        }
                    }
                }

                // FTP Power Zones Reference Card
                TriGlassCard {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("YOUR POWER ZONES (FTP \(store.settings.ftpWatts)W)")
                            .font(.caption2.bold())
                            .tracking(1.0)
                            .foregroundStyle(.secondary)

                        let ftp = max(50, store.settings.ftpWatts)
                        let ranges: [(PowerZone, String)] = [
                            (.recovery, "< \(Int(Double(ftp) * 0.55))W"),
                            (.endurance, "\(Int(Double(ftp) * 0.56))–\(Int(Double(ftp) * 0.75))W"),
                            (.tempo, "\(Int(Double(ftp) * 0.76))–\(Int(Double(ftp) * 0.90))W"),
                            (.threshold, "\(Int(Double(ftp) * 0.91))–\(Int(Double(ftp) * 1.05))W"),
                            (.vo2Max, "\(Int(Double(ftp) * 1.06))–\(Int(Double(ftp) * 1.20))W"),
                            (.anaerobic, "> \(Int(Double(ftp) * 1.20))W")
                        ]
                        let cols = [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)]
                        LazyVGrid(columns: cols, spacing: 8) {
                            ForEach(ranges, id: \.0.rawValue) { zone, text in
                                HStack(spacing: 6) {
                                    Circle().fill(zoneColor(zone)).frame(width: 8, height: 8)
                                    Text(zone.shortCode).font(.caption.bold()).foregroundStyle(zoneColor(zone))
                                    Spacer()
                                    Text(text).font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 8))
                            }
                        }
                    }
                }

                // Primary Start Actions
                readyActionButtons
            }
            .padding(.bottom, 12)
        }
    }

    private func sensorBadge(title: String, value: String, ok: Bool) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title.uppercased())
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(.secondary)
            Text(value)
                .font(.caption.bold())
                .foregroundStyle(ok ? .white : .secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
    }

    // MARK: - Ready Card (Virtual & Live World Before Starting Ride)

    private var readyToRideCard: some View {
        VStack(spacing: 12) {
            VStack(spacing: 4) {
                Text(engine.activeWorkout?.title ?? engine.activeRoute.name)
                    .font(.headline.bold())
                    .multilineTextAlignment(.center)
                    .lineLimit(2)

                Text(engine.activeWorkout != nil
                     ? "Structured ERG • \(Int((engine.activeWorkout?.totalDurationSeconds ?? 0) / 60)) min • \(engine.activeRoute.name)"
                     : "\(String(format: "%.1f", units.formatDistance(meters: engine.activeRoute.totalDistanceMeters))) \(units.distanceSymbol) • +\(String(format: "%.0f", units.formatElevation(meters: engine.activeRoute.totalElevationGainMeters))) \(units.elevationSymbol)\(engine.activeRoute.cues.isEmpty ? "" : " • \(engine.activeRoute.cues.count) cues")")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            // Merged Workouts & Routes quick selector bar right inside Ride tab
            HStack(spacing: 8) {
                Button {
                    showRouteLibrarySheet = true
                } label: {
                    Label("Routes & GPX", systemImage: "map.fill")
                        .font(.caption.bold())
                        .lineLimit(1)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .foregroundStyle(.cyan)
                }
                .buttonStyle(.plain)

                Button {
                    showWorkoutLibrarySheet = true
                } label: {
                    Label("Workouts & Upload", systemImage: "bolt.heart.fill")
                        .font(.caption.bold())
                        .lineLimit(1)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .foregroundStyle(TriTheme.coralOrange)
                }
                .buttonStyle(.plain)
            }

            // Inline Structured Workout Plan Preview right before starting!
            if let workout = engine.activeWorkout {
                VStack(spacing: 6) {
                    WorkoutIntervalProfileBar(workout: workout, ftpWatts: store.settings.ftpWatts, height: 42)
                    HStack {
                        Button {
                            showWorkoutPlanSheet = true
                        } label: {
                            Label("View \(workout.steps.count)-Step Plan", systemImage: "list.bullet.rectangle")
                                .font(.caption.bold())
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(.cyan)

                        Spacer()

                        Button("Change") {
                            showWorkoutLibrarySheet = true
                        }
                        .font(.caption.bold())
                        .buttonStyle(.plain)
                        .foregroundStyle(.secondary)
                    }
                }
                .padding(10)
                .background(Color.black.opacity(0.25), in: RoundedRectangle(cornerRadius: 12))
            }

            readyActionButtons
        }
        .padding(16)
        .frame(maxWidth: 500)
        .background(Color(red: 0.05, green: 0.08, blue: 0.14).opacity(0.86), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Color.white.opacity(0.14), lineWidth: 1))
    }

    private var readyActionButtons: some View {
        HStack(spacing: 10) {
            Button {
                engine.startRide(
                    workout: engine.activeWorkout,
                    route: engine.activeRoute,
                    mode: engine.activeWorkout != nil ? .erg : .freeRide,
                    world: engine.worldMode
                )
            } label: {
                Label("Start Ride", systemImage: "play.fill")
                    .font(.subheadline.bold())
                    .lineLimit(1)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(TriTheme.brandGradient, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .foregroundStyle(.white)
            }
            .buttonStyle(.plain)

            Button {
                quickERGInput = "\(engine.manualERGTargetWatts)"
                showQuickERGAlert = true
            } label: {
                Label("ERG \(engine.manualERGTargetWatts)W", systemImage: "bolt.fill")
                    .font(.subheadline.bold())
                    .lineLimit(1)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .background(Color.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .foregroundStyle(.white)
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - Condensed Low-Profile Live Dashboard (~45% Shorter, Keeps All Telemetry Clear of the Cyclist!)

    private var condensedLiveDashboard: some View {
        VStack(spacing: 6) {
            // Subtle grabber bar: swipe up, tap, or hold to reveal Camera & Spotify controls
            HStack(spacing: 6) {
                Capsule()
                    .fill(Color.white.opacity(0.28))
                    .frame(width: 34, height: 3.5)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 2)
            .contentShape(Rectangle())
            .onTapGesture {
                toggleQuickControlsDrawer()
            }

            // Row 1: Primary Power (+ Zone & Target/Delta bar) + Dual Heart Rate (H10 vs Watch)
            HStack(alignment: .center, spacing: 10) {
                // Power block
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text("\(displayedWatts)")
                            .font(.system(size: 28, weight: .black, design: .rounded).monospacedDigit())
                            .foregroundStyle(zoneColor(currentZone))
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                        Text("W")
                            .font(.caption.bold())
                            .foregroundStyle(.secondary)
                        Text(currentZone.shortCode)
                            .font(.system(size: 9, weight: .heavy))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(zoneColor(currentZone).opacity(0.24), in: Capsule())
                            .foregroundStyle(zoneColor(currentZone))
                        Spacer(minLength: 2)
                    }

                    if let target = engine.telemetry.targetPowerWatts, engine.controlMode == .erg {
                        let delta = displayedWatts - target
                        let isOnTarget = abs(delta) <= 5
                        let deltaColor: Color = isOnTarget
                            ? TriTheme.runEmerald
                            : (delta > 0 ? TriTheme.coralOrange : TriTheme.electricCyan)

                        HStack(spacing: 4) {
                            Text(engine.isERGRecoveryGuardActive ? "GRD \(target)W" : "TGT \(target)W")
                                .font(.system(size: 10, weight: .bold).monospacedDigit())
                                .foregroundStyle(engine.isERGRecoveryGuardActive ? .yellow : .white.opacity(0.88))
                                .lineLimit(1)
                            Text(isOnTarget ? "ON" : (delta > 0 ? "+\(delta)W" : "\(delta)W"))
                                .font(.system(size: 9, weight: .heavy, design: .rounded).monospacedDigit())
                                .padding(.horizontal, 4)
                                .padding(.vertical, 1)
                                .background(deltaColor.opacity(0.24), in: Capsule())
                                .foregroundStyle(deltaColor)
                                .lineLimit(1)
                            Spacer(minLength: 0)
                        }
                        powerTargetAccuracyBar(actualWatts: displayedWatts, targetWatts: target)
                    } else {
                        Text("Free Ride • G\(engine.virtualGear)/\(store.settings.virtualShifting.totalGears)")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(.orange)
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Rectangle()
                    .fill(Color.white.opacity(0.12))
                    .frame(width: 1, height: 42)

                // Heart Rate block
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Image(systemName: "heart.fill")
                            .font(.caption2)
                            .foregroundStyle(.red)
                        Text(engine.telemetry.chestHeartRateBPM.map(String.init) ?? "--")
                            .font(.system(size: 28, weight: .black, design: .rounded).monospacedDigit())
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                        Text("bpm")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.secondary)
                        Spacer(minLength: 0)
                    }

                    HStack(spacing: 4) {
                        Text("H10")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.secondary)
                        if let watchHR = engine.telemetry.watchHeartRateBPM {
                            Text("• W \(watchHR)")
                                .font(.system(size: 10, weight: .bold).monospacedDigit())
                                .foregroundStyle(.pink)
                                .lineLimit(1)
                        }
                        if let delta = engine.telemetry.watchVsChestHeartRateDelta {
                            Text(delta >= 0 ? "+\(delta)" : "\(delta)")
                                .font(.system(size: 9, weight: .heavy).monospacedDigit())
                                .padding(.horizontal, 4)
                                .padding(.vertical, 1)
                                .background(abs(delta) <= 3 ? Color.green.opacity(0.24) : Color.orange.opacity(0.24), in: Capsule())
                                .foregroundStyle(abs(delta) <= 3 ? .green : .orange)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 0)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            Divider().overlay(Color.white.opacity(0.10))

            // Row 2: Inline 5-metric strip (CAD, SPEED, DIST, GRADE, TIME)
            HStack(spacing: 0) {
                condensedInlineStat(title: "CAD", value: "\(Int(engine.telemetry.cadenceRPM.rounded()))", unit: "rpm")
                condensedInlineStat(
                    title: "SPD",
                    value: String(format: "%.1f", units.formatSpeed(metersPerSecond: engine.telemetry.speedMetersPerSecond)),
                    unit: units.speedSymbol
                )
                condensedInlineStat(
                    title: "DIST",
                    value: String(format: "%.2f", units.formatDistance(meters: engine.telemetry.distanceMeters)),
                    unit: units.distanceSymbol
                )
                condensedInlineStat(
                    title: "GRD",
                    value: String(format: "%+.1f%%", engine.telemetry.currentGradePercent),
                    unit: ""
                )
                condensedInlineStat(title: "TIME", value: formatClock(engine.telemetry.elapsedSeconds), unit: "")
            }

            // Row 3: Slim 32pt dual-series live Power & HR sparkline (with yellow ERG target line)
            Chart {
                if let target = engine.telemetry.targetPowerWatts, engine.controlMode == .erg {
                    RuleMark(y: .value("Target", target))
                        .foregroundStyle(Color.yellow.opacity(0.82))
                        .lineStyle(StrokeStyle(lineWidth: 1.2, dash: [4, 3]))
                }

                ForEach(engine.recentSamples, id: \.elapsedSeconds) { sample in
                    AreaMark(
                        x: .value("Time", sample.elapsedSeconds),
                        y: .value("Watts", sample.powerWatts)
                    )
                    .foregroundStyle(LinearGradient(colors: [.cyan.opacity(0.32), .clear], startPoint: .top, endPoint: .bottom))

                    LineMark(
                        x: .value("Time", sample.elapsedSeconds),
                        y: .value("Watts", sample.powerWatts),
                        series: .value("Metric", "Power")
                    )
                    .foregroundStyle(.cyan)
                    .lineStyle(StrokeStyle(lineWidth: 1.8))

                    if let hr = sample.chestHeartRateBPM {
                        LineMark(
                            x: .value("Time", sample.elapsedSeconds),
                            y: .value("HR", hr),
                            series: .value("Metric", "HR")
                        )
                        .foregroundStyle(.red)
                        .lineStyle(StrokeStyle(lineWidth: 1.4))
                    }
                }
            }
            .chartXScale(domain: liveChartXDomain)
            .chartXAxis(.hidden)
            .chartYAxis(.hidden)
            .frame(height: 30)

            // Row 4: Single-row ERG/Free toggle + ±5W / Virtual Shift + Pause + Stop
            HStack(spacing: 6) {
                Button {
                    let next: TrainerControlMode = (engine.controlMode == .erg) ? .freeRide : .erg
                    engine.setControlMode(next)
                } label: {
                    Text(engine.controlMode == .erg ? "ERG" : "FREE")
                        .font(.system(size: 11, weight: .black))
                        .lineLimit(1)
                        .padding(.horizontal, 10)
                        .frame(height: 34)
                        .background(
                            engine.controlMode == .erg ? Color.cyan.opacity(0.24) : Color.orange.opacity(0.24),
                            in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(engine.controlMode == .erg ? Color.cyan.opacity(0.55) : Color.orange.opacity(0.55), lineWidth: 1)
                        )
                        .foregroundStyle(engine.controlMode == .erg ? .cyan : .orange)
                }
                .buttonStyle(.plain)

                if engine.controlMode == .erg {
                    condensedControlButton(title: "5W", systemImage: "minus") {
                        engine.adjustTargetPower(deltaWatts: -5)
                    }
                    .keyboardShortcut(.downArrow, modifiers: [])

                    condensedControlButton(title: "5W", systemImage: "plus") {
                        engine.adjustTargetPower(deltaWatts: 5)
                    }
                    .keyboardShortcut(.upArrow, modifiers: [])
                } else {
                    condensedControlButton(title: "Down", systemImage: "chevron.down") {
                        engine.shiftGear(delta: -1)
                    }
                    .keyboardShortcut("[", modifiers: [])

                    Text("G\(engine.virtualGear)")
                        .font(.caption.bold().monospacedDigit())
                        .lineLimit(1)
                        .frame(minWidth: 30)

                    condensedControlButton(title: "Up", systemImage: "chevron.up") {
                        engine.shiftGear(delta: 1)
                    }
                    .keyboardShortcut("]", modifiers: [])
                }

                Button {
                    engine.togglePause()
                } label: {
                    Image(systemName: engine.isPaused ? "play.fill" : "pause.fill")
                        .font(.caption.bold())
                        .frame(width: 40, height: 34)
                        .background(engine.isPaused ? Color.green : Color.orange, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .foregroundStyle(.white)
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.space, modifiers: [])

                Button {
                    if let completed = engine.finishRide() {
                        store.pendingSummaryRide = completed
                    }
                } label: {
                    Image(systemName: "stop.fill")
                        .font(.caption.bold())
                        .frame(width: 40, height: 34)
                        .background(Color.red, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .foregroundStyle(.white)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 8)
        .background(Color(red: 0.05, green: 0.08, blue: 0.14).opacity(0.84), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Color.white.opacity(0.12), lineWidth: 1))
        .simultaneousGesture(
            DragGesture(minimumDistance: 28)
                .onEnded { value in
                    if value.translation.height < -28 && abs(value.translation.width) < 60 {
                        toggleQuickControlsDrawer()
                    }
                }
        )
    }

    private func condensedInlineStat(title: String, value: String, unit: String) -> some View {
        VStack(spacing: 0.5) {
            Text(title)
                .font(.system(size: 8, weight: .bold))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            HStack(alignment: .firstTextBaseline, spacing: 1) {
                Text(value)
                    .font(.system(size: 12, weight: .bold).monospacedDigit())
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                if !unit.isEmpty {
                    Text(unit)
                        .font(.system(size: 8))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func condensedControlButton(title: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 3) {
                Image(systemName: systemImage)
                    .font(.system(size: 10, weight: .bold))
                Text(title)
                    .font(.system(size: 11, weight: .bold))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 34)
            .background(Color.white.opacity(0.13), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .foregroundStyle(.white)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Data HUD Mode Full Telemetry Grid

    private var liveMetricsGrid: some View {
        VStack(spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                // Primary Power Card with live Power Target proximity meter
                VStack(alignment: .leading, spacing: 3) {
                    HStack {
                        Text("POWER")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(currentZone.shortCode)
                            .font(.caption2.bold())
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(zoneColor(currentZone).opacity(0.25), in: Capsule())
                            .foregroundStyle(zoneColor(currentZone))
                    }

                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                        Text("\(displayedWatts)")
                            .font(.system(size: 36, weight: .heavy, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(zoneColor(currentZone))
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                        Text("W")
                            .font(.subheadline.bold())
                            .foregroundStyle(.secondary)
                    }

                    if let target = engine.telemetry.targetPowerWatts, engine.controlMode == .erg {
                        let delta = displayedWatts - target
                        let isOnTarget = abs(delta) <= 5
                        let deltaColor: Color = isOnTarget
                            ? TriTheme.runEmerald
                            : (delta > 0 ? TriTheme.coralOrange : TriTheme.electricCyan)

                        HStack(spacing: 4) {
                            Image(systemName: engine.isERGRecoveryGuardActive ? "exclamationmark.triangle.fill" : "target")
                                .font(.caption2)
                                .foregroundStyle(engine.isERGRecoveryGuardActive ? .yellow : .cyan)
                            Text(engine.isERGRecoveryGuardActive ? "Guard \(target)W" : "Target \(target)W")
                                .font(.caption2.bold().monospacedDigit())
                                .foregroundStyle(engine.isERGRecoveryGuardActive ? .yellow : .white)
                                .lineLimit(1)
                            Spacer(minLength: 2)
                            Text(isOnTarget ? "ON" : (delta > 0 ? "+\(delta)W" : "\(delta)W"))
                                .font(.system(size: 9, weight: .heavy, design: .rounded).monospacedDigit())
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1.5)
                                .background(deltaColor.opacity(0.24), in: Capsule())
                                .foregroundStyle(deltaColor)
                                .lineLimit(1)
                        }

                        powerTargetAccuracyBar(actualWatts: displayedWatts, targetWatts: target)
                    } else {
                        Text("Free Ride • G\(engine.virtualGear)/\(store.settings.virtualShifting.totalGears)")
                            .font(.caption2.bold())
                            .foregroundStyle(.orange)
                            .lineLimit(1)
                    }
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(red: 0.05, green: 0.08, blue: 0.14).opacity(0.84), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color.white.opacity(0.12), lineWidth: 1))

                // Dual Heart Rate Comparison Card (Polar H10 Chest vs Apple Watch Wrist)
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Label("HR", systemImage: "heart.fill")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(.red)
                        Spacer()
                        if let delta = engine.telemetry.watchVsChestHeartRateDelta {
                            Text("Watch \(delta >= 0 ? "+\(delta)" : "\(delta)")")
                                .font(.system(size: 10, weight: .bold))
                                .lineLimit(1)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(abs(delta) <= 3 ? Color.green.opacity(0.25) : Color.orange.opacity(0.25), in: Capsule())
                                .foregroundStyle(abs(delta) <= 3 ? .green : .orange)
                        }
                    }

                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                        Text(engine.telemetry.chestHeartRateBPM.map(String.init) ?? "--")
                            .font(.system(size: 38, weight: .heavy, design: .rounded))
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                        Text("bpm")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    HStack(spacing: 6) {
                        Text("H10")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        if let watchHR = engine.telemetry.watchHeartRateBPM {
                            Text("• Watch \(watchHR)")
                                .font(.caption2.bold())
                                .foregroundStyle(.pink)
                                .lineLimit(1)
                        }
                    }
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(red: 0.05, green: 0.08, blue: 0.14).opacity(0.84), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color.white.opacity(0.12), lineWidth: 1))
            }

            // Secondary Telemetry Row
            HStack(spacing: 6) {
                metricPill(title: "CAD", value: "\(Int(engine.telemetry.cadenceRPM.rounded()))", unit: "rpm")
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
        VStack(spacing: 1) {
            Text(title)
                .font(.system(size: 8, weight: .bold))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            HStack(alignment: .firstTextBaseline, spacing: 1) {
                Text(value)
                    .font(.caption.bold().monospacedDigit())
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                if !unit.isEmpty {
                    Text(unit)
                        .font(.system(size: 8))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .padding(.horizontal, 2)
        .background(Color(red: 0.05, green: 0.08, blue: 0.14).opacity(0.84), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Color.white.opacity(0.10), lineWidth: 0.8))
    }

    private func powerTargetAccuracyBar(actualWatts: Int, targetWatts: Int) -> some View {
        let range: Double = max(25.0, Double(targetWatts) * 0.25)
        let delta = Double(actualWatts - targetWatts)
        let normalized = max(0.0, min(1.0, (delta + range) / (2.0 * range)))
        let isOnTarget = abs(actualWatts - targetWatts) <= 5
        let dotColor: Color = isOnTarget
            ? TriTheme.runEmerald
            : (delta > 0 ? TriTheme.coralOrange : TriTheme.electricCyan)

        return GeometryReader { geo in
            let w = geo.size.width
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.white.opacity(0.12))
                    .frame(height: 5)

                // Green sweet-spot zone centered around Target (±5W)
                Capsule()
                    .fill(TriTheme.runEmerald.opacity(0.38))
                    .frame(width: max(12, w * 0.20), height: 5)
                    .offset(x: (w - max(12, w * 0.20)) / 2.0)

                // Center target tick mark
                Rectangle()
                    .fill(Color.white.opacity(0.85))
                    .frame(width: 2, height: 9)
                    .offset(x: w / 2.0 - 1)

                // Live actual power indicator dot
                Circle()
                    .fill(dotColor)
                    .frame(width: 9, height: 9)
                    .overlay(Circle().stroke(.white, lineWidth: 1.2))
                    .shadow(color: dotColor.opacity(0.75), radius: 3)
                    .offset(x: max(0, min(w - 9, w * normalized - 4.5)))
                    .animation(.easeOut(duration: 0.25), value: normalized)
            }
        }
        .frame(height: 10)
        .padding(.top, 2)
    }

    // MARK: - Smooth Dual-Series Live Telemetry Chart (With Live Target Power Line!)

    private var liveChartXDomain: ClosedRange<TimeInterval> {
        let minT = engine.recentSamples.first?.elapsedSeconds ?? 0
        let maxT = max(minT + 1.0, engine.recentSamples.last?.elapsedSeconds ?? 1.0)
        return minT...maxT
    }

    private var compactChartStrip: some View {
        Chart {
            if let target = engine.telemetry.targetPowerWatts, engine.controlMode == .erg {
                RuleMark(y: .value("Target", target))
                    .foregroundStyle(Color.yellow.opacity(0.82))
                    .lineStyle(StrokeStyle(lineWidth: 1.4, dash: [5, 4]))
            }

            ForEach(engine.recentSamples, id: \.elapsedSeconds) { sample in
                AreaMark(
                    x: .value("Time", sample.elapsedSeconds),
                    y: .value("Watts", sample.powerWatts)
                )
                .foregroundStyle(LinearGradient(colors: [.cyan.opacity(0.38), .clear], startPoint: .top, endPoint: .bottom))

                LineMark(
                    x: .value("Time", sample.elapsedSeconds),
                    y: .value("Watts", sample.powerWatts),
                    series: .value("Metric", "Power")
                )
                .foregroundStyle(.cyan)
                .lineStyle(StrokeStyle(lineWidth: 2))

                if let hr = sample.chestHeartRateBPM {
                    LineMark(
                        x: .value("Time", sample.elapsedSeconds),
                        y: .value("HR", hr),
                        series: .value("Metric", "HR")
                    )
                    .foregroundStyle(.red)
                    .lineStyle(StrokeStyle(lineWidth: 1.6))
                }
            }
        }
        .chartXScale(domain: liveChartXDomain)
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .frame(height: 46)
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .background(Color(red: 0.05, green: 0.08, blue: 0.14).opacity(0.84), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color.white.opacity(0.10), lineWidth: 0.8))
    }

    private var expandedChartPanel: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 12) {
                HStack(spacing: 4) {
                    Circle().fill(.cyan).frame(width: 7, height: 7)
                    Text("Power (W)").font(.caption2.bold()).foregroundStyle(.secondary)
                }
                if let target = engine.telemetry.targetPowerWatts, engine.controlMode == .erg {
                    HStack(spacing: 4) {
                        Circle().fill(.yellow).frame(width: 7, height: 7)
                        Text("Target \(target)W").font(.caption2.bold()).foregroundStyle(.yellow)
                    }
                }
                HStack(spacing: 4) {
                    Circle().fill(.red).frame(width: 7, height: 7)
                    Text("Polar H10 (bpm)").font(.caption2.bold()).foregroundStyle(.secondary)
                }
                Spacer()
            }
            Chart {
                if let target = engine.telemetry.targetPowerWatts, engine.controlMode == .erg {
                    RuleMark(y: .value("Target", target))
                        .foregroundStyle(Color.yellow.opacity(0.85))
                        .lineStyle(StrokeStyle(lineWidth: 1.6, dash: [5, 4]))
                }

                ForEach(engine.recentSamples, id: \.elapsedSeconds) { sample in
                    AreaMark(
                        x: .value("Time", sample.elapsedSeconds),
                        y: .value("Watts", sample.powerWatts)
                    )
                    .foregroundStyle(LinearGradient(colors: [.cyan.opacity(0.32), .clear], startPoint: .top, endPoint: .bottom))

                    LineMark(
                        x: .value("Time", sample.elapsedSeconds),
                        y: .value("Watts", sample.powerWatts),
                        series: .value("Metric", "Power")
                    )
                    .foregroundStyle(.cyan)
                    .lineStyle(StrokeStyle(lineWidth: 2.2))

                    if let hr = sample.chestHeartRateBPM {
                        LineMark(
                            x: .value("Time", sample.elapsedSeconds),
                            y: .value("HR", hr),
                            series: .value("Metric", "HR")
                        )
                        .foregroundStyle(.red)
                        .lineStyle(StrokeStyle(lineWidth: 1.8))
                    }
                }
            }
            .chartXScale(domain: liveChartXDomain)
            .frame(height: 185)
        }
        .padding(12)
        .background(Color(red: 0.05, green: 0.08, blue: 0.14).opacity(0.86), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Color.white.opacity(0.12), lineWidth: 1))
    }

    // MARK: - Clean Non-Wrapping Ride Action Controls

    private var rideActionControls: some View {
        VStack(spacing: 8) {
            // Mode Switcher (ERG vs Free Ride)
            Picker("Control Mode", selection: Binding(
                get: { engine.controlMode },
                set: { engine.setControlMode($0) }
            )) {
                ForEach(TrainerControlMode.allCases) { mode in
                    Text(mode.displayName).tag(mode)
                }
            }
            .pickerStyle(.segmented)

            HStack(spacing: 8) {
                if engine.controlMode == .erg {
                    compactActionPill(title: "5W", systemImage: "minus") {
                        engine.adjustTargetPower(deltaWatts: -5)
                    }
                    .keyboardShortcut(.downArrow, modifiers: [])

                    compactActionPill(title: "5W", systemImage: "plus") {
                        engine.adjustTargetPower(deltaWatts: 5)
                    }
                    .keyboardShortcut(.upArrow, modifiers: [])
                } else {
                    // Clean single-line 24-speed virtual shift paddles (NEVER wraps vertically!)
                    compactActionPill(title: "Down", systemImage: "chevron.down") {
                        engine.shiftGear(delta: -1)
                    }
                    .keyboardShortcut("[", modifiers: [])

                    Text("G\(engine.virtualGear)")
                        .font(.subheadline.bold().monospacedDigit())
                        .lineLimit(1)
                        .frame(minWidth: 38)

                    compactActionPill(title: "Up", systemImage: "chevron.up") {
                        engine.shiftGear(delta: 1)
                    }
                    .keyboardShortcut("]", modifiers: [])
                }

                Button {
                    engine.togglePause()
                } label: {
                    Image(systemName: engine.isPaused ? "play.fill" : "pause.fill")
                        .font(.subheadline.bold())
                        .frame(width: 46, height: 38)
                        .background(engine.isPaused ? Color.green : Color.orange, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .foregroundStyle(.white)
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.space, modifiers: [])

                Button {
                    if let completed = engine.finishRide() {
                        store.pendingSummaryRide = completed
                    }
                } label: {
                    Image(systemName: "stop.fill")
                        .font(.subheadline.bold())
                        .frame(width: 46, height: 38)
                        .background(Color.red, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .foregroundStyle(.white)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(10)
        .background(Color(red: 0.05, green: 0.08, blue: 0.14).opacity(0.86), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Color.white.opacity(0.12), lineWidth: 1))
    }

    private func compactActionPill(title: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: systemImage)
                    .font(.caption.bold())
                Text(title)
                    .font(.caption.bold())
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 38)
            .background(Color.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .foregroundStyle(.white)
        }
        .buttonStyle(.plain)
    }

    private func zoneColor(_ zone: PowerZone) -> Color {
        WorkoutIntervalProfileBar.zoneColor(zone)
    }

    private func formatClock(_ seconds: TimeInterval) -> String {
        let total = Int(seconds)
        let h = total / 3600
        let m = (total % 3600) / 60
        let s = total % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%02d:%02d", m, s)
    }
}
