import Foundation
import TriCore

/// Summary of an AI write recorded in TriFlow Remote Cloud MCP (undoable in 1 tap from iPhone/Mac Settings).
public struct RemoteAIWriteSummary: Identifiable, Equatable, Sendable {
    public let id: String
    public let timestamp: Date
    public let source: String
    public let action: String
    public let summary: String
    public let isUndone: Bool
}

/// Two-way Cloud Sync client connecting TriFlow on iPhone & Mac to the athlete's hosted Remote MCP server
/// (so Claude mobile, Antigravity mobile, and desktop MCP clients can read workouts and schedule plans 24/7).
@MainActor
public final class TriFlowCloudSyncService: ObservableObject {
    public static let defaultCloudBaseURL = "https://triflow-mcp-393294283768.us-east1.run.app"

    private static let baseURLKey = "com.triflow.cloud_mcp_base_url_v1"
    private static let tokenKey = "com.triflow.cloud_mcp_token_v1"
    private static let revisionKey = "com.triflow.cloud_mcp_revision_v1"
    private static let autoSyncKey = "com.triflow.cloud_mcp_auto_sync_v1"

    @Published public var cloudBaseURL: String {
        didSet {
            UserDefaults.standard.set(cloudBaseURL, forKey: Self.baseURLKey)
        }
    }

    @Published public var cloudAPIToken: String {
        didSet {
            UserDefaults.standard.set(cloudAPIToken, forKey: Self.tokenKey)
        }
    }

    @Published public var autoSyncEnabled: Bool {
        didSet {
            UserDefaults.standard.set(autoSyncEnabled, forKey: Self.autoSyncKey)
        }
    }

    @Published public private(set) var lastSyncedRevision: Int {
        didSet {
            UserDefaults.standard.set(lastSyncedRevision, forKey: Self.revisionKey)
        }
    }

    @Published public private(set) var isSyncing: Bool = false
    @Published public private(set) var lastSyncedAt: Date? = nil
    @Published public private(set) var lastSyncSummary: String? = nil
    @Published public private(set) var lastError: String? = nil
    @Published public private(set) var remoteAIWrites: [RemoteAIWriteSummary] = []

    public init() {
        let savedURL = UserDefaults.standard.string(forKey: Self.baseURLKey)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.cloudBaseURL = savedURL.isEmpty ? Self.defaultCloudBaseURL : savedURL
        self.cloudAPIToken = UserDefaults.standard.string(forKey: Self.tokenKey) ?? ""
        self.lastSyncedRevision = UserDefaults.standard.integer(forKey: Self.revisionKey)
        if UserDefaults.standard.object(forKey: Self.autoSyncKey) == nil {
            self.autoSyncEnabled = true
        } else {
            self.autoSyncEnabled = UserDefaults.standard.bool(forKey: Self.autoSyncKey)
        }
    }

    public var normalizedBaseURL: String {
        cloudBaseURL
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    }

    public var normalizedToken: String {
        cloudAPIToken.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public var isConfigured: Bool {
        !normalizedBaseURL.isEmpty && !normalizedToken.isEmpty
    }

    public var portalURL: URL? {
        guard !normalizedBaseURL.isEmpty else { return nil }
        return URL(string: normalizedBaseURL)
    }

    public var mobileMcpURLString: String {
        guard isConfigured else { return "" }
        return "\(normalizedBaseURL)/mcp/\(normalizedToken)"
    }

    /// Performs a conflict-safe two-way sync with the hosted Remote MCP server:
    /// - Always pushes fresh Athlete Profile & Apple Health / Strava / KICKR activities.
    /// - Pulls any newer AI-scheduled workouts, target races, off-days, or remote Undo actions.
    /// - On iPhone, automatically sends newly AI-scheduled Running & Swimming workouts to Apple Watch.
    public func sync(store: TriFlowStore, forceLocalCalendar: Bool = false) async {
        guard isConfigured else { return }
        guard !isSyncing else { return }
        guard let url = URL(string: "\(normalizedBaseURL)/api/v1/sync") else {
            lastError = "Invalid Cloud Sync URL."
            return
        }

        isSyncing = true
        lastError = nil
        defer { isSyncing = false }

        let payload = buildSyncPayload(store: store, forceLocalCalendar: forceLocalCalendar)
        guard let bodyData = try? JSONSerialization.data(withJSONObject: payload) else {
            lastError = "Failed to encode sync payload."
            return
        }

        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 20
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("Bearer \(normalizedToken)", forHTTPHeaderField: "Authorization")
        req.httpBody = bodyData

        do {
            let (data, response) = try await URLSession.shared.data(for: req)
            guard let http = response as? HTTPURLResponse else {
                lastError = "Invalid response from Cloud MCP server."
                return
            }
            guard (200...299).contains(http.statusCode) else {
                let errObj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
                let msg = (errObj?["error"] as? String) ?? "HTTP \(http.statusCode)"
                lastError = msg
                return
            }

            guard let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
                lastError = "Invalid JSON response from Cloud MCP server."
                return
            }

            let newRev = (json["revision"] as? Int) ?? lastSyncedRevision
            let pulledNewer = (json["pulled_newer_server_calendar"] as? Bool) ?? false

            if let writesArr = json["ai_writes"] as? [[String: Any]] {
                self.remoteAIWrites = parseRemoteAIWrites(writesArr)
            }

            if pulledNewer {
                let existingIDs = Set(store.scheduledWorkouts.map(\.id))
                let pulledWorkouts = parseScheduledWorkouts(json["scheduled_workouts"] as? [[String: Any]] ?? [])
                let pulledRaces = parseScheduledRaces(json["scheduled_races"] as? [[String: Any]] ?? [])
                let pulledStatuses = parseDayStatuses(json["day_statuses"] as? [[String: Any]] ?? [])

                store.applyCloudSyncedCalendar(
                    workouts: pulledWorkouts,
                    races: pulledRaces,
                    dayStatuses: pulledStatuses
                )

                let newlyAddedRunSwim = pulledWorkouts.filter {
                    !existingIDs.contains($0.id) && $0.supportsAppleFitnessWatchSync && !$0.isSyncedToAppleFitness
                }
                if !newlyAddedRunSwim.isEmpty {
                    let watchCount = await store.syncRunAndSwimWorkoutsToAppleFitness(newlyAddedRunSwim)
                    lastSyncSummary = watchCount > 0
                        ? "Pulled AI updates & sent \(watchCount) workout(s) to Apple Watch"
                        : "Pulled newer AI updates from Remote MCP"
                } else {
                    lastSyncSummary = "Pulled newer AI updates from Remote MCP"
                }
            } else {
                lastSyncSummary = "Synced profile, activities & calendar"
            }

            self.lastSyncedRevision = newRev
            self.lastSyncedAt = Date()
        } catch {
            lastError = error.localizedDescription
        }
    }

    /// Reverts a specific AI write on the Remote Cloud MCP server and pulls the restored calendar back to this device.
    public func undoRemoteAIWrite(writeID: String, store: TriFlowStore) async -> Bool {
        guard isConfigured, let url = URL(string: "\(normalizedBaseURL)/api/v1/undo") else {
            return false
        }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 20
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("Bearer \(normalizedToken)", forHTTPHeaderField: "Authorization")
        req.httpBody = try? JSONSerialization.data(withJSONObject: ["write_id": writeID])

        do {
            let (data, response) = try await URLSession.shared.data(for: req)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                let errObj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
                lastError = (errObj?["error"] as? String) ?? "Remote Undo failed."
                return false
            }
            await sync(store: store, forceLocalCalendar: false)
            return true
        } catch {
            lastError = error.localizedDescription
            return false
        }
    }

    // MARK: - Payload Builders & Parsers

    private func buildSyncPayload(store: TriFlowStore, forceLocalCalendar: Bool) -> [String: Any] {
        let s = store.settings
        let t = s.weeklyTargets
        let iso = ISO8601DateFormatter()

        let profile: [String: Any] = [
            "name": s.fullName,
            "ftp_watts": s.ftpWatts,
            "max_heart_rate_bpm": s.maxHeartRate,
            "weight_kg": round(s.weightKg * 10) / 10,
            "height_cm": round(s.heightCm * 10) / 10,
            "unit_system": s.unitSystem.rawValue,
            "weekly_targets": [
                "lifting": t.strengthSessionsPerWeek,
                "swimming": t.swimSessionsPerWeek,
                "running": t.runSessionsPerWeek,
                "cycling": t.bikeSessionsPerWeek,
                "enabled_support_disciplines": t.enabledSupportDisciplines.map(\.rawValue)
            ]
        ]

        let deduped = MultiSportSession.deduplicated(store.healthWorkouts + store.stravaWorkouts + store.manualSessions)
        let recentActivities: [[String: Any]] = deduped.prefix(80).map { a in
            var dict: [String: Any] = [
                "id": a.id.uuidString,
                "date": CalendarDayKey.key(for: a.startDate),
                "start_iso": iso.string(from: a.startDate),
                "discipline": a.discipline.rawValue,
                "title": a.title,
                "duration_minutes": Int((a.durationSeconds / 60.0).rounded()),
                "source": a.source
            ]
            if let dist = a.distanceMeters { dict["distance_meters"] = Int(dist.rounded()) }
            if let kcal = a.activeCalories { dict["active_calories"] = Int(kcal.rounded()) }
            if let hr = a.averageHeartRateBPM { dict["avg_hr_bpm"] = hr }
            if let watts = a.averagePowerWatts { dict["avg_power_watts"] = watts }
            if let effort = a.effortScore { dict["effort_score"] = effort }
            return dict
        }

        let scheduledWorkouts: [[String: Any]] = store.scheduledWorkouts.map { w in
            var dict: [String: Any] = [
                "id": w.id.uuidString,
                "dayKey": w.dayKey,
                "discipline": w.discipline.rawValue,
                "title": w.title,
                "plannedDurationMinutes": w.plannedDurationMinutes,
                "targetIntensityLabel": w.targetIntensityLabel,
                "notes": w.notes,
                "sourceAI": w.sourceAI,
                "isCompleted": w.isCompleted,
                "isSyncedToAppleFitness": w.isSyncedToAppleFitness
            ]
            if let watts = w.targetPowerWatts { dict["targetPowerWatts"] = watts }
            if let dist = w.plannedDistanceMeters { dict["plannedDistanceMeters"] = dist }
            if let indoor = w.isIndoor { dict["isIndoor"] = indoor }
            return dict
        }

        let scheduledRaces: [[String: Any]] = store.scheduledRaces.map { r in
            [
                "id": r.id.uuidString,
                "dayKey": r.dayKey,
                "name": r.name,
                "category": r.category.rawValue,
                "priority": r.priority,
                "location": r.location,
                "goalTime": r.goalTime,
                "notes": r.notes
            ]
        }

        let dayStatuses: [[String: Any]] = store.calendarDayStatuses.values
            .sorted { $0.dayKey < $1.dayKey }
            .map { st in
                [
                    "dayKey": st.dayKey,
                    "reasons": st.reasons.map(\.rawValue),
                    "note": st.note
                ]
            }

        return [
            "last_synced_revision": lastSyncedRevision,
            "force_local_calendar": forceLocalCalendar,
            "profile": profile,
            "recent_activities": recentActivities,
            "scheduled_workouts": scheduledWorkouts,
            "scheduled_races": scheduledRaces,
            "day_statuses": dayStatuses
        ]
    }

    private func parseRemoteAIWrites(_ list: [[String: Any]]) -> [RemoteAIWriteSummary] {
        let isoFrac = ISO8601DateFormatter()
        isoFrac.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let isoBasic = ISO8601DateFormatter()

        return list.compactMap { item in
            guard let id = item["write_id"] as? String else { return nil }
            let tsString = (item["timestamp"] as? String) ?? ""
            let ts = isoFrac.date(from: tsString) ?? isoBasic.date(from: tsString) ?? Date()
            return RemoteAIWriteSummary(
                id: id,
                timestamp: ts,
                source: (item["source"] as? String) ?? "Remote MCP",
                action: (item["action"] as? String) ?? "write",
                summary: (item["summary"] as? String) ?? "AI Calendar Update",
                isUndone: (item["is_undone"] as? Bool) ?? false
            )
        }
    }

    private func parseScheduledWorkouts(_ list: [[String: Any]]) -> [ScheduledWorkout] {
        return list.compactMap { item -> ScheduledWorkout? in
            let dayKey = ((item["dayKey"] as? String) ?? (item["date"] as? String) ?? "").prefix(10)
            guard !dayKey.isEmpty, CalendarDayKey.date(from: String(dayKey)) != nil else { return nil }
            let rawDisc = ((item["discipline"] as? String) ?? "cycling").lowercased()
            let discipline = TrainingDiscipline(rawValue: rawDisc) ?? mapFlexibleDiscipline(rawDisc)
            let idStr = (item["id"] as? String) ?? ""
            let id = UUID(uuidString: idStr) ?? UUID()
            let title = (item["title"] as? String) ?? "\(discipline.displayName) Session"
            let duration = (item["plannedDurationMinutes"] as? Int) ?? (item["duration_minutes"] as? Int) ?? 45
            let watts = (item["targetPowerWatts"] as? Int) ?? (item["target_watts"] as? Int)
            let intensity = (item["targetIntensityLabel"] as? String) ?? (item["intensity"] as? String) ?? ""
            let notes = (item["notes"] as? String) ?? ""
            let sourceAI = (item["sourceAI"] as? String) ?? (item["source"] as? String) ?? "Remote MCP"
            let isCompleted = (item["isCompleted"] as? Bool) ?? (item["completed"] as? Bool) ?? false
            let isIndoor = (item["isIndoor"] as? Bool) ?? (item["indoor"] as? Bool)
            let distMeters = (item["plannedDistanceMeters"] as? Double) ?? (item["distance_meters"] as? Double)
            let isSyncedWatch = (item["isSyncedToAppleFitness"] as? Bool) ?? (item["synced_to_apple_watch"] as? Bool) ?? false

            var intervalBlocks: [PlannedIntervalBlock]? = nil
            if let intervalsObj = item["intervals"] as? [String: Any],
               let rawJSON = try? JSONSerialization.data(withJSONObject: ["workouts": [["date": String(dayKey), "discipline": discipline.rawValue, "title": title, "duration_minutes": duration, "intervals": intervalsObj]]]),
               let rawStr = String(data: rawJSON, encoding: .utf8),
               let parsed = try? AIScheduleImporter.parse(rawText: rawStr) {
                intervalBlocks = parsed.workouts.first?.intervalBlocks
            }

            return ScheduledWorkout(
                id: id,
                dayKey: String(dayKey),
                discipline: discipline,
                title: title,
                plannedDurationMinutes: duration,
                targetPowerWatts: watts,
                targetIntensityLabel: intensity,
                notes: notes,
                sourceAI: sourceAI,
                isCompleted: isCompleted,
                isIndoor: isIndoor,
                plannedDistanceMeters: distMeters,
                intervalBlocks: intervalBlocks,
                syncedToAppleFitnessAt: isSyncedWatch ? Date() : nil
            )
        }.sorted { $0.dayKey < $1.dayKey }
    }

    private func parseScheduledRaces(_ list: [[String: Any]]) -> [ScheduledRace] {
        return list.compactMap { item -> ScheduledRace? in
            let dayKey = ((item["dayKey"] as? String) ?? (item["date"] as? String) ?? "").prefix(10)
            guard !dayKey.isEmpty, CalendarDayKey.date(from: String(dayKey)) != nil else { return nil }
            let id = UUID(uuidString: (item["id"] as? String) ?? "") ?? UUID()
            let rawCat = (item["category"] as? String) ?? "Olympic Triathlon"
            let category = RaceCategory(rawValue: rawCat) ?? .olympicTri
            let name = (item["name"] as? String) ?? category.rawValue
            let priority = (item["priority"] as? String) ?? "A"
            let location = (item["location"] as? String) ?? ""
            let goalTime = (item["goalTime"] as? String) ?? (item["goal_time"] as? String) ?? ""
            let notes = (item["notes"] as? String) ?? ""
            return ScheduledRace(
                id: id,
                dayKey: String(dayKey),
                name: name,
                category: category,
                priority: priority,
                location: location,
                goalTime: goalTime,
                notes: notes
            )
        }.sorted { $0.dayKey < $1.dayKey }
    }

    private func parseDayStatuses(_ list: [[String: Any]]) -> [String: CalendarDayStatus] {
        var result: [String: CalendarDayStatus] = [:]
        for item in list {
            let dayKey = String(((item["dayKey"] as? String) ?? (item["date"] as? String) ?? "").prefix(10))
            guard !dayKey.isEmpty, CalendarDayKey.date(from: dayKey) != nil else { continue }
            let rawReasons = (item["reasons"] as? [String]) ?? []
            let reasons = rawReasons.compactMap { MissedDayReason.fromFlexibleString($0) }
            let note = (item["note"] as? String) ?? ""
            if !reasons.isEmpty || !note.isEmpty {
                result[dayKey] = CalendarDayStatus(dayKey: dayKey, reasons: reasons, note: note)
            }
        }
        return result
    }

    private func mapFlexibleDiscipline(_ s: String) -> TrainingDiscipline {
        if s.contains("cycl") || s.contains("bike") || s.contains("ride") { return .cycling }
        if s.contains("run") { return .running }
        if s.contains("swim") { return .swimming }
        if s.contains("lift") || s.contains("strength") { return .lifting }
        if s.contains("physical") || s == "pt" { return .physicalTherapy }
        if s.contains("mobil") { return .mobility }
        if s.contains("pilates") { return .pilates }
        if s.contains("yoga") { return .yoga }
        if s.contains("core") { return .coreStability }
        if s.contains("hike") || s.contains("hik") { return .hiking }
        if s.contains("walk") { return .walking }
        return .cycling
    }
}
