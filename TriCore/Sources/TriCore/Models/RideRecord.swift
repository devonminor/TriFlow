import Foundation

/// A completed indoor cycling session ready for persistence, Apple HealthKit (+ Effort Score), and Strava sync.
public struct RideRecord: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var title: String
    public var startDate: Date
    public var endDate: Date
    public var worldMode: WorldDisplayMode
    public var routeName: String?
    public var workoutTitle: String?
    public var stats: RideSummaryStats
    /// User-confirmed exertion rating (1–10), synced to Apple Fitness via iOS 18 `workoutEffortScore`.
    public var effortScore: Int
    public var notes: String
    public var samples: [RideSample]

    /// Sync status flags (also drives Mac -> iCloud -> iPhone HealthKit relay).
    public var syncedToHealthKit: Bool
    public var healthKitWorkoutUUID: UUID?
    public var syncedToStrava: Bool
    public var stravaActivityID: Int64?

    public init(
        id: UUID = UUID(),
        title: String,
        startDate: Date,
        endDate: Date,
        worldMode: WorldDisplayMode,
        routeName: String? = nil,
        workoutTitle: String? = nil,
        stats: RideSummaryStats,
        effortScore: Int,
        notes: String = "",
        samples: [RideSample],
        syncedToHealthKit: Bool = false,
        healthKitWorkoutUUID: UUID? = nil,
        syncedToStrava: Bool = false,
        stravaActivityID: Int64? = nil
    ) {
        self.id = id
        self.title = title
        self.startDate = startDate
        self.endDate = endDate
        self.worldMode = worldMode
        self.routeName = routeName
        self.workoutTitle = workoutTitle
        self.stats = stats
        self.effortScore = max(1, min(10, effortScore))
        self.notes = notes
        self.samples = samples
        self.syncedToHealthKit = syncedToHealthKit
        self.healthKitWorkoutUUID = healthKitWorkoutUUID
        self.syncedToStrava = syncedToStrava
        self.stravaActivityID = stravaActivityID
    }
}
