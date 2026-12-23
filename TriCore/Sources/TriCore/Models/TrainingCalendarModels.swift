import Foundation

/// Canonical local-date helper (`YYYY-MM-DD`) so past and future calendar entries stay anchored to the athlete's local day.
public enum CalendarDayKey {
    public static func key(for date: Date, calendar: Calendar = .current) -> String {
        let comps = calendar.dateComponents([.year, .month, .day], from: date)
        let y = comps.year ?? 2026
        let m = comps.month ?? 1
        let d = comps.day ?? 1
        return String(format: "%04d-%02d-%02d", y, m, d)
    }

    public static func date(from key: String, calendar: Calendar = .current) -> Date? {
        let parts = key.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: "-")
        guard parts.count == 3,
              let y = Int(parts[0]),
              let m = Int(parts[1]),
              let d = Int(parts[2]) else {
            return nil
        }
        var comps = DateComponents()
        comps.year = y
        comps.month = m
        comps.day = d
        comps.hour = 12
        comps.minute = 0
        return calendar.date(from: comps)
    }
}

/// Reasons an athlete can mark any past or future calendar day as missed or intentionally off.
public enum MissedDayReason: String, Codable, CaseIterable, Identifiable, Sendable {
    case vacation = "vacation"
    case sick = "sick"
    case burntOut = "burnt_out"
    case restDay = "rest_day"
    case injuryRecovery = "injury_recovery"
    case travelWork = "travel_work"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .vacation: return "Vacation"
        case .sick: return "Sick"
        case .burntOut: return "Not Feeling It / Burnt Out"
        case .restDay: return "Rest Day"
        case .injuryRecovery: return "Injury / Recovery"
        case .travelWork: return "Travel / Busy"
        }
    }

    public var shortLabel: String {
        switch self {
        case .vacation: return "Vacation"
        case .sick: return "Sick"
        case .burntOut: return "Burnt Out"
        case .restDay: return "Rest"
        case .injuryRecovery: return "Recovery"
        case .travelWork: return "Busy"
        }
    }

    public var systemImage: String {
        switch self {
        case .vacation: return "airplane"
        case .sick: return "cross.case.fill"
        case .burntOut: return "battery.25percent"
        case .restDay: return "bed.double.fill"
        case .injuryRecovery: return "bandage.fill"
        case .travelWork: return "briefcase.fill"
        }
    }

    public var badgeHexColor: String {
        switch self {
        case .vacation: return "#38BDF8"
        case .sick: return "#F43F5E"
        case .burntOut: return "#F97316"
        case .restDay: return "#A78BFA"
        case .injuryRecovery: return "#FACC15"
        case .travelWork: return "#94A3B8"
        }
    }

    public static func fromFlexibleString(_ raw: String) -> MissedDayReason? {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if s.contains("vacat") || s.contains("holiday") || s.contains("trip") { return .vacation }
        if s.contains("sick") || s.contains("ill") || s.contains("cold") || s.contains("flu") { return .sick }
        if s.contains("burn") || s.contains("feel") || s.contains("fatigue") || s.contains("tired") || s.contains("mental") { return .burntOut }
        if s.contains("rest") || s.contains("off") { return .restDay }
        if s.contains("injur") || s.contains("recover") || s.contains("sore") { return .injuryRecovery }
        if s.contains("travel") || s.contains("work") || s.contains("busy") { return .travelWork }
        return MissedDayReason(rawValue: s)
    }
}

/// Stored status for a calendar day marked as missed / off (past or future),
/// supporting multiple selected reasons (e.g., Sick + Vacation + Busy) and custom reasoning notes.
public struct CalendarDayStatus: Identifiable, Codable, Equatable, Sendable {
    public var id: String { dayKey }
    public var dayKey: String
    public var reasons: [MissedDayReason]
    public var note: String
    public var updatedAt: Date

    public init(
        dayKey: String,
        reasons: [MissedDayReason],
        note: String = "",
        updatedAt: Date = Date()
    ) {
        self.dayKey = dayKey
        var seen = Set<MissedDayReason>()
        self.reasons = reasons.filter { seen.insert($0).inserted }
        self.note = note
        self.updatedAt = updatedAt
    }

    public init(
        dayKey: String,
        reason: MissedDayReason,
        note: String = "",
        updatedAt: Date = Date()
    ) {
        self.init(dayKey: dayKey, reasons: [reason], note: note, updatedAt: updatedAt)
    }

    public var primaryReason: MissedDayReason? {
        reasons.first
    }

    /// Backwards-compatible accessor returning the first selected reason (or `.restDay` when only a custom note is provided).
    public var reason: MissedDayReason {
        reasons.first ?? .restDay
    }

    public var summaryLabel: String {
        if reasons.isEmpty {
            return note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Marked Day" : "Custom Note"
        }
        return reasons.map(\.displayName).joined(separator: " + ")
    }

    public var shortSummaryLabel: String {
        if reasons.isEmpty { return "Note" }
        return reasons.map(\.shortLabel).joined(separator: " • ")
    }

    public var date: Date {
        CalendarDayKey.date(from: dayKey) ?? updatedAt
    }

    private enum CodingKeys: String, CodingKey {
        case dayKey, reasons, reason, note, updatedAt
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.dayKey = try c.decode(String.self, forKey: .dayKey)
        if let multi = try c.decodeIfPresent([MissedDayReason].self, forKey: .reasons) {
            var seen = Set<MissedDayReason>()
            self.reasons = multi.filter { seen.insert($0).inserted }
        } else if let single = try c.decodeIfPresent(MissedDayReason.self, forKey: .reason) {
            self.reasons = [single]
        } else {
            self.reasons = []
        }
        self.note = try c.decodeIfPresent(String.self, forKey: .note) ?? ""
        self.updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? Date()
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(dayKey, forKey: .dayKey)
        try c.encode(reasons, forKey: .reasons)
        try c.encode(note, forKey: .note)
        try c.encode(updatedAt, forKey: .updatedAt)
    }
}

/// Race event category for triathlon, running, cycling, or open-water race scheduling.
public enum RaceCategory: String, Codable, CaseIterable, Identifiable, Sendable {
    case sprintTri = "Sprint Triathlon"
    case olympicTri = "Olympic Triathlon"
    case halfIronman = "70.3 / Half Ironman"
    case fullIronman = "140.6 / Full Ironman"
    case runningRace = "Running Race (5K / 10K / Half / Marathon)"
    case cyclingEvent = "Cycling Race / Gran Fondo"
    case swimEvent = "Open Water Swim"
    case other = "Other Race / Event"

    public var id: String { rawValue }

    public var shortLabel: String {
        switch self {
        case .sprintTri: return "Sprint Tri"
        case .olympicTri: return "Olympic Tri"
        case .halfIronman: return "70.3 Tri"
        case .fullIronman: return "140.6 Tri"
        case .runningRace: return "Run Race"
        case .cyclingEvent: return "Bike Race"
        case .swimEvent: return "Swim Race"
        case .other: return "Race"
        }
    }

    public var systemImage: String {
        switch self {
        case .sprintTri, .olympicTri, .halfIronman, .fullIronman: return "flag.checkered.2.crossed"
        case .runningRace: return "figure.run"
        case .cyclingEvent: return "bicycle"
        case .swimEvent: return "figure.open.water.swim"
        case .other: return "trophy.fill"
        }
    }
}

/// An upcoming (or completed) target race on the athlete's calendar, e.g. April 25, 2027.
public struct ScheduledRace: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var dayKey: String
    public var name: String
    public var category: RaceCategory
    public var priority: String // "A", "B", or "C"
    public var location: String
    public var goalTime: String
    public var notes: String

    public init(
        id: UUID = UUID(),
        dayKey: String,
        name: String,
        category: RaceCategory = .olympicTri,
        priority: String = "A",
        location: String = "",
        goalTime: String = "",
        notes: String = ""
    ) {
        self.id = id
        self.dayKey = dayKey
        self.name = name
        self.category = category
        self.priority = priority
        self.location = location
        self.goalTime = goalTime
        self.notes = notes
    }

    public var date: Date {
        CalendarDayKey.date(from: dayKey) ?? Date()
    }

    public func daysUntil(from referenceDate: Date = Date(), calendar: Calendar = .current) -> Int {
        let startRef = calendar.startOfDay(for: referenceDate)
        let startRace = calendar.startOfDay(for: date)
        return calendar.dateComponents([.day], from: startRef, to: startRace).day ?? 0
    }
}

/// A planned workout scheduled on any future (or current) date, either manually or imported from an external AI coach.
public struct ScheduledWorkout: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var dayKey: String
    public var discipline: TrainingDiscipline
    public var title: String
    public var plannedDurationMinutes: Int
    public var targetPowerWatts: Int?
    public var targetIntensityLabel: String
    public var notes: String
    public var sourceAI: String
    public var isCompleted: Bool
    public var steps: [WorkoutStep]?

    public init(
        id: UUID = UUID(),
        dayKey: String,
        discipline: TrainingDiscipline,
        title: String,
        plannedDurationMinutes: Int,
        targetPowerWatts: Int? = nil,
        targetIntensityLabel: String = "",
        notes: String = "",
        sourceAI: String = "Manual",
        isCompleted: Bool = false,
        steps: [WorkoutStep]? = nil
    ) {
        self.id = id
        self.dayKey = dayKey
        self.discipline = discipline
        self.title = title
        self.plannedDurationMinutes = max(5, plannedDurationMinutes)
        self.targetPowerWatts = targetPowerWatts
        self.targetIntensityLabel = targetIntensityLabel
        self.notes = notes
        self.sourceAI = sourceAI
        self.isCompleted = isCompleted
        self.steps = steps
    }

    public var date: Date {
        CalendarDayKey.date(from: dayKey) ?? Date()
    }

    /// Converts a scheduled cycling session into a playable `StructuredWorkout` for the Wahoo KICKR CORE II.
    public func toStructuredCyclingWorkout(ftpWatts: Int) -> StructuredWorkout {
        let safeFTP = max(80, ftpWatts)
        if let customSteps = steps, !customSteps.isEmpty {
            return StructuredWorkout(
                title: title,
                author: sourceAI,
                description: notes.isEmpty ? "Scheduled via \(sourceAI)" : notes,
                steps: customSteps
            )
        }
        let targetW = targetPowerWatts ?? Int(Double(safeFTP) * 0.78)
        let pct = max(0.45, min(1.30, Double(targetW) / Double(safeFTP)))
        let totalSecs = TimeInterval(max(600, plannedDurationMinutes * 60))
        let warmupSecs = min(480.0, totalSecs / 6.0)
        let cooldownSecs = min(300.0, totalSecs / 8.0)
        let mainSecs = max(300.0, totalSecs - warmupSecs - cooldownSecs)
        return StructuredWorkout(
            title: title,
            author: sourceAI,
            description: notes.isEmpty ? "Scheduled via \(sourceAI)" : notes,
            steps: [
                WorkoutStep(kind: .warmup, name: "Warm-up", durationSeconds: warmupSecs, startPowerFractionFTP: 0.52, endPowerFractionFTP: pct, targetCadenceRPM: 85),
                WorkoutStep(kind: .steady, name: targetIntensityLabel.isEmpty ? "Main Set" : targetIntensityLabel, durationSeconds: mainSecs, startPowerFractionFTP: pct, endPowerFractionFTP: pct, fixedWatts: targetPowerWatts, targetCadenceRPM: 88),
                WorkoutStep(kind: .cooldown, name: "Cool-down", durationSeconds: cooldownSecs, startPowerFractionFTP: pct * 0.85, endPowerFractionFTP: 0.48, targetCadenceRPM: 82)
            ]
        )
    }
}

/// Result of importing a plan generated by an external AI (Claude, ChatGPT, Gemini, etc.).
public struct AIScheduleImportResult: Equatable, Sendable {
    public var workouts: [ScheduledWorkout]
    public var dayStatuses: [CalendarDayStatus]
    public var sourceLabel: String

    public init(workouts: [ScheduledWorkout], dayStatuses: [CalendarDayStatus], sourceLabel: String) {
        self.workouts = workouts
        self.dayStatuses = dayStatuses
        self.sourceLabel = sourceLabel
    }
}

/// Context-aware prompt generator + tolerant JSON/deep-link importer so the athlete can schedule workouts
/// using ANY external AI of choice (Claude, ChatGPT, Gemini, Perplexity, etc.).
public enum AIScheduleImporter {
    public enum ImportError: Error, LocalizedError {
        case noJSONFound
        case invalidJSON(String)
        case emptySchedule

        public var errorDescription: String? {
            switch self {
            case .noJSONFound:
                return "Could not find a JSON schedule block. Paste the JSON response from your AI (markdown code fences are supported)."
            case .invalidJSON(let detail):
                return "Could not parse AI schedule JSON: \(detail)"
            case .emptySchedule:
                return "The imported JSON didn't contain any valid workouts or day statuses with YYYY-MM-DD dates."
            }
        }
    }

    /// Generates a copy-pasteable prompt tailored to the user's exact profile, weekly triathlon split,
    /// FTP, and already-marked Vacation/Sick/Rest days.
    public static func buildExternalAIPrompt(
        settings: AthleteSettings,
        startDate: Date = Date(),
        horizonDays: Int = 14,
        existingStatuses: [CalendarDayStatus] = [],
        upcomingRaces: [ScheduledRace] = [],
        goalNote: String = ""
    ) -> String {
        let cal = Calendar.current
        let startKey = CalendarDayKey.key(for: startDate, calendar: cal)
        let endDate = cal.date(byAdding: .day, value: max(1, horizonDays - 1), to: startDate) ?? startDate
        let endKey = CalendarDayKey.key(for: endDate, calendar: cal)
        let t = settings.weeklyTargets

        let relevantStatuses = existingStatuses
            .filter { $0.dayKey >= startKey && $0.dayKey <= endKey }
            .sorted { $0.dayKey < $1.dayKey }

        var blockedLines = ""
        if !relevantStatuses.isEmpty {
            blockedLines = "\nAlready marked days off / constraints:\n" + relevantStatuses.map {
                let extra = $0.note.isEmpty ? "" : " (\($0.note))"
                return "- \($0.dayKey): \($0.summaryLabel)\(extra)"
            }.joined(separator: "\n") + "\n"
        }

        let futureRaces = upcomingRaces
            .filter { $0.dayKey >= startKey }
            .sorted { $0.dayKey < $1.dayKey }
        var raceLines = ""
        if !futureRaces.isEmpty {
            raceLines = "\nUpcoming scheduled races:\n" + futureRaces.map { r in
                let days = r.daysUntil(from: startDate, calendar: cal)
                let loc = r.location.isEmpty ? "" : " • \(r.location)"
                let goal = r.goalTime.isEmpty ? "" : " • Goal: \(r.goalTime)"
                return "- \(r.dayKey) (\(days) days away): [Priority \(r.priority)] \(r.name) — \(r.category.rawValue)\(loc)\(goal)"
            }.joined(separator: "\n") + "\n"
        }

        let goalSection = goalNote.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? ""
            : "\nTraining focus / goal: \(goalNote.trimmingCharacters(in: .whitespacesAndNewlines))\n"

        let supportLine: String = {
            let enabled = t.enabledSupportDisciplines
            guard !enabled.isEmpty else { return "" }
            let parts = enabled.map { d -> String in
                let target = t.target(for: d)
                return target > 0 ? "\(target)× \(d.displayName)" : d.displayName
            }
            return "\n        - Recovery & Support disciplines tracked: \(parts.joined(separator: ", "))"
        }()

        return """
        Build a \(horizonDays)-day triathlon training schedule for me from \(startKey) to \(endKey) to import directly into my TriFlow app.

        Athlete Profile:
        - Cycling FTP: \(settings.ftpWatts) W (Wahoo KICKR CORE II smart trainer with ERG mode)
        - Max Heart Rate: \(settings.maxHeartRate) bpm
        - Weekly targets: \(t.strengthSessionsPerWeek)× Strength/Lifting, \(t.swimSessionsPerWeek)× Swim, \(t.runSessionsPerWeek)× Run, \(t.bikeSessionsPerWeek)× Bike\(supportLine)
        \(raceLines)\(blockedLines)\(goalSection)
        Return ONLY a JSON object inside a ```json``` block using this exact schema:
        ```json
        {
          "source_ai": "Claude / ChatGPT / Gemini",
          "workouts": [
            {
              "date": "\(startKey)",
              "discipline": "cycling",
              "title": "Sweet Spot 2×15m",
              "duration_minutes": 50,
              "target_watts": \(Int(Double(settings.ftpWatts) * 0.90)),
              "intensity": "Z3–Z4 Sweet Spot",
              "notes": "10m warmup, 2×15m @ 90% FTP w/ 5m spin, 5m cooldown"
            },
            {
              "date": "\(CalendarDayKey.key(for: cal.date(byAdding: .day, value: 1, to: startDate) ?? startDate, calendar: cal))",
              "discipline": "running",
              "title": "Easy Aerobic Run",
              "duration_minutes": 40,
              "intensity": "Z2 Easy",
              "notes": "Keep HR under \(Int(Double(settings.maxHeartRate) * 0.72)) bpm"
            }
          ],
          "day_statuses": [
            {
              "date": "\(CalendarDayKey.key(for: cal.date(byAdding: .day, value: 6, to: startDate) ?? startDate, calendar: cal))",
              "reasons": ["rest_day"],
              "note": "Full recovery & mobility"
            }
          ]
        }
        ```
        Allowed discipline values: "cycling", "running", "swimming", "lifting", "physical_therapy", "mobility", "pilates", "yoga", "core_stability", "walking_hiking".
        Allowed day_statuses reason values: "rest_day", "vacation", "sick", "burnt_out", "injury_recovery", "travel_work".
        """
    }

    /// Parses raw clipboard/pasted text from any external AI (with or without prose or ```json``` fences).
    public static func parse(rawText: String, defaultSource: String = "External AI") throws -> AIScheduleImportResult {
        let jsonString = extractJSONSubstring(from: rawText)
        guard !jsonString.isEmpty, let data = jsonString.data(using: .utf8) else {
            throw ImportError.noJSONFound
        }

        let rootObj: Any
        do {
            rootObj = try JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])
        } catch {
            throw ImportError.invalidJSON(error.localizedDescription)
        }

        var sourceLabel = defaultSource
        var workoutDicts: [[String: Any]] = []
        var statusDicts: [[String: Any]] = []

        if let dict = rootObj as? [String: Any] {
            if let src = (dict["source_ai"] as? String) ?? (dict["source"] as? String) ?? (dict["coach"] as? String),
               !src.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                sourceLabel = src.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            if let arr = (dict["workouts"] as? [[String: Any]]) ?? (dict["sessions"] as? [[String: Any]]) ?? (dict["schedule"] as? [[String: Any]]) {
                workoutDicts = arr
            }
            if let arr = (dict["day_statuses"] as? [[String: Any]]) ?? (dict["missed_days"] as? [[String: Any]]) ?? (dict["rest_days"] as? [[String: Any]]) {
                statusDicts = arr
            }
        } else if let arr = rootObj as? [[String: Any]] {
            workoutDicts = arr
        }

        var workouts: [ScheduledWorkout] = []
        var statuses: [CalendarDayStatus] = []

        for item in workoutDicts {
            guard let rawDate = (item["date"] as? String) ?? (item["day"] as? String),
                  let normalizedKey = normalizeDayKey(rawDate) else {
                continue
            }

            if let missedRaw = (item["missed_reason"] as? String) ?? (item["rest_reason"] as? String),
               let reason = MissedDayReason.fromFlexibleString(missedRaw) {
                let note = (item["note"] as? String) ?? (item["notes"] as? String) ?? ""
                statuses.append(CalendarDayStatus(dayKey: normalizedKey, reason: reason, note: note))
                continue
            }

            let rawDisc = (item["discipline"] as? String) ?? (item["sport"] as? String) ?? (item["type"] as? String) ?? "cycling"
            if rawDisc.lowercased().contains("rest") || rawDisc.lowercased() == "off" {
                let note = (item["notes"] as? String) ?? (item["title"] as? String) ?? "Scheduled rest day"
                statuses.append(CalendarDayStatus(dayKey: normalizedKey, reason: .restDay, note: note))
                continue
            }

            let discipline = parseDiscipline(rawDisc)
            let title = ((item["title"] as? String) ?? (item["name"] as? String) ?? "\(discipline.displayName) Session")
                .trimmingCharacters(in: .whitespacesAndNewlines)

            let durationMinutes: Int = {
                if let i = item["duration_minutes"] as? Int { return i }
                if let d = item["duration_minutes"] as? Double { return Int(d.rounded()) }
                if let i = item["durationMinutes"] as? Int { return i }
                if let i = item["duration"] as? Int { return i }
                return 45
            }()

            let targetWatts: Int? = {
                if let i = item["target_watts"] as? Int { return i }
                if let d = item["target_watts"] as? Double { return Int(d.rounded()) }
                if let i = item["targetWatts"] as? Int { return i }
                if let i = item["watts"] as? Int { return i }
                return nil
            }()

            let intensity = (item["intensity"] as? String)
                ?? (item["zone"] as? String)
                ?? (item["target_intensity"] as? String)
                ?? ""
            let notes = (item["notes"] as? String) ?? (item["description"] as? String) ?? ""
            let itemSource = (item["source_ai"] as? String) ?? sourceLabel

            workouts.append(
                ScheduledWorkout(
                    dayKey: normalizedKey,
                    discipline: discipline,
                    title: title.isEmpty ? "\(discipline.displayName) Session" : title,
                    plannedDurationMinutes: max(5, min(480, durationMinutes)),
                    targetPowerWatts: targetWatts,
                    targetIntensityLabel: intensity,
                    notes: notes,
                    sourceAI: itemSource
                )
            )
        }

        for item in statusDicts {
            guard let rawDate = (item["date"] as? String) ?? (item["day"] as? String),
                  let normalizedKey = normalizeDayKey(rawDate) else {
                continue
            }
            var parsedReasons: [MissedDayReason] = []
            if let arr = item["reasons"] as? [String] {
                parsedReasons = arr.compactMap { MissedDayReason.fromFlexibleString($0) }
            } else if let rawReason = (item["reason"] as? String) ?? (item["status"] as? String) {
                parsedReasons = rawReason
                    .split(whereSeparator: { $0 == "," || $0 == "/" || $0 == "+" })
                    .compactMap { MissedDayReason.fromFlexibleString(String($0)) }
            }
            let note = (item["note"] as? String) ?? (item["notes"] as? String) ?? ""
            if parsedReasons.isEmpty && note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                parsedReasons = [.restDay]
            }
            statuses.append(CalendarDayStatus(dayKey: normalizedKey, reasons: parsedReasons, note: note))
        }

        guard !workouts.isEmpty || !statuses.isEmpty else {
            throw ImportError.emptySchedule
        }

        return AIScheduleImportResult(
            workouts: workouts,
            dayStatuses: statuses,
            sourceLabel: sourceLabel
        )
    }

    /// Parses a `triflow://schedule?data=<base64url>` or `triflow://schedule?json=<url-encoded>` deep link.
    public static func parseDeepLink(_ url: URL) throws -> AIScheduleImportResult {
        guard let comps = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let items = comps.queryItems else {
            throw ImportError.noJSONFound
        }
        if let b64 = items.first(where: { $0.name == "data" })?.value {
            var padded = b64
                .replacingOccurrences(of: "-", with: "+")
                .replacingOccurrences(of: "_", with: "/")
            let rem = padded.count % 4
            if rem != 0 { padded += String(repeating: "=", count: 4 - rem) }
            if let decoded = Data(base64Encoded: padded),
               let text = String(data: decoded, encoding: .utf8) {
                return try parse(rawText: text, defaultSource: "AI Link")
            }
        }
        if let rawJSON = items.first(where: { $0.name == "json" })?.value {
            return try parse(rawText: rawJSON, defaultSource: "AI Link")
        }
        throw ImportError.noJSONFound
    }

    private static func normalizeDayKey(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let prefix = String(trimmed.prefix(10))
        guard CalendarDayKey.date(from: prefix) != nil else { return nil }
        return prefix
    }

    private static func parseDiscipline(_ raw: String) -> TrainingDiscipline {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if s.contains("phys") || s == "pt" || s.contains("rehab") || s.contains("therapy") { return .physicalTherapy }
        if s.contains("mobil") || s.contains("stretch") || s.contains("flexib") { return .mobility }
        if s.contains("pilat") { return .pilates }
        if s.contains("yoga") { return .yoga }
        if s.contains("core") || s.contains("stabil") { return .coreStability }
        if s.contains("walk") || s.contains("hik") { return .walkingHiking }
        if s.contains("swim") || s.contains("pool") { return .swimming }
        if s.contains("run") || s.contains("jog") || s.contains("track") { return .running }
        if s.contains("lift") || s.contains("strength") || s.contains("gym") || s.contains("weight") { return .lifting }
        return .cycling
    }

    private static func extractJSONSubstring(from text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        // Prefer fenced ```json ... ``` or ``` ... ``` block if present
        if let fenceStart = trimmed.range(of: "```") {
            let afterStart = trimmed[fenceStart.upperBound...]
            let contentStart: String.Index
            if let nl = afterStart.firstIndex(of: "\n") {
                contentStart = afterStart.index(after: nl)
            } else {
                contentStart = afterStart.startIndex
            }
            if let fenceEnd = trimmed[contentStart...].range(of: "```") {
                let candidate = String(trimmed[contentStart..<fenceEnd.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
                if candidate.hasPrefix("{") || candidate.hasPrefix("[") {
                    return candidate
                }
            }
        }

        // Otherwise slice from first '{' or '[' to last '}' or ']'
        let firstObj = trimmed.firstIndex(of: "{")
        let firstArr = trimmed.firstIndex(of: "[")
        let startIdx: String.Index?
        let closingChar: Character
        switch (firstObj, firstArr) {
        case let (o?, a?):
            if o < a { startIdx = o; closingChar = "}" } else { startIdx = a; closingChar = "]" }
        case let (o?, nil):
            startIdx = o; closingChar = "}"
        case let (nil, a?):
            startIdx = a; closingChar = "]"
        case (nil, nil):
            startIdx = nil; closingChar = "}"
        }
        guard let s = startIdx, let e = trimmed.lastIndex(of: closingChar), s <= e else {
            return ""
        }
        return String(trimmed[s...e])
    }
}
