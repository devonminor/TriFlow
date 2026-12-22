import Foundation

/// All four triathlon + strength disciplines tracked in TriFlow.
public enum TrainingDiscipline: String, Codable, CaseIterable, Identifiable, Sendable {
    case cycling
    case lifting
    case swimming
    case running

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .cycling: return "Cycling"
        case .lifting: return "Strength"
        case .swimming: return "Swimming"
        case .running: return "Running"
        }
    }

    public var systemImage: String {
        switch self {
        case .cycling: return "bicycle"
        case .lifting: return "dumbbell.fill"
        case .swimming: return "figure.pool.swim"
        case .running: return "figure.run"
        }
    }

    public var accentHex: String {
        switch self {
        case .cycling: return "#00B4D8"
        case .lifting: return "#FF6B35"
        case .swimming: return "#338CFF"
        case .running: return "#34C759"
        }
    }

    public func weeklyTarget(from targets: WeeklyTrainingTargets) -> Int {
        switch self {
        case .cycling: return targets.bikeSessionsPerWeek
        case .lifting: return targets.strengthSessionsPerWeek
        case .swimming: return targets.swimSessionsPerWeek
        case .running: return targets.runSessionsPerWeek
        }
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
        source: String = "TriFlow"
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
        if merged.notes.isEmpty && !secondary.notes.isEmpty {
            merged.notes = secondary.notes
        }
        if merged.source != secondary.source && !merged.source.contains(secondary.source) {
            merged.source = "\(merged.source) + \(secondary.source)"
        }
        return merged
    }
}
