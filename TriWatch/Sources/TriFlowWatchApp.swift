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
/// 1) Live Ride Telemetry + Polar H10 Chest Strap vs Apple Watch Wrist HR Comparison
/// 2) Quick ERG / Virtual Shifting / Pause Controls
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
            liveTelemetryPage
            quickControlsPage
            audioControlPage
        }
        .tabViewStyle(.verticalPage)
        .onAppear {
            hrMonitor.onHeartRateUpdate = { bpm in
                bridge.sendWatchHeartRateToPhone(bpm)
            }
            Task {
                await hrMonitor.startMonitoring()
            }
        }
        .onDisappear {
            hrMonitor.stopMonitoring()
        }
    }

    // MARK: - Page 1: Live Power + Side-by-Side HR Comparison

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

    // MARK: - Page 2: Remote ERG & Virtual Shifting Controls

    private var quickControlsPage: some View {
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
        }
        .padding(.horizontal, 4)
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
