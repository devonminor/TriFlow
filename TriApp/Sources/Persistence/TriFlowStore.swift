import Foundation
import SwiftUI
import SwiftData
import TriCore

/// Shared app-level coordinator wiring settings, BLE sensors, ride engine, HealthKit, Strava, and Apple Watch.
@MainActor
public final class TriFlowStore: ObservableObject {
    private static let settingsKey = "com.triflow.athlete_settings_v1"

    @Published public var settings: AthleteSettings {
        didSet {
            saveSettings()
            rideEngine.settings = settings
            if !BuildSimulationPolicy.isSimulationAllowedInThisBuild || !settings.allowSimulatedTrainer {
                if sensorManager.useSimulator {
                    sensorManager.useSimulator = false
                }
            }
        }
    }

    public let sensorManager: SensorManager
    public let rideEngine: RideSessionEngine
    public let healthKitService: HealthKitSyncService
    public let stravaService: StravaSyncService
    public let watchBridge: WatchConnectivityBridge

    @Published public var pendingSummaryRide: RideRecord?
    @Published public var selectedTab: AppSection = .dashboard
    @Published public var globalToast: String?
    @Published public var healthWorkouts: [MultiSportSession] = []
    @Published public var manualSessions: [MultiSportSession] = []

    public enum AppSection: String, CaseIterable, Identifiable {
        case dashboard = "Training"
        case ride = "Ride"
        case settings = "Settings"

        public var id: String { rawValue }

        public var icon: String {
            switch self {
            case .dashboard: return "figure.run.circle.fill"
            case .ride: return "bicycle"
            case .settings: return "gearshape.fill"
            }
        }
    }

    public init() {
        let loadedSettings: AthleteSettings
        if let data = UserDefaults.standard.data(forKey: Self.settingsKey),
           let decoded = try? JSONDecoder().decode(AthleteSettings.self, from: data) {
            loadedSettings = decoded
        } else {
            loadedSettings = AthleteSettings()
        }

        self.settings = loadedSettings
        self.sensorManager = SensorManager()
        self.rideEngine = RideSessionEngine(sensorManager: sensorManager, settings: loadedSettings)
        self.healthKitService = HealthKitSyncService()
        self.stravaService = StravaSyncService()
        self.watchBridge = WatchConnectivityBridge()

        wireWatchConnectivity()
        VisualCaptureHarness.applyIfRequested(to: self)
    }

    private func wireWatchConnectivity() {
        // iPhone -> Watch live telemetry at 1 Hz
        rideEngine.onTelemetryTick = { [weak self] telemetry in
            guard let self else { return }
            self.watchBridge.sendTelemetryToWatch(
                telemetry,
                isRiding: self.rideEngine.isRiding,
                units: self.settings.unitSystem
            )
        }

        // Watch -> iPhone optical HR for live side-by-side Polar H10 comparison
        watchBridge.onWatchHeartRateReceived = { [weak self] bpm in
            self?.rideEngine.latestWatchHeartRateBPM = bpm
        }

        // Watch -> iPhone remote commands (shift, ERG ±5W, pause)
        watchBridge.onRemoteCommandReceived = { [weak self] command in
            guard let self else { return }
            switch command {
            case .shiftUp: self.rideEngine.shiftGear(delta: 1)
            case .shiftDown: self.rideEngine.shiftGear(delta: -1)
            case .ergPlus5: self.rideEngine.adjustTargetPower(deltaWatts: 5)
            case .ergMinus5: self.rideEngine.adjustTargetPower(deltaWatts: -5)
            case .toggleERG: self.rideEngine.toggleERGOverride()
            case .pauseOrResume: self.rideEngine.togglePause()
            }
        }
    }

    private func saveSettings() {
        if let data = try? JSONEncoder().encode(settings) {
            UserDefaults.standard.set(data, forKey: Self.settingsKey)
        }
    }

    /// Auto-flushes any Mac rides synced via iCloud to Apple Health/Fitness when opened on iPhone.
    public func syncPendingRidesToHealthKit(rides: [SavedRideEntity], context: ModelContext) async {
        guard healthKitService.isAvailableOnThisDevice, settings.autoSyncHealthKit else { return }
        let pending = rides.filter { !$0.syncedToHealthKit }
        guard !pending.isEmpty else { return }

        var syncedCount = 0
        for entity in pending {
            guard let record = entity.decodeRecord() else { continue }
            if let uuid = try? await healthKitService.syncRide(record) {
                entity.syncedToHealthKit = true
                entity.healthKitWorkoutUUIDString = uuid.uuidString
                syncedCount += 1
            }
        }
        if syncedCount > 0 {
            try? context.save()
            showToast("Synced \(syncedCount) ride(s) + Exertion Level to Apple Health")
        }
    }

    public func showToast(_ message: String) {
        globalToast = message
        Task {
            try? await Task.sleep(for: .seconds(3.5))
            if globalToast == message {
                globalToast = nil
            }
        }
    }
}
