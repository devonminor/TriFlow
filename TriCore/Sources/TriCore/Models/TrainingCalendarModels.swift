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

/// Race event category for triathlon, running (5K / 10K / Half / Marathon), cycling, or open-water race scheduling.
public enum RaceCategory: String, Codable, CaseIterable, Identifiable, Sendable {
    case sprintTri = "Sprint Triathlon"
    case olympicTri = "Olympic Triathlon"
    case halfIronman = "70.3 / Half Ironman"
    case fullIronman = "140.6 / Full Ironman"
    case run5K = "5K"
    case run10K = "10K"
    case halfMarathon = "Half Marathon"
    case marathon = "Marathon"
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
        case .run5K: return "5K"
        case .run10K: return "10K"
        case .halfMarathon: return "Half Marathon"
        case .marathon: return "Marathon"
        case .cyclingEvent: return "Bike Race"
        case .swimEvent: return "Swim Race"
        case .other: return "Race"
        }
    }

    public var systemImage: String {
        switch self {
        case .sprintTri, .olympicTri, .halfIronman, .fullIronman: return "flag.checkered.2.crossed"
        case .run5K, .run10K, .halfMarathon, .marathon: return "figure.run"
        case .cyclingEvent: return "bicycle"
        case .swimEvent: return "figure.open.water.swim"
        case .other: return "trophy.fill"
        }
    }

    public var runningDistanceKilometers: Double? {
        switch self {
        case .run5K: return 5.0
        case .run10K: return 10.0
        case .halfMarathon: return 21.0975
        case .marathon: return 42.195
        default: return nil
        }
    }

    /// Parses common goal-time strings (e.g. "Sub 2:00:00", "1:55:00", "24:30") and computes target pace for 5K/10K/Half/Marathon.
    public func targetPaceLabel(goalTime: String, unitSystem: UnitSystem) -> String? {
        guard let distKm = runningDistanceKilometers else { return nil }
        let cleaned = goalTime.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return nil }
        let digitsAndColons = cleaned.filter { $0.isNumber || $0 == ":" }
        let parts = digitsAndColons.split(separator: ":").compactMap { Int($0) }
        let totalSeconds: Double
        if parts.count == 3 {
            totalSeconds = Double(parts[0] * 3600 + parts[1] * 60 + parts[2])
        } else if parts.count == 2 {
            // For Marathon/Half Marathon, "2:00" means 2h 00m; for 5K/10K, "24:30" means 24m 30s
            if (self == .halfMarathon || self == .marathon) && parts[0] <= 7 {
                totalSeconds = Double(parts[0] * 3600 + parts[1] * 60)
            } else {
                totalSeconds = Double(parts[0] * 60 + parts[1])
            }
        } else {
            return nil
        }
        guard totalSeconds >= 600 && totalSeconds <= 36000 else { return nil }
        let distUnits = unitSystem == .imperial ? (distKm / 1.609344) : distKm
        let secPerUnit = Int((totalSeconds / distUnits).rounded())
        let m = secPerUnit / 60
        let s = secPerUnit % 60
        let suffix = unitSystem == .imperial ? "/mi" : "/km"
        return String(format: "%d:%02d %@", m, s, suffix)
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        if let exact = RaceCategory(rawValue: raw) {
            self = exact
            return
        }
        let lower = raw.lowercased()
        if lower.contains("half") && lower.contains("marathon") { self = .halfMarathon }
        else if lower.contains("marathon") && !lower.contains("5k") { self = .marathon }
        else if lower.contains("10k") { self = .run10K }
        else if lower.contains("5k") { self = .run5K }
        else if lower.contains("run") { self = .halfMarathon }
        else { self = .other }
    }
}

/// A checkable race-preparation item stored inside `ScheduledRace`.
public struct RaceChecklistItem: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var title: String
    public var isDone: Bool

    public init(id: UUID = UUID(), title: String, isDone: Bool = false) {
        self.id = id
        self.title = title
        self.isDone = isDone
    }

    public static let defaultItems: [RaceChecklistItem] = [
        RaceChecklistItem(title: "Confirm race registration & corral"),
        RaceChecklistItem(title: "Plan peak build & taper weeks"),
        RaceChecklistItem(title: "Test race-day nutrition & hydration"),
        RaceChecklistItem(title: "Bib & packet pickup"),
        RaceChecklistItem(title: "Prep race shoes, kit & Apple Watch")
    ]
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
    public var checklist: [RaceChecklistItem]?

    public init(
        id: UUID = UUID(),
        dayKey: String,
        name: String,
        category: RaceCategory = .olympicTri,
        priority: String = "A",
        location: String = "",
        goalTime: String = "",
        notes: String = "",
        checklist: [RaceChecklistItem]? = nil
    ) {
        self.id = id
        self.dayKey = dayKey
        self.name = name
        self.category = category
        self.priority = priority
        self.location = location
        self.goalTime = goalTime
        self.notes = notes
        self.checklist = checklist
    }

    public var date: Date {
        CalendarDayKey.date(from: dayKey) ?? Date()
    }

    public var effectiveChecklist: [RaceChecklistItem] {
        if let checklist, !checklist.isEmpty { return checklist }
        return RaceChecklistItem.defaultItems
    }

    public func daysUntil(from referenceDate: Date = Date(), calendar: Calendar = .current) -> Int {
        let startRef = calendar.startOfDay(for: referenceDate)
        let startRace = calendar.startOfDay(for: date)
        return calendar.dateComponents([.day], from: startRef, to: startRace).day ?? 0
    }

    public func formattedCompactCountdown(
        format: RaceCountdownFormat,
        from referenceDate: Date = Date(),
        calendar: Calendar = .current
    ) -> String {
        format.formattedCompact(from: referenceDate, to: date, calendar: calendar)
    }

    public func formattedExpandedCountdown(
        format: RaceCountdownFormat,
        from referenceDate: Date = Date(),
        calendar: Calendar = .current
    ) -> (primary: String, subtitle: String) {
        format.formattedExpanded(from: referenceDate, to: date, calendar: calendar)
    }

    public func trainingPhaseLabel(from referenceDate: Date = Date()) -> String {
        let days = daysUntil(from: referenceDate)
        if days < 0 { return "Completed" }
        if days == 0 { return "Race Day!" }
        if days <= 7 { return "Race Week" }
        if days <= 21 { return "Taper" }
        if days <= 49 { return "Peak Phase" }
        if days <= 98 { return "Build Phase" }
        return "Base Build"
    }
}

/// A single structured interval step for Running or Swimming plans (exported directly to Apple Watch via WorkoutKit).
public struct PlannedWorkoutStep: Identifiable, Codable, Equatable, Sendable {
    public enum Kind: String, Codable, CaseIterable, Sendable {
        case warmup
        case work
        case recovery
        case cooldown
    }

    public enum GoalType: String, Codable, CaseIterable, Sendable {
        case time
        case distance
        case open
    }

    public var id: UUID
    public var kind: Kind
    public var name: String
    public var goalType: GoalType
    /// Duration in seconds when `goalType == .time`, or distance in meters when `goalType == .distance`.
    public var goalValue: Double
    /// Optional target Heart Rate Zone (1...5) used for Apple Watch running alerts.
    public var targetHRZone: Int?

    public init(
        id: UUID = UUID(),
        kind: Kind,
        name: String = "",
        goalType: GoalType,
        goalValue: Double = 0,
        targetHRZone: Int? = nil
    ) {
        self.id = id
        self.kind = kind
        self.name = name
        self.goalType = goalType
        self.goalValue = max(0, goalValue)
        self.targetHRZone = targetHRZone.map { min(5, max(1, $0)) }
    }

    public func formattedGoal(unitSystem: UnitSystem, isSwimming: Bool) -> String {
        switch goalType {
        case .open:
            return "Open"
        case .time:
            let totalSec = Int(goalValue.rounded())
            if totalSec >= 60 {
                let mins = totalSec / 60
                let rem = totalSec % 60
                return rem == 0 ? "\(mins)m" : "\(mins)m \(rem)s"
            }
            return "\(totalSec)s"
        case .distance:
            if isSwimming {
                if unitSystem == .imperial {
                    let yards = Int((goalValue * 1.0936133).rounded())
                    return "\(yards) yd"
                } else {
                    return "\(Int(goalValue.rounded())) m"
                }
            } else {
                if unitSystem == .imperial {
                    let miles = goalValue / 1609.344
                    if miles >= 0.25 {
                        return String(format: "%.2g mi", (miles * 100).rounded() / 100)
                    } else {
                        return "\(Int(goalValue.rounded())) m"
                    }
                } else {
                    if goalValue >= 1000 {
                        let km = goalValue / 1000.0
                        return String(format: "%.2g km", (km * 100).rounded() / 100)
                    } else {
                        return "\(Int(goalValue.rounded())) m"
                    }
                }
            }
        }
    }
}

/// A repeatable block of work / recovery steps (or a single warmup / cooldown block) for Apple Watch structured workouts.
public struct PlannedIntervalBlock: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var iterations: Int
    public var steps: [PlannedWorkoutStep]

    public init(
        id: UUID = UUID(),
        iterations: Int = 1,
        steps: [PlannedWorkoutStep]
    ) {
        self.id = id
        self.iterations = max(1, iterations)
        self.steps = steps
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
    /// Optional indoor/outdoor hint (`true` for Pool Swim / Treadmill Run; `false` for Outdoor Run / Open Water Swim).
    public var isIndoor: Bool?
    /// Optional total planned distance in meters (e.g., 1800 yd pool swim or 5 mi run).
    public var plannedDistanceMeters: Double?
    /// Optional structured interval blocks for Running / Swimming plans synced to Apple Watch Workout app via WorkoutKit.
    public var intervalBlocks: [PlannedIntervalBlock]?
    /// Timestamp when this workout was pushed to Apple Fitness / Apple Watch via WorkoutKit.
    public var syncedToAppleFitnessAt: Date?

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
        steps: [WorkoutStep]? = nil,
        isIndoor: Bool? = nil,
        plannedDistanceMeters: Double? = nil,
        intervalBlocks: [PlannedIntervalBlock]? = nil,
        syncedToAppleFitnessAt: Date? = nil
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
        self.isIndoor = isIndoor
        self.plannedDistanceMeters = plannedDistanceMeters
        self.intervalBlocks = intervalBlocks
        self.syncedToAppleFitnessAt = syncedToAppleFitnessAt
    }

    public var date: Date {
        CalendarDayKey.date(from: dayKey) ?? Date()
    }

    /// Running and Swimming plans can be sent directly to the Apple Watch Workout app (Apple Fitness) via WorkoutKit.
    public var supportsAppleFitnessWatchSync: Bool {
        discipline == .running || discipline == .swimming
    }

    public var isSyncedToAppleFitness: Bool {
        syncedToAppleFitnessAt != nil
    }

    public var effectiveIsIndoor: Bool {
        if let isIndoor { return isIndoor }
        return discipline == .swimming // Pool swimming by default; outdoor running by default
    }

    /// Human-readable 1-line summary of structured intervals (e.g., "10m WU • 5× (4m / 2m) • 5m CD").
    public func intervalSummary(unitSystem: UnitSystem) -> String? {
        guard let blocks = intervalBlocks, !blocks.isEmpty else { return nil }
        let isSwim = (discipline == .swimming)
        let parts: [String] = blocks.compactMap { block in
            guard !block.steps.isEmpty else { return nil }
            if block.iterations == 1, block.steps.count == 1, let single = block.steps.first {
                let goalStr = single.formattedGoal(unitSystem: unitSystem, isSwimming: isSwim)
                let label: String
                switch single.kind {
                case .warmup: label = "WU"
                case .cooldown: label = "CD"
                case .work: label = single.name.isEmpty ? "Main" : single.name
                case .recovery: label = "Rest"
                }
                let zoneStr = single.targetHRZone.map { " Z\($0)" } ?? ""
                return "\(goalStr) \(label)\(zoneStr)"
            }
            let stepStrs = block.steps.map { step -> String in
                let g = step.formattedGoal(unitSystem: unitSystem, isSwimming: isSwim)
                let z = step.targetHRZone.map { " Z\($0)" } ?? ""
                return "\(g)\(z)"
            }
            let joined = stepStrs.joined(separator: " / ")
            return block.iterations > 1 ? "\(block.iterations)× (\(joined))" : joined
        }
        return parts.isEmpty ? nil : parts.joined(separator: " • ")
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

        let dayPlus1 = CalendarDayKey.key(for: cal.date(byAdding: .day, value: 1, to: startDate) ?? startDate, calendar: cal)
        let dayPlus2 = CalendarDayKey.key(for: cal.date(byAdding: .day, value: 2, to: startDate) ?? startDate, calendar: cal)
        let dayPlus6 = CalendarDayKey.key(for: cal.date(byAdding: .day, value: 6, to: startDate) ?? startDate, calendar: cal)

        return """
        Build a \(horizonDays)-day triathlon training schedule for me from \(startKey) to \(endKey) to import directly into my TriFlow app.

        How I train with TriFlow:
        - Cycling workouts run directly in TriFlow on my Wahoo KICKR CORE II smart trainer (ERG mode, FTP: \(settings.ftpWatts) W).
        - Running & Swimming workouts sync directly from TriFlow to Apple Fitness / Apple Watch Workout app (WorkoutKit) so I can execute structured intervals on my Apple Watch. Include structured `intervals` for runs and pool swims whenever helpful!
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
              "date": "\(dayPlus1)",
              "discipline": "running",
              "title": "Threshold Cruise Intervals",
              "duration_minutes": 45,
              "indoor": false,
              "intensity": "Z4 Threshold",
              "notes": "Syncs to Apple Watch Workout app",
              "intervals": {
                "warmup": { "duration_minutes": 10, "hr_zone": 2 },
                "blocks": [
                  {
                    "iterations": 4,
                    "steps": [
                      { "kind": "work", "name": "Tempo", "duration_minutes": 5, "hr_zone": 4 },
                      { "kind": "recovery", "name": "Easy Jog", "duration_minutes": 2, "hr_zone": 2 }
                    ]
                  }
                ],
                "cooldown": { "duration_minutes": 7, "hr_zone": 1 }
              }
            },
            {
              "date": "\(dayPlus2)",
              "discipline": "swimming",
              "title": "Aerobic 100s Pool Set",
              "duration_minutes": 40,
              "indoor": true,
              "distance_yards": 1800,
              "intensity": "Z2–Z3 Aerobic",
              "notes": "Syncs to Apple Watch Pool Swim",
              "intervals": {
                "warmup": { "distance_yards": 400 },
                "blocks": [
                  {
                    "iterations": 10,
                    "steps": [
                      { "kind": "work", "name": "Steady Free", "distance_yards": 100 },
                      { "kind": "recovery", "name": "Wall Rest", "duration_seconds": 20 }
                    ]
                  }
                ],
                "cooldown": { "distance_yards": 400 }
              }
            }
          ],
          "day_statuses": [
            {
              "date": "\(dayPlus6)",
              "reasons": ["rest_day"],
              "note": "Full recovery & mobility"
            }
          ]
        }
        ```
        Allowed discipline values: "cycling", "running", "swimming", "lifting", "physical_therapy", "mobility", "pilates", "yoga", "core_stability", "walking", "hiking".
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

            let isIndoor: Bool? = (item["indoor"] as? Bool) ?? (item["is_indoor"] as? Bool) ?? (item["isIndoor"] as? Bool)
            let plannedDistanceMeters = parseDistanceMeters(from: item)
            let intervalBlocks = parseIntervalBlocks(from: item)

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
                    sourceAI: itemSource,
                    isIndoor: isIndoor,
                    plannedDistanceMeters: plannedDistanceMeters,
                    intervalBlocks: intervalBlocks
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
        if s.contains("hik") { return .hiking }
        if s.contains("walk") { return .walking }
        if s.contains("swim") || s.contains("pool") { return .swimming }
        if s.contains("run") || s.contains("jog") || s.contains("track") { return .running }
        if s.contains("lift") || s.contains("strength") || s.contains("gym") || s.contains("weight") { return .lifting }
        return .cycling
    }

    private static func parseDouble(_ value: Any?) -> Double? {
        if let d = value as? Double { return d }
        if let i = value as? Int { return Double(i) }
        if let s = value as? String { return Double(s.trimmingCharacters(in: .whitespacesAndNewlines)) }
        return nil
    }

    private static func parseInt(_ value: Any?) -> Int? {
        if let i = value as? Int { return i }
        if let d = value as? Double { return Int(d.rounded()) }
        if let s = value as? String { return Int(s.trimmingCharacters(in: .whitespacesAndNewlines)) }
        return nil
    }

    private static func parseDistanceMeters(from dict: [String: Any]) -> Double? {
        if let m = parseDouble(dict["distance_meters"] ?? dict["distanceMeters"]), m > 0 {
            return m
        }
        if let yd = parseDouble(dict["distance_yards"] ?? dict["distanceYards"]), yd > 0 {
            return yd * 0.9144
        }
        if let km = parseDouble(dict["distance_km"] ?? dict["distanceKm"]), km > 0 {
            return km * 1000.0
        }
        if let mi = parseDouble(dict["distance_miles"] ?? dict["distanceMiles"]), mi > 0 {
            return mi * 1609.344
        }
        return nil
    }

    private static func parsePlannedStep(from dict: [String: Any], defaultKind: PlannedWorkoutStep.Kind) -> PlannedWorkoutStep? {
        let rawKind = ((dict["kind"] as? String) ?? (dict["type"] as? String) ?? defaultKind.rawValue).lowercased()
        let kind: PlannedWorkoutStep.Kind
        if rawKind.contains("warm") {
            kind = .warmup
        } else if rawKind.contains("cool") {
            kind = .cooldown
        } else if rawKind.contains("rec") || rawKind.contains("rest") || rawKind.contains("easy") {
            kind = .recovery
        } else if rawKind.contains("work") || rawKind.contains("main") || rawKind.contains("tempo") || rawKind.contains("hard") {
            kind = .work
        } else {
            kind = defaultKind
        }

        let name = ((dict["name"] as? String) ?? (dict["label"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let hrZone = parseInt(dict["hr_zone"] ?? dict["hrZone"] ?? dict["zone"])

        if let distMeters = parseDistanceMeters(from: dict), distMeters > 0 {
            return PlannedWorkoutStep(kind: kind, name: name, goalType: .distance, goalValue: distMeters, targetHRZone: hrZone)
        }
        if let secs = parseDouble(dict["duration_seconds"] ?? dict["durationSeconds"]), secs > 0 {
            return PlannedWorkoutStep(kind: kind, name: name, goalType: .time, goalValue: secs, targetHRZone: hrZone)
        }
        if let mins = parseDouble(dict["duration_minutes"] ?? dict["durationMinutes"]), mins > 0 {
            return PlannedWorkoutStep(kind: kind, name: name, goalType: .time, goalValue: mins * 60.0, targetHRZone: hrZone)
        }
        if (dict["open"] as? Bool) == true || ((dict["goal"] as? String)?.lowercased() == "open") {
            return PlannedWorkoutStep(kind: kind, name: name, goalType: .open, goalValue: 0, targetHRZone: hrZone)
        }
        return nil
    }

    private static func parseIntervalBlocks(from item: [String: Any]) -> [PlannedIntervalBlock]? {
        var blocks: [PlannedIntervalBlock] = []

        // Support object format: { "warmup": {...}, "blocks": [...], "cooldown": {...} }
        if let container = item["intervals"] as? [String: Any] {
            if let wuDict = container["warmup"] as? [String: Any],
               let wu = parsePlannedStep(from: wuDict, defaultKind: .warmup) {
                blocks.append(PlannedIntervalBlock(iterations: 1, steps: [wu]))
            }
            if let rawBlocks = (container["blocks"] as? [[String: Any]]) ?? (container["sets"] as? [[String: Any]]) {
                for rawBlock in rawBlocks {
                    let iters = max(1, parseInt(rawBlock["iterations"] ?? rawBlock["repeats"] ?? rawBlock["reps"]) ?? 1)
                    if let rawSteps = rawBlock["steps"] as? [[String: Any]] {
                        let parsedSteps = rawSteps.compactMap { parsePlannedStep(from: $0, defaultKind: .work) }
                        if !parsedSteps.isEmpty {
                            blocks.append(PlannedIntervalBlock(iterations: iters, steps: parsedSteps))
                        }
                    } else if let single = parsePlannedStep(from: rawBlock, defaultKind: .work) {
                        blocks.append(PlannedIntervalBlock(iterations: iters, steps: [single]))
                    }
                }
            }
            if let cdDict = container["cooldown"] as? [String: Any],
               let cd = parsePlannedStep(from: cdDict, defaultKind: .cooldown) {
                blocks.append(PlannedIntervalBlock(iterations: 1, steps: [cd]))
            }
        } else if let rawArr = item["intervals"] as? [[String: Any]] {
            // Support flat array of blocks or steps
            for entry in rawArr {
                let iters = max(1, parseInt(entry["iterations"] ?? entry["repeats"] ?? entry["reps"]) ?? 1)
                if let rawSteps = entry["steps"] as? [[String: Any]] {
                    let parsedSteps = rawSteps.compactMap { parsePlannedStep(from: $0, defaultKind: .work) }
                    if !parsedSteps.isEmpty {
                        blocks.append(PlannedIntervalBlock(iterations: iters, steps: parsedSteps))
                    }
                } else if let single = parsePlannedStep(from: entry, defaultKind: .work) {
                    blocks.append(PlannedIntervalBlock(iterations: iters, steps: [single]))
                }
            }
        } else {
            // Also accept top-level warmup/blocks/cooldown on the workout item
            if let wuDict = item["warmup"] as? [String: Any],
               let wu = parsePlannedStep(from: wuDict, defaultKind: .warmup) {
                blocks.append(PlannedIntervalBlock(iterations: 1, steps: [wu]))
            }
            if let rawBlocks = item["blocks"] as? [[String: Any]] {
                for rawBlock in rawBlocks {
                    let iters = max(1, parseInt(rawBlock["iterations"] ?? rawBlock["repeats"] ?? rawBlock["reps"]) ?? 1)
                    if let rawSteps = rawBlock["steps"] as? [[String: Any]] {
                        let parsedSteps = rawSteps.compactMap { parsePlannedStep(from: $0, defaultKind: .work) }
                        if !parsedSteps.isEmpty {
                            blocks.append(PlannedIntervalBlock(iterations: iters, steps: parsedSteps))
                        }
                    }
                }
            }
            if let cdDict = item["cooldown"] as? [String: Any],
               let cd = parsePlannedStep(from: cdDict, defaultKind: .cooldown) {
                blocks.append(PlannedIntervalBlock(iterations: 1, steps: [cd]))
            }
        }

        return blocks.isEmpty ? nil : blocks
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

/// Complete calendar state captured immediately before an AI / MCP / API write so the athlete can Undo any write from Settings.
public struct CalendarStateSnapshot: Codable, Equatable, Sendable {
    public var scheduledWorkouts: [ScheduledWorkout]
    public var calendarDayStatuses: [String: CalendarDayStatus]
    public var scheduledRaces: [ScheduledRace]

    public init(
        scheduledWorkouts: [ScheduledWorkout],
        calendarDayStatuses: [String: CalendarDayStatus],
        scheduledRaces: [ScheduledRace]
    ) {
        self.scheduledWorkouts = scheduledWorkouts
        self.calendarDayStatuses = calendarDayStatuses
        self.scheduledRaces = scheduledRaces
    }
}

/// Audit log entry for any write performed via MCP, Local REST API, Deep Link, or External AI Import — with 1-tap Undo in Settings.
public struct AIWriteRecord: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var timestamp: Date
    public var source: String
    public var action: String
    public var summary: String
    public var beforeSnapshot: CalendarStateSnapshot
    public var isUndone: Bool
    public var undoneAt: Date?

    public init(
        id: UUID = UUID(),
        timestamp: Date = Date(),
        source: String,
        action: String,
        summary: String,
        beforeSnapshot: CalendarStateSnapshot,
        isUndone: Bool = false,
        undoneAt: Date? = nil
    ) {
        self.id = id
        self.timestamp = timestamp
        self.source = source
        self.action = action
        self.summary = summary
        self.beforeSnapshot = beforeSnapshot
        self.isUndone = isUndone
        self.undoneAt = undoneAt
    }
}

