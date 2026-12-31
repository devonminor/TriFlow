import Foundation
import SwiftUI
import SwiftData
import TriCore
#if canImport(AuthenticationServices) && !os(watchOS)
import AuthenticationServices
#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif
#endif

/// Shared app-level coordinator wiring settings, BLE sensors, ride engine, HealthKit, Strava, and Apple Watch.
@MainActor
public final class TriFlowStore: ObservableObject {
    private static let settingsKey = "com.triflow.athlete_settings_v1"
    private static let stravaWorkoutsKey = "com.triflow.strava_workouts_v1"
    private static let dayStatusesKey = "com.triflow.calendar_day_statuses_v1"
    private static let scheduledWorkoutsKey = "com.triflow.scheduled_workouts_v1"
    private static let scheduledRacesKey = "com.triflow.scheduled_races_v1"
    private static let aiWriteHistoryKey = "com.triflow.ai_write_history_v1"
    private static let localAPIEnabledKey = "com.triflow.local_api_enabled_v1"
    private static let localAPIPortKey = "com.triflow.local_api_port_v1"
    private static let localAPITokenKey = "com.triflow.local_api_token_v1"

    @Published public var settings: AthleteSettings {
        didSet {
            saveSettings()
            rideEngine.settings = settings
            rideAudioService.isCuesEnabled = settings.rideAudioCuesEnabled
            rideAudioService.isSpokenCuesEnabled = settings.spokenTextCuesEnabled
            rideAudioService.coachVoiceStyle = settings.coachVoiceStyle
            rideAudioService.volume = settings.rideAudioVolume
            rideAudioService.isAmbientEnabled = settings.rideAmbientAudioEnabled
            rideAudioService.preferredLanguageCode = settings.language.rawValue
            if !BuildSimulationPolicy.isSimulationAllowedInThisBuild || !settings.allowSimulatedTrainer {
                if sensorManager.useSimulator {
                    sensorManager.useSimulator = false
                }
            } else if settings.allowSimulatedTrainer && sensorManager.trainerState != .connected && !sensorManager.useSimulator {
                sensorManager.useSimulator = true
            }
            publishWidgetSnapshot()
        }
    }

    public let sensorManager: SensorManager
    public let rideEngine: RideSessionEngine
    public let rideAudioService: RideAudioCueService
    public let healthKitService: HealthKitSyncService
    public let stravaService: StravaSyncService
    public let spotifyService: SpotifyPlaybackService
    public let watchBridge: WatchConnectivityBridge
    public let appleFitnessSync: AppleFitnessWorkoutSyncService
    public let localAPIServer: TriFlowLocalAPIServer
    public let cloudSync: TriFlowCloudSyncService

    private var isApplyingCloudCalendar = false
    private var pendingCloudSyncTask: Task<Void, Never>?

    @Published public var pendingSummaryRide: RideRecord?
    @Published public var showSpotifySheet: Bool = false
    @Published public var selectedTab: AppSection = .dashboard
    @Published public var globalToast: String?
    @Published public var healthWorkouts: [MultiSportSession] = [] {
        didSet {
            scheduleCloudSync(forceLocalCalendar: false)
            publishWidgetSnapshot()
        }
    }
    @Published public var stravaWorkouts: [MultiSportSession] = [] {
        didSet {
            saveStravaWorkouts()
            scheduleCloudSync(forceLocalCalendar: false)
            publishWidgetSnapshot()
        }
    }
    @Published public var lastStravaImportDate: Date?
    @Published public var manualSessions: [MultiSportSession] = [] {
        didSet { publishWidgetSnapshot() }
    }
    /// Mirrored indoor cycling rides from SwiftData so Home Screen widgets include all KICKR rides.
    @Published public var latestSavedRideSessions: [MultiSportSession] = [] {
        didSet {
            if oldValue != latestSavedRideSessions {
                publishWidgetSnapshot()
            }
        }
    }
    /// Deep-link target day key (`YYYY-MM-DD`) opened when tapping Today's Plan widget.
    @Published public var deepLinkDayKey: String?

    /// Past & future calendar day statuses (Vacation, Sick, Not Feeling It / Burnt Out, Rest Day, etc.), keyed by YYYY-MM-DD.
    @Published public var calendarDayStatuses: [String: CalendarDayStatus] = [:] {
        didSet {
            saveCalendarDayStatuses()
            if !isApplyingCloudCalendar { scheduleCloudSync(forceLocalCalendar: true) }
            publishWidgetSnapshot()
        }
    }

    /// Future (and current) scheduled workouts created manually or imported from an external AI coach.
    @Published public var scheduledWorkouts: [ScheduledWorkout] = [] {
        didSet {
            saveScheduledWorkouts()
            if !isApplyingCloudCalendar { scheduleCloudSync(forceLocalCalendar: true) }
            publishWidgetSnapshot()
        }
    }

    /// Scheduled target races (e.g., April 25, 2027) shown on the calendar, countdowns, and External AI prompt.
    @Published public var scheduledRaces: [ScheduledRace] = [] {
        didSet {
            saveScheduledRaces()
            if !isApplyingCloudCalendar { scheduleCloudSync(forceLocalCalendar: true) }
            publishWidgetSnapshot()
        }
    }

    /// Audit log of all external AI / MCP / REST API / Deep-Link writes with 1-tap Undo in Settings.
    @Published public var aiWriteHistory: [AIWriteRecord] = [] {
        didSet { saveAIWriteHistory() }
    }

    /// Toggle for the built-in loopback MCP & REST API server (`http://127.0.0.1:<port>/mcp`).
    @Published public var localAPIEnabled: Bool = false {
        didSet {
            UserDefaults.standard.set(localAPIEnabled, forKey: Self.localAPIEnabledKey)
            syncLocalAPIServerState()
        }
    }

    @Published public var localAPIPort: Int = 8765 {
        didSet {
            let clamped = max(1024, min(65535, localAPIPort))
            if clamped != localAPIPort {
                localAPIPort = clamped
                return
            }
            UserDefaults.standard.set(localAPIPort, forKey: Self.localAPIPortKey)
            if localAPIEnabled {
                syncLocalAPIServerState()
            }
        }
    }

    @Published public private(set) var localAPIToken: String = ""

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
        let audio = RideAudioCueService()
        audio.isCuesEnabled = loadedSettings.rideAudioCuesEnabled
        audio.isSpokenCuesEnabled = loadedSettings.spokenTextCuesEnabled
        audio.coachVoiceStyle = loadedSettings.coachVoiceStyle
        audio.volume = loadedSettings.rideAudioVolume
        audio.isAmbientEnabled = loadedSettings.rideAmbientAudioEnabled
        audio.preferredLanguageCode = loadedSettings.language.rawValue
        self.rideAudioService = audio
        self.healthKitService = HealthKitSyncService()
        let strava = StravaSyncService()
        let spotify = SpotifyPlaybackService()
        #if canImport(AuthenticationServices) && !os(watchOS)
        let anchorProvider: () -> ASPresentationAnchor = {
            #if os(iOS)
            UIApplication.shared.connectedScenes
                .compactMap { $0 as? UIWindowScene }
                .flatMap(\.windows)
                .first(where: \.isKeyWindow) ?? ASPresentationAnchor()
            #elseif os(macOS)
            NSApplication.shared.keyWindow ?? NSApplication.shared.windows.first ?? ASPresentationAnchor()
            #else
            ASPresentationAnchor()
            #endif
        }
        strava.presentationAnchorProvider = anchorProvider
        spotify.presentationAnchorProvider = anchorProvider
        #endif
        self.stravaService = strava
        self.spotifyService = spotify
        self.watchBridge = WatchConnectivityBridge()
        self.appleFitnessSync = AppleFitnessWorkoutSyncService()
        self.localAPIServer = TriFlowLocalAPIServer()
        self.cloudSync = TriFlowCloudSyncService()

        if let stravaData = UserDefaults.standard.data(forKey: Self.stravaWorkoutsKey),
           let decodedStrava = try? JSONDecoder().decode([MultiSportSession].self, from: stravaData) {
            self.stravaWorkouts = decodedStrava
        }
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
        if let historyData = UserDefaults.standard.data(forKey: Self.aiWriteHistoryKey),
           let decodedHistory = try? JSONDecoder().decode([AIWriteRecord].self, from: historyData) {
            self.aiWriteHistory = decodedHistory
        }

        let storedToken = UserDefaults.standard.string(forKey: Self.localAPITokenKey) ?? ""
        if storedToken.isEmpty {
            let fresh = Self.generateAPIToken()
            self.localAPIToken = fresh
            UserDefaults.standard.set(fresh, forKey: Self.localAPITokenKey)
        } else {
            self.localAPIToken = storedToken
        }

        let storedPort = UserDefaults.standard.integer(forKey: Self.localAPIPortKey)
        if storedPort >= 1024 && storedPort <= 65535 {
            self.localAPIPort = storedPort
        }
        let storedEnabled = UserDefaults.standard.bool(forKey: Self.localAPIEnabledKey)
        self.localAPIEnabled = storedEnabled

        wireWatchConnectivity()
        VisualCaptureHarness.applyIfRequested(to: self)

        if storedEnabled && !ProcessInfo.processInfo.arguments.contains("--visual-capture") {
            syncLocalAPIServerState()
        }
    }

    private func wireWatchConnectivity() {
        // Non-intrusive Spotify-safe audio cues (3-2-1-GO countdown, shift clicks)
        rideEngine.onAudioCueEvent = { [weak self] event in
            self?.rideAudioService.handleEvent(event)
        }

        // iPhone -> Watch live telemetry at 1 Hz + optional ambient wind modulation
        rideEngine.onTelemetryTick = { [weak self] telemetry in
            guard let self else { return }
            self.watchBridge.sendTelemetryToWatch(
                telemetry,
                isRiding: self.rideEngine.isRiding,
                units: self.settings.unitSystem
            )
            self.rideAudioService.updateAmbient(
                speedMPS: telemetry.speedMetersPerSecond,
                isRiding: self.rideEngine.isRiding && !self.rideEngine.isPaused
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

    private func saveAIWriteHistory() {
        if let data = try? JSONEncoder().encode(aiWriteHistory) {
            UserDefaults.standard.set(data, forKey: Self.aiWriteHistoryKey)
        }
    }

    private func syncLocalAPIServerState() {
        if localAPIEnabled {
            localAPIServer.start(port: UInt16(localAPIPort), token: localAPIToken, store: self)
        } else {
            localAPIServer.stop()
        }
    }

    public func rotateLocalAPIToken() {
        let fresh = Self.generateAPIToken()
        localAPIToken = fresh
        UserDefaults.standard.set(fresh, forKey: Self.localAPITokenKey)
        localAPIServer.updateToken(fresh)
        showToast("Generated new MCP & API bearer token")
    }

    private static func generateAPIToken() -> String {
        let raw = (UUID().uuidString + UUID().uuidString).replacingOccurrences(of: "-", with: "").lowercased()
        return "tf_\(raw.prefix(32))"
    }

    // MARK: - Remote Cloud MCP Sync

    public func scheduleCloudSync(forceLocalCalendar: Bool) {
        guard cloudSync.isConfigured && cloudSync.autoSyncEnabled else { return }
        guard !ProcessInfo.processInfo.arguments.contains("--visual-capture") else { return }
        pendingCloudSyncTask?.cancel()
        pendingCloudSyncTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            guard let self, !Task.isCancelled else { return }
            await self.cloudSync.sync(store: self, forceLocalCalendar: forceLocalCalendar)
        }
    }

    public func syncWithCloudMCP(forceLocalCalendar: Bool = false) async {
        await cloudSync.sync(store: self, forceLocalCalendar: forceLocalCalendar)
    }

    public func applyCloudSyncedCalendar(
        workouts: [ScheduledWorkout],
        races: [ScheduledRace],
        dayStatuses: [String: CalendarDayStatus]
    ) {
        isApplyingCloudCalendar = true
        defer { isApplyingCloudCalendar = false }
        self.scheduledWorkouts = workouts
        self.scheduledRaces = races
        self.calendarDayStatuses = dayStatuses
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

    public func updateScheduledRace(_ race: ScheduledRace) {
        if let idx = scheduledRaces.firstIndex(where: { $0.id == race.id }) {
            scheduledRaces[idx] = race
        } else {
            scheduledRaces.append(race)
        }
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

    private func currentCalendarSnapshot() -> CalendarStateSnapshot {
        CalendarStateSnapshot(
            scheduledWorkouts: scheduledWorkouts,
            calendarDayStatuses: calendarDayStatuses,
            scheduledRaces: scheduledRaces
        )
    }

    private func recordAIWrite(
        source: String,
        action: String,
        summary: String,
        before: CalendarStateSnapshot
    ) -> AIWriteRecord {
        let rec = AIWriteRecord(
            source: source,
            action: action,
            summary: summary,
            beforeSnapshot: before
        )
        aiWriteHistory.insert(rec, at: 0)
        if aiWriteHistory.count > 40 {
            aiWriteHistory = Array(aiWriteHistory.prefix(40))
        }
        return rec
    }

    @discardableResult
    public func importAISchedule(_ result: AIScheduleImportResult) -> String {
        let rec = importAIScheduleWithAudit(result, sourceChannel: "External AI Paste")
        return rec.summary
    }

    @discardableResult
    public func importAIScheduleWithAudit(
        _ result: AIScheduleImportResult,
        sourceChannel: String
    ) -> AIWriteRecord {
        let snapshot = currentCalendarSnapshot()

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
        let record = recordAIWrite(
            source: "\(sourceChannel) • \(result.sourceLabel)",
            action: "schedule_workouts",
            summary: summary,
            before: snapshot
        )
        showToast(summary)
        return record
    }

    @discardableResult
    public func addScheduledRaceWithAudit(_ race: ScheduledRace, sourceChannel: String) -> AIWriteRecord {
        let snapshot = currentCalendarSnapshot()
        addScheduledRace(race)
        let summary = "Scheduled race \"\(race.name)\" on \(race.dayKey)"
        let record = recordAIWrite(
            source: sourceChannel,
            action: "schedule_race",
            summary: summary,
            before: snapshot
        )
        showToast(summary)
        return record
    }

    @discardableResult
    public func setDayStatusWithAudit(
        for dayKey: String,
        reasons: [MissedDayReason],
        note: String,
        sourceChannel: String
    ) -> AIWriteRecord {
        let snapshot = currentCalendarSnapshot()
        setDayStatus(for: dayKey, reasons: reasons, note: note)
        let summary: String
        if reasons.isEmpty && note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            summary = "Cleared off-day marker on \(dayKey)"
        } else {
            let label = reasons.isEmpty ? "Custom Note" : reasons.map(\.shortLabel).joined(separator: " + ")
            summary = "Marked \(dayKey) as \(label)"
        }
        let record = recordAIWrite(
            source: sourceChannel,
            action: "set_day_status",
            summary: summary,
            before: snapshot
        )
        showToast(summary)
        return record
    }

    /// Reverts the calendar state back to the exact snapshot saved before an AI / MCP / API write.
    @discardableResult
    public func undoAIWrite(id: UUID) -> Bool {
        guard let idx = aiWriteHistory.firstIndex(where: { $0.id == id && !$0.isUndone }) else {
            return false
        }
        let snap = aiWriteHistory[idx].beforeSnapshot
        scheduledWorkouts = snap.scheduledWorkouts
        calendarDayStatuses = snap.calendarDayStatuses
        scheduledRaces = snap.scheduledRaces
        aiWriteHistory[idx].isUndone = true
        aiWriteHistory[idx].undoneAt = Date()
        showToast("Undid AI write: \(aiWriteHistory[idx].summary)")
        return true
    }

    public func clearAIWriteHistory() {
        aiWriteHistory.removeAll()
        showToast("Cleared AI write history")
    }

    // MARK: - Apple Fitness / Apple Watch WorkoutKit Sync (Running & Swimming Plans)

    @discardableResult
    public func syncScheduledWorkoutToAppleFitness(_ workout: ScheduledWorkout) async -> Bool {
        do {
            let syncedAt = try await appleFitnessSync.syncWorkoutToAppleWatch(
                workout,
                unitSystem: settings.unitSystem
            )
            if let idx = scheduledWorkouts.firstIndex(where: { $0.id == workout.id }) {
                scheduledWorkouts[idx].syncedToAppleFitnessAt = syncedAt
            }
            showToast("Sent \"\(workout.title)\" to Apple Watch Workout app")
            return true
        } catch {
            showToast(error.localizedDescription)
            return false
        }
    }

    @discardableResult
    public func syncRunAndSwimWorkoutsToAppleFitness(_ workouts: [ScheduledWorkout]) async -> Int {
        let eligible = workouts.filter { $0.supportsAppleFitnessWatchSync && !$0.isCompleted }
        guard !eligible.isEmpty else { return 0 }
        do {
            let syncedMap = try await appleFitnessSync.syncMultipleToAppleWatch(
                eligible,
                unitSystem: settings.unitSystem
            )
            for (id, syncedAt) in syncedMap {
                if let idx = scheduledWorkouts.firstIndex(where: { $0.id == id }) {
                    scheduledWorkouts[idx].syncedToAppleFitnessAt = syncedAt
                }
            }
            if !syncedMap.isEmpty {
                showToast("Synced \(syncedMap.count) run/swim workout\(syncedMap.count == 1 ? "" : "s") to Apple Watch")
            }
            return syncedMap.count
        } catch {
            showToast(error.localizedDescription)
            return 0
        }
    }

    // MARK: - Apple Health 2-Way Weight History Sync

    @discardableResult
    public func syncWeightHistoryFromAppleHealth(silent: Bool = true) async -> Int {
        guard healthKitService.isAvailableOnThisDevice else { return 0 }
        do {
            let samples = try await healthKitService.fetchAllBodyMassHistory()
            var updated = settings
            let added = updated.mergeAppleHealthWeights(samples)
            if updated != settings {
                settings = updated
            }
            if !silent {
                if added > 0 {
                    showToast("Synced \(added) weight entr\(added == 1 ? "y" : "ies") from Apple Health")
                } else {
                    showToast("Weight history is up to date (\(settings.weightHistoryKg.count) entries)")
                }
            }
            return added
        } catch {
            if !silent {
                showToast(error.localizedDescription)
            }
            return 0
        }
    }

    public func recordAndSyncWeight(kilograms: Double, date: Date = Date()) async {
        settings.recordWeight(kilograms: kilograms, date: date)
        if healthKitService.isAvailableOnThisDevice {
            do {
                try await healthKitService.saveBodyWeight(kilograms: kilograms, date: date)
                showToast("Saved weight & synced to Apple Health")
                return
            } catch {
                // Keep local entry even if HealthKit write permission wasn't granted yet
            }
        }
        showToast("Logged weight entry")
    }

    // MARK: - Strava Workout Import

    @discardableResult
    public func importWorkoutsFromStrava(days: Int = 60, silent: Bool = false) async -> Int {
        guard stravaService.isConnected else {
            if !silent {
                showToast("Connect Strava in Settings first.")
            }
            return 0
        }
        do {
            let fetched = try await stravaService.fetchRecentActivities(days: days)
            // Merge freshly fetched activities with any older cached Strava activities by ID
            var byID: [UUID: MultiSportSession] = Dictionary(uniqueKeysWithValues: stravaWorkouts.map { ($0.id, $0) })
            for session in fetched {
                byID[session.id] = session
            }
            let merged = byID.values.sorted { $0.startDate > $1.startDate }
            stravaWorkouts = Array(merged.prefix(250))
            lastStravaImportDate = Date()
            if !silent {
                if fetched.isEmpty {
                    showToast("No Strava workouts found in the last \(days) days")
                } else {
                    showToast("Imported \(fetched.count) workout\(fetched.count == 1 ? "" : "s") from Strava")
                }
            }
            return fetched.count
        } catch {
            if !silent {
                showToast(error.localizedDescription)
            }
            return 0
        }
    }

    private func saveStravaWorkouts() {
        if let data = try? JSONEncoder().encode(stravaWorkouts) {
            UserDefaults.standard.set(data, forKey: Self.stravaWorkoutsKey)
        }
    }

    public func publishWidgetSnapshot() {
        let allCompleted = healthWorkouts + stravaWorkouts + manualSessions + latestSavedRideSessions
        WidgetSnapshotBridge.shared.publishSnapshot(
            settings: settings,
            completedSessions: allCompleted,
            scheduledWorkouts: scheduledWorkouts,
            dayStatuses: calendarDayStatuses,
            scheduledRaces: scheduledRaces
        )
    }

    public func handleIncomingURL(_ url: URL) {
        guard url.scheme?.lowercased() == "triflow" else { return }
        let host = url.host?.lowercased() ?? ""
        if host == "schedule" {
            do {
                let parsed = try AIScheduleImporter.parseDeepLink(url)
                selectedTab = .dashboard
                importAIScheduleWithAudit(parsed, sourceChannel: "Deep Link")
            } catch {
                showToast(error.localizedDescription)
            }
        } else if host == "widget" {
            let route = url.pathComponents.dropFirst().first?.lowercased() ?? ""
            switch route {
            case "today":
                selectedTab = .dashboard
                deepLinkDayKey = CalendarDayKey.key(for: Date())
            case "ride":
                selectedTab = .ride
            default:
                selectedTab = .dashboard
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
