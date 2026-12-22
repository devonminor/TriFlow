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
}
