import Foundation
import SwiftUI
import SwiftData
import TriCore

/// Shared app-level coordinator wiring settings, BLE sensors, ride engine, HealthKit, Strava, and Apple Watch.
@MainActor
public final class TriFlowStore: ObservableObject {
    private static let settingsKey = "com.triflow.athlete_settings_v1"
    private static let dayStatusesKey = "com.triflow.calendar_day_statuses_v1"
    private static let scheduledWorkoutsKey = "com.triflow.scheduled_workouts_v1"
    private static let scheduledRacesKey = "com.triflow.scheduled_races_v1"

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
    public let spotifyService: SpotifyPlaybackService
    public let watchBridge: WatchConnectivityBridge

    @Published public var pendingSummaryRide: RideRecord?
    @Published public var showSpotifySheet: Bool = false
    @Published public var selectedTab: AppSection = .dashboard
    @Published public var globalToast: String?
    @Published public var healthWorkouts: [MultiSportSession] = []
    @Published public var manualSessions: [MultiSportSession] = []

    /// Past & future calendar day statuses (Vacation, Sick, Not Feeling It / Burnt Out, Rest Day, etc.), keyed by YYYY-MM-DD.
    @Published public var calendarDayStatuses: [String: CalendarDayStatus] = [:] {
        didSet { saveCalendarDayStatuses() }
    }

    /// Future (and current) scheduled workouts created manually or imported from an external AI coach.
    @Published public var scheduledWorkouts: [ScheduledWorkout] = [] {
        didSet { saveScheduledWorkouts() }
    }

    /// Scheduled target races (e.g., April 25, 2027) shown on the calendar, countdowns, and External AI prompt.
    @Published public var scheduledRaces: [ScheduledRace] = [] {
        didSet { saveScheduledRaces() }
    }

    /// Used strictly by automated Simulator visual-capture runs to inspect detail sheets deterministically.
    @Published public var visualCaptureActivity: MultiSportSession?
    @Published public var visualCaptureTelemetry: WorkoutTelemetryDetail?
    @Published public var visualCaptureDayKey: String?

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
        self.spotifyService = SpotifyPlaybackService()
        self.watchBridge = WatchConnectivityBridge()

        if let statusData = UserDefaults.standard.data(forKey: Self.dayStatusesKey),
           let decodedStatuses = try? JSONDecoder().decode([String: CalendarDayStatus].self, from: statusData) {
            self.calendarDayStatuses = decodedStatuses
        }
        if let schedData = UserDefaults.standard.data(forKey: Self.scheduledWorkoutsKey),
           let decodedSched = try? JSONDecoder().decode([ScheduledWorkout].self, from: schedData) {
            self.scheduledWorkouts = decodedSched
        }
        if let raceData = UserDefaults.standard.data(forKey: Self.scheduledRacesKey),
           let decodedRaces = try? JSONDecoder().decode([ScheduledRace].self, from: raceData) {
            self.scheduledRaces = decodedRaces
        }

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

    private func saveCalendarDayStatuses() {
        if let data = try? JSONEncoder().encode(calendarDayStatuses) {
            UserDefaults.standard.set(data, forKey: Self.dayStatusesKey)
        }
    }

    private func saveScheduledWorkouts() {
        if let data = try? JSONEncoder().encode(scheduledWorkouts) {
            UserDefaults.standard.set(data, forKey: Self.scheduledWorkoutsKey)
        }
    }

    private func saveScheduledRaces() {
        if let data = try? JSONEncoder().encode(scheduledRaces) {
            UserDefaults.standard.set(data, forKey: Self.scheduledRacesKey)
        }
    }

    // MARK: - Training Calendar, Missed Day Reasons, Races & External AI Scheduling

    public func setDayStatus(for dayKey: String, reasons: [MissedDayReason], note: String = "") {
        let trimmedNote = note.trimmingCharacters(in: .whitespacesAndNewlines)
        if reasons.isEmpty && trimmedNote.isEmpty {
            calendarDayStatuses.removeValue(forKey: dayKey)
        } else {
            calendarDayStatuses[dayKey] = CalendarDayStatus(
                dayKey: dayKey,
                reasons: reasons,
                note: trimmedNote
            )
        }
    }

    public func addScheduledWorkout(_ workout: ScheduledWorkout) {
        scheduledWorkouts.append(workout)
        scheduledWorkouts.sort { $0.dayKey < $1.dayKey }
    }

    public func deleteScheduledWorkout(id: UUID) {
        scheduledWorkouts.removeAll { $0.id == id }
    }

    public func addScheduledRace(_ race: ScheduledRace) {
        scheduledRaces.append(race)
        scheduledRaces.sort { $0.dayKey < $1.dayKey }
    }

    public func deleteScheduledRace(id: UUID) {
        scheduledRaces.removeAll { $0.id == id }
    }

    public var upcomingRaces: [ScheduledRace] {
        let todayKey = CalendarDayKey.key(for: Date())
        return scheduledRaces
            .filter { $0.dayKey >= todayKey }
            .sorted { $0.dayKey < $1.dayKey }
    }

    public func toggleScheduledWorkoutCompleted(id: UUID) {
        guard let idx = scheduledWorkouts.firstIndex(where: { $0.id == id }) else { return }
        scheduledWorkouts[idx].isCompleted.toggle()
    }

    public func launchScheduledCyclingWorkout(_ workout: ScheduledWorkout) {
        let structured = workout.toStructuredCyclingWorkout(ftpWatts: settings.ftpWatts)
        rideEngine.prepareRide(workout: structured, route: rideEngine.activeRoute, world: rideEngine.worldMode)
        if let watts = workout.targetPowerWatts {
            rideEngine.manualERGTargetWatts = watts
        }
        selectedTab = .ride
        showToast("Loaded \(workout.title) on KICKR")
    }

    @discardableResult
    public func importAISchedule(_ result: AIScheduleImportResult) -> String {
        for workout in result.workouts {
            scheduledWorkouts.append(workout)
        }
        scheduledWorkouts.sort { $0.dayKey < $1.dayKey }

        for status in result.dayStatuses {
            calendarDayStatuses[status.dayKey] = status
        }

        var parts: [String] = []
        if !result.workouts.isEmpty {
            parts.append("\(result.workouts.count) workout\(result.workouts.count == 1 ? "" : "s")")
        }
        if !result.dayStatuses.isEmpty {
            parts.append("\(result.dayStatuses.count) off-day\(result.dayStatuses.count == 1 ? "" : "s")")
        }
        let summary = "Imported \(parts.joined(separator: " & ")) from \(result.sourceLabel)"
        showToast(summary)
        return summary
    }

    public func handleIncomingURL(_ url: URL) {
        guard url.scheme?.lowercased() == "triflow" else { return }
        if url.host?.lowercased() == "schedule" {
            do {
                let parsed = try AIScheduleImporter.parseDeepLink(url)
                selectedTab = .dashboard
                importAISchedule(parsed)
            } catch {
                showToast(error.localizedDescription)
            }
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
