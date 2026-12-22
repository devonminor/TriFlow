import SwiftUI
import WatchKit
import TriCore

@main
struct TriFlowWatchApp: App {
    @StateObject private var bridge = WatchConnectivityBridge()
    @StateObject private var hrMonitor = WatchHeartRateMonitor()

    var body: some Scene {
        WindowGroup {
            WatchRideDashboardView(bridge: bridge, hrMonitor: hrMonitor)
        }
    }
}

/// Three-page Apple Watch ride companion:
/// 1) Idle Start screen (preserves native watchOS wrist-flick dismiss gesture!) OR Live Ride Telemetry + Polar H10 vs Watch HR
/// 2) Quick ERG / Virtual Shifting / Pause / End Watch Session Controls
/// 3) Native WatchKit `NowPlayingView` to skip tracks, play/pause, and adjust volume with Digital Crown
struct WatchRideDashboardView: View {
    @ObservedObject var bridge: WatchConnectivityBridge
    @ObservedObject var hrMonitor: WatchHeartRateMonitor

    private var payload: WatchTelemetryPayload { bridge.latestReceivedTelemetry }

    private var hrDelta: Int? {
        guard let wrist = hrMonitor.liveWristHeartRateBPM,
              let chest = payload.chestHeartRateBPM else { return nil }
        return wrist - chest
    }

    var body: some View {
        TabView {
            mainPage
            quickControlsPage
            audioControlPage
        }
        .tabViewStyle(.verticalPage)
        .onAppear {
            // Wire HR forwarding callback without starting an HKWorkoutSession automatically,
            // so watchOS wrist-flick / dismiss gestures continue to work normally until you start a workout.
            hrMonitor.onHeartRateUpdate = { bpm in
                bridge.sendWatchHeartRateToPhone(bpm)
            }
        }
    }

    // MARK: - Page 1: Explicit Start Screen OR Live Power + Dual HR Comparison

    @ViewBuilder
    private var mainPage: some View {
        if hrMonitor.isMonitoring {
            liveTelemetryPage
        } else {
            idleStartPage
        }
    }

    private var idleStartPage: some View {
        VStack(spacing: 10) {
            Image(systemName: "bicycle")
                .font(.title2.bold())
                .foregroundStyle(.cyan)

            Text("TriFlow")
                .font(.headline.bold())

            if payload.isRiding {
                Text("iPhone Ride Active • \(payload.powerWatts)W")
                    .font(.caption2)
                    .foregroundStyle(.green)
                    .multilineTextAlignment(.center)
            } else {
                Text("Start when you're ready to track wrist HR")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }

            Button {
                Task {
                    await hrMonitor.startMonitoring()
                }
            } label: {
                Label(payload.isRiding ? "Join Ride HR" : "Start Workout", systemImage: "play.fill")
                    .font(.caption.bold())
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(.cyan)
        }
        .padding(.horizontal, 6)
    }

    private var liveTelemetryPage: some View {
        VStack(spacing: 6) {
            HStack {
                Text(payload.controlModeRaw)
                    .font(.caption2.bold())
                    .foregroundStyle(.cyan)
                Spacer()
                Text(formatClock(payload.elapsedSeconds))
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text("\(payload.powerWatts)")
                    .font(.system(size: 38, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.cyan)
                Text("W")
                    .font(.caption.bold())
                    .foregroundStyle(.secondary)
                if let target = payload.targetWatts {
                    Text("/ \(target)")
                        .font(.caption.bold())
                        .foregroundStyle(.secondary)
                }
            }

            // Polar H10 Chest vs Apple Watch Wrist HR Comparison
            HStack(spacing: 8) {
                VStack(spacing: 1) {
                    Text("H10 CHEST")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.secondary)
                    Text(payload.chestHeartRateBPM.map(String.init) ?? "--")
                        .font(.headline.monospacedDigit())
                        .foregroundStyle(.red)
                }
                .frame(maxWidth: .infinity)

                VStack(spacing: 1) {
                    Text("WATCH")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.secondary)
                    Text(hrMonitor.liveWristHeartRateBPM.map(String.init) ?? "--")
                        .font(.headline.monospacedDigit())
                        .foregroundStyle(.pink)
                }
                .frame(maxWidth: .infinity)

                if let delta = hrDelta {
                    VStack(spacing: 1) {
                        Text("DIFF")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(.secondary)
                        Text(delta >= 0 ? "+\(delta)" : "\(delta)")
                            .font(.headline.monospacedDigit())
                            .foregroundStyle(abs(delta) <= 3 ? .green : .orange)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(.vertical, 4)
            .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))

            HStack {
                Text("\(payload.cadenceRPM) rpm")
                Spacer()
                Text(String(format: "%.1f %@", payload.speedDisplay, payload.speedUnit))
                Spacer()
                Text("G\(payload.virtualGear)")
                    .foregroundStyle(.orange)
            }
            .font(.caption2.monospacedDigit())
        }
        .padding(.horizontal, 4)
    }

    // MARK: - Page 2: Remote ERG, Virtual Shifting & Session Controls

    private var quickControlsPage: some View {
        ScrollView {
            VStack(spacing: 8) {
                Text("Ride Controls")
                    .font(.caption.bold())
                    .foregroundStyle(.secondary)

                HStack(spacing: 8) {
                    Button("-5W") { bridge.sendCommandToPhone(.ergMinus5) }
                        .buttonStyle(.bordered)
                    Button("+5W") { bridge.sendCommandToPhone(.ergPlus5) }
                        .buttonStyle(.bordered)
                }

                HStack(spacing: 8) {
                    Button("Gear −") { bridge.sendCommandToPhone(.shiftDown) }
                        .buttonStyle(.bordered)
                    Button("Gear +") { bridge.sendCommandToPhone(.shiftUp) }
                        .buttonStyle(.bordered)
                }

                HStack(spacing: 8) {
                    Button("ERG/SIM") { bridge.sendCommandToPhone(.toggleERG) }
                        .buttonStyle(.bordered)
                    Button(payload.isPaused ? "Resume" : "Pause") {
                        bridge.sendCommandToPhone(.pauseOrResume)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(payload.isPaused ? .green : .orange)
                }

                if hrMonitor.isMonitoring {
                    Button(role: .destructive) {
                        hrMonitor.stopMonitoring()
                    } label: {
                        Label("End Watch Session", systemImage: "stop.fill")
                            .font(.caption2.bold())
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.red)
                } else {
                    Button {
                        Task { await hrMonitor.startMonitoring() }
                    } label: {
                        Label("Start Watch HR", systemImage: "heart.fill")
                            .font(.caption2.bold())
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.cyan)
                }
            }
            .padding(.horizontal, 4)
        }
    }

    // MARK: - Page 3: Native System Audio Skipping (Apple Music, Spotify, Podcasts, etc.)

    private var audioControlPage: some View {
        NowPlayingView()
    }

    private func formatClock(_ total: Int) -> String {
        let h = total / 3600
        let m = (total % 3600) / 60
        let s = total % 60
        if h > 0 { return String(format: "%d:%02d:%02d", h, m, s) }
        return String(format: "%02d:%02d", m, s)
    }
}
