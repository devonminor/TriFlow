import Foundation

/// All triathlon, strength, and recovery/support disciplines tracked in TriFlow.
public enum TrainingDiscipline: String, Codable, CaseIterable, Identifiable, Sendable {
    // Core 4 Triathlon & Strength
    case cycling
    case lifting
    case swimming
    case running

    // Recovery & Support Disciplines (toggleable in Settings)
    case physicalTherapy = "physical_therapy"
    case mobility
    case pilates
    case yoga
    case coreStability = "core_stability"
    case walking = "walking"
    case hiking = "hiking"

    public var id: String { rawValue }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        if let exact = TrainingDiscipline(rawValue: raw) {
            self = exact
        } else if raw == "walking_hiking" {
            self = .walking
        } else {
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Unknown TrainingDiscipline: \(raw)"
            )
        }
    }

    public var isCoreTriathlon: Bool {
        switch self {
        case .cycling, .lifting, .swimming, .running:
            return true
        case .physicalTherapy, .mobility, .pilates, .yoga, .coreStability, .walking, .hiking:
            return false
        }
    }

    public static let coreTriathlon: [TrainingDiscipline] = [.cycling, .lifting, .swimming, .running]

    public static let supportDisciplines: [TrainingDiscipline] = [
        .physicalTherapy,
        .mobility,
        .pilates,
        .yoga,
        .coreStability,
        .walking,
        .hiking
    ]

    public var displayName: String {
        switch self {
        case .cycling: return "Cycling"
        case .lifting: return "Strength"
        case .swimming: return "Swimming"
        case .running: return "Running"
        case .physicalTherapy: return "Physical Therapy"
        case .mobility: return "Mobility"
        case .pilates: return "Pilates"
        case .yoga: return "Yoga"
        case .coreStability: return "Core & Stability"
        case .walking: return "Walking"
        case .hiking: return "Hiking"
        }
    }

    public var shortName: String {
        switch self {
        case .cycling: return "Bike"
        case .lifting: return "Strength"
        case .swimming: return "Swim"
        case .running: return "Run"
        case .physicalTherapy: return "PT"
        case .mobility: return "Mobility"
        case .pilates: return "Pilates"
        case .yoga: return "Yoga"
        case .coreStability: return "Core"
        case .walking: return "Walk"
        case .hiking: return "Hike"
        }
    }

    public var systemImage: String {
        switch self {
        case .cycling: return "bicycle"
        case .lifting: return "dumbbell.fill"
        case .swimming: return "figure.pool.swim"
        case .running: return "figure.run"
        case .physicalTherapy: return "cross.case.fill"
        case .mobility: return "figure.flexibility"
        case .pilates: return "figure.pilates"
        case .yoga: return "figure.yoga"
        case .coreStability: return "figure.core.training"
        case .walking: return "figure.walk"
        case .hiking: return "figure.hiking"
        }
    }

    public var accentHex: String {
        switch self {
        case .cycling: return "#00B4D8"
        case .lifting: return "#FF6B35"
        case .swimming: return "#338CFF"
        case .running: return "#34C759"
        case .physicalTherapy: return "#38BDF8"
        case .mobility: return "#14B8A6"
        case .pilates: return "#C084FC"
        case .yoga: return "#A78BFA"
        case .coreStability: return "#F59E0B"
        case .walking: return "#84CC16"
        case .hiking: return "#10B981"
        }
    }

    public func weeklyTarget(from targets: WeeklyTrainingTargets) -> Int {
        targets.target(for: self)
    }
}

/// Outdoor weather snapshot attached to a past workout (from Apple Health or historical weather)
/// or fetched as a daily forecast for an upcoming scheduled workout day.
public struct WorkoutWeatherInfo: Codable, Equatable, Sendable {
    public var temperatureCelsius: Double
    public var tempHighCelsius: Double?
    public var tempLowCelsius: Double?
    public var humidityPercent: Int?
    public var windSpeedKph: Double?
    public var precipitationChancePercent: Int?
    public var conditionText: String
    public var conditionSymbol: String
    public var sourceLabel: String

    public init(
        temperatureCelsius: Double,
        tempHighCelsius: Double? = nil,
        tempLowCelsius: Double? = nil,
        humidityPercent: Int? = nil,
        windSpeedKph: Double? = nil,
        precipitationChancePercent: Int? = nil,
        conditionText: String,
        conditionSymbol: String,
        sourceLabel: String = "Weather"
    ) {
        self.temperatureCelsius = temperatureCelsius
        self.tempHighCelsius = tempHighCelsius
        self.tempLowCelsius = tempLowCelsius
        self.humidityPercent = humidityPercent
        self.windSpeedKph = windSpeedKph
        self.precipitationChancePercent = precipitationChancePercent
        self.conditionText = conditionText
        self.conditionSymbol = conditionSymbol
        self.sourceLabel = sourceLabel
    }

    public func formattedTemperature(unitSystem: UnitSystem) -> String {
        if unitSystem == .imperial {
            let f = Int((temperatureCelsius * 9.0 / 5.0 + 32.0).rounded())
            return "\(f)°F"
        }
        return "\(Int(temperatureCelsius.rounded()))°C"
    }

    public func formattedHighLow(unitSystem: UnitSystem) -> String? {
        guard let hi = tempHighCelsius, let lo = tempLowCelsius else { return nil }
        if unitSystem == .imperial {
            let hiF = Int((hi * 9.0 / 5.0 + 32.0).rounded())
            let loF = Int((lo * 9.0 / 5.0 + 32.0).rounded())
            return "H \(hiF)° • L \(loF)°"
        }
        return "H \(Int(hi.rounded()))° • L \(Int(lo.rounded()))°"
    }

    public func formattedWind(unitSystem: UnitSystem) -> String? {
        guard let kph = windSpeedKph else { return nil }
        if unitSystem == .imperial {
            let mph = Int((kph * 0.621371).rounded())
            return "\(mph) mph"
        }
        return "\(Int(kph.rounded())) km/h"
    }
}

/// Unified multi-sport session record (sourced from TriFlow rides, quick logs, or Apple Health workouts).
public struct MultiSportSession: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var discipline: TrainingDiscipline
    public var title: String
    public var startDate: Date
    public var durationSeconds: TimeInterval
    public var distanceMeters: Double?
    public var activeCalories: Double?
    public var averagePowerWatts: Int?
    public var averageHeartRateBPM: Int?
    public var effortScore: Int?
    public var notes: String
    public var source: String
    public var isIndoor: Bool?
    public var weather: WorkoutWeatherInfo?
    /// Optional Strava activity ID for loading on-demand time-series streams (HR, power, pace, GPS route).
    public var stravaActivityID: Int64?

    public init(
        id: UUID = UUID(),
        discipline: TrainingDiscipline,
        title: String,
        startDate: Date,
        durationSeconds: TimeInterval,
        distanceMeters: Double? = nil,
        activeCalories: Double? = nil,
        averagePowerWatts: Int? = nil,
        averageHeartRateBPM: Int? = nil,
        effortScore: Int? = nil,
        notes: String = "",
        source: String = "TriFlow",
        isIndoor: Bool? = nil,
        weather: WorkoutWeatherInfo? = nil,
        stravaActivityID: Int64? = nil
    ) {
        self.id = id
        self.discipline = discipline
        self.title = title
        self.startDate = startDate
        self.durationSeconds = durationSeconds
        self.distanceMeters = distanceMeters
        self.activeCalories = activeCalories
        self.averagePowerWatts = averagePowerWatts
        self.averageHeartRateBPM = averageHeartRateBPM
        self.effortScore = effortScore
        self.notes = notes
        self.source = source
        self.isIndoor = isIndoor
        self.weather = weather
        self.stravaActivityID = stravaActivityID
    }

    /// Context-aware Indoor / Outdoor label (e.g. "Treadmill", "Pool", "Indoor", "Open Water", "Outdoor").
    public var environmentLabel: String? {
        guard let isIndoor else { return nil }
        switch discipline {
        case .running:
            return isIndoor ? "Treadmill" : "Outdoor"
        case .swimming:
            return isIndoor ? "Pool" : "Open Water"
        case .cycling:
            return isIndoor ? "Indoor" : "Outdoor"
        default:
            return isIndoor ? "Indoor" : "Outdoor"
        }
    }

    public var environmentSymbol: String? {
        guard let isIndoor else { return nil }
        if discipline == .swimming {
            return isIndoor ? "figure.pool.swim" : "water.waves"
        }
        return isIndoor ? "house.fill" : "sun.max.fill"
    }

    /// Deduplicates overlapping sessions of the same discipline (e.g., a ride recorded on both
    /// Apple Watch and Strava/Zwift synced into Apple Health), keeping the richest record and
    /// merging any complementary metrics (power, heart rate, effort score, distance, calories).
    public static func deduplicated(_ sessions: [MultiSportSession]) -> [MultiSportSession] {
        guard sessions.count > 1 else { return sessions }
        let sorted = sessions.sorted { $0.startDate < $1.startDate }
        var result: [MultiSportSession] = []

        for candidate in sorted {
            if let matchIdx = result.lastIndex(where: { existing in
                areLikelyDuplicates(existing, candidate)
            }) {
                result[matchIdx] = mergePair(result[matchIdx], candidate)
            } else {
                result.append(candidate)
            }
        }
        return result.sorted { $0.startDate > $1.startDate }
    }

    private static func areLikelyDuplicates(_ a: MultiSportSession, _ b: MultiSportSession) -> Bool {
        guard a.discipline == b.discipline else { return false }
        let startDiff = abs(a.startDate.timeIntervalSince(b.startDate))

        // Case 1: Start within 5 minutes and durations within 20% (or within 4 minutes)
        if startDiff <= 300 {
            let maxDur = max(60, max(a.durationSeconds, b.durationSeconds))
            let durDiff = abs(a.durationSeconds - b.durationSeconds)
            if durDiff <= max(240, maxDur * 0.25) {
                return true
            }
        }

        // Case 2: Time windows overlap by at least 55% of the shorter session
        let aEnd = a.startDate.addingTimeInterval(max(60, a.durationSeconds))
        let bEnd = b.startDate.addingTimeInterval(max(60, b.durationSeconds))
        let overlapStart = max(a.startDate, b.startDate)
        let overlapEnd = min(aEnd, bEnd)
        let overlap = overlapEnd.timeIntervalSince(overlapStart)
        let minDur = max(60, min(a.durationSeconds, b.durationSeconds))
        return overlap >= minDur * 0.55
    }

    private static func richnessScore(_ s: MultiSportSession) -> Int {
        var score = 0
        if s.source == "TriFlow" { score += 10 }
        if s.averagePowerWatts != nil { score += 4 }
        if s.averageHeartRateBPM != nil { score += 3 }
        if s.effortScore != nil { score += 2 }
        if let d = s.distanceMeters, d > 10 { score += 2 }
        if let c = s.activeCalories, c > 0 { score += 1 }
        if !s.notes.isEmpty { score += 1 }
        return score
    }

    private static func mergePair(_ a: MultiSportSession, _ b: MultiSportSession) -> MultiSportSession {
        let primary: MultiSportSession
        let secondary: MultiSportSession
        if richnessScore(a) >= richnessScore(b) {
            primary = a
            secondary = b
        } else {
            primary = b
            secondary = a
        }

        var merged = primary
        if merged.distanceMeters == nil || (merged.distanceMeters ?? 0) <= 10 {
            merged.distanceMeters = secondary.distanceMeters
        }
        if merged.activeCalories == nil {
            merged.activeCalories = secondary.activeCalories
        }
        if merged.averagePowerWatts == nil {
            merged.averagePowerWatts = secondary.averagePowerWatts
        }
        if merged.averageHeartRateBPM == nil {
            merged.averageHeartRateBPM = secondary.averageHeartRateBPM
        }
        if merged.effortScore == nil {
            merged.effortScore = secondary.effortScore
        }
        if merged.isIndoor == nil {
            merged.isIndoor = secondary.isIndoor
        }
        if merged.weather == nil {
            merged.weather = secondary.weather
        }
        if merged.stravaActivityID == nil {
            merged.stravaActivityID = secondary.stravaActivityID
        }
        if merged.notes.isEmpty && !secondary.notes.isEmpty {
            merged.notes = secondary.notes
        }
        if merged.source != secondary.source && !merged.source.contains(secondary.source) {
            merged.source = "\(merged.source) + \(secondary.source)"
        }
        return merged
    }

    /// Estimates active calories (kcal) using Compendium of Physical Activities METs scaled by
    /// athlete body weight, workout duration, and 1–10 exertion score when direct sensor energy isn't available.
    /// Formula: Active kcal = (MET - 1.0) × weightKg × hours
    public static func estimatedActiveCalories(
        discipline: TrainingDiscipline,
        durationSeconds: TimeInterval,
        weightKg: Double,
        effortScore: Int?
    ) -> Double {
        let hours = max(0, durationSeconds) / 3600.0
        let effortFactor = Double(max(1, min(10, effortScore ?? 6)) - 1) / 9.0 // 0.0 ... 1.0
        let met: Double
        switch discipline {
        case .lifting:
            met = 3.5 + effortFactor * 3.5   // 3.5 – 7.0 MET
        case .swimming:
            met = 6.0 + effortFactor * 4.5   // 6.0 – 10.5 MET
        case .running:
            met = 7.5 + effortFactor * 6.0   // 7.5 – 13.5 MET
        case .cycling:
            met = 5.5 + effortFactor * 6.5   // 5.5 – 12.0 MET
        case .physicalTherapy:
            met = 2.5 + effortFactor * 2.0   // 2.5 – 4.5 MET
        case .mobility:
            met = 2.3 + effortFactor * 1.5   // 2.3 – 3.8 MET
        case .pilates:
            met = 3.0 + effortFactor * 2.5   // 3.0 – 5.5 MET
        case .yoga:
            met = 2.5 + effortFactor * 2.0   // 2.5 – 4.5 MET
        case .coreStability:
            met = 3.5 + effortFactor * 2.5   // 3.5 – 6.0 MET
        case .walking:
            met = 3.0 + effortFactor * 2.5   // 3.0 – 5.5 MET
        case .hiking:
            met = 4.5 + effortFactor * 3.8   // 4.5 – 8.3 MET
        }
        return max(1.0, (met - 1.0) * max(35.0, weightKg) * hours)
    }
}

/// Standard 5-zone Heart Rate model (% of athlete Max HR) for both TriFlow rides and Apple Health imported workouts.
public enum HeartRateZone: Int, CaseIterable, Identifiable, Sendable {
    case z1Recovery = 1
    case z2Aerobic = 2
    case z3Tempo = 3
    case z4Threshold = 4
    case z5Max = 5

    public var id: Int { rawValue }

    public var shortCode: String { "Z\(rawValue)" }

    public var title: String {
        switch self {
        case .z1Recovery: return "Z1 Recovery"
        case .z2Aerobic: return "Z2 Aerobic"
        case .z3Tempo: return "Z3 Tempo"
        case .z4Threshold: return "Z4 Threshold"
        case .z5Max: return "Z5 Peak"
        }
    }

    public func bpmRange(maxHR: Int) -> String {
        let m = Double(max(120, maxHR))
        switch self {
        case .z1Recovery: return "< \(Int((m * 0.60).rounded())) bpm"
        case .z2Aerobic: return "\(Int((m * 0.60).rounded()))–\(Int((m * 0.70).rounded())) bpm"
        case .z3Tempo: return "\(Int((m * 0.70).rounded()))–\(Int((m * 0.80).rounded())) bpm"
        case .z4Threshold: return "\(Int((m * 0.80).rounded()))–\(Int((m * 0.90).rounded())) bpm"
        case .z5Max: return "≥ \(Int((m * 0.90).rounded())) bpm"
        }
    }

    public static func zone(forBPM bpm: Double, maxHR: Int) -> HeartRateZone {
        let ratio = bpm / Double(max(120, maxHR))
        switch ratio {
        case ..<0.60: return .z1Recovery
        case 0.60..<0.70: return .z2Aerobic
        case 0.70..<0.80: return .z3Tempo
        case 0.80..<0.90: return .z4Threshold
        default: return .z5Max
        }
    }
}

/// Aggregated time & percentage spent in a single Heart Rate Zone.
public struct HeartRateZoneBucket: Identifiable, Equatable, Sendable {
    public let zone: HeartRateZone
    public let seconds: Double
    public let fraction: Double

    public var id: Int { zone.rawValue }

    public init(zone: HeartRateZone, seconds: Double, fraction: Double) {
        self.zone = zone
        self.seconds = seconds
        self.fraction = fraction
    }

    /// Computes accurate time-in-zone from `(elapsedSeconds, bpm)` samples, weighting variable
    /// Apple Watch sampling intervals cleanly (capped at 15s per sample interval).
    public static func compute(
        from timedBPM: [(elapsedSeconds: Double, bpm: Double)],
        maxHR: Int
    ) -> [HeartRateZoneBucket] {
        var totals: [HeartRateZone: Double] = [:]
        for z in HeartRateZone.allCases { totals[z] = 0 }

        guard !timedBPM.isEmpty else {
            return HeartRateZone.allCases.map { HeartRateZoneBucket(zone: $0, seconds: 0, fraction: 0) }
        }

        let sorted = timedBPM.sorted { $0.elapsedSeconds < $1.elapsedSeconds }
        for i in 0..<sorted.count {
            let dt: Double
            if i + 1 < sorted.count {
                dt = min(15.0, max(1.0, sorted[i + 1].elapsedSeconds - sorted[i].elapsedSeconds))
            } else if i > 0 {
                dt = min(15.0, max(1.0, sorted[i].elapsedSeconds - sorted[i - 1].elapsedSeconds))
            } else {
                dt = 5.0
            }
            let z = HeartRateZone.zone(forBPM: sorted[i].bpm, maxHR: maxHR)
            totals[z, default: 0] += dt
        }

        let grandTotal = max(1.0, totals.values.reduce(0, +))
        return HeartRateZone.allCases.map { z in
            let secs = totals[z] ?? 0
            return HeartRateZoneBucket(zone: z, seconds: secs, fraction: secs / grandTotal)
        }
    }
}

