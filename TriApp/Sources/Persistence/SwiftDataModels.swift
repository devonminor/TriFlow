import Foundation
import SwiftData
import TriCore

/// CloudKit-compatible SwiftData entity for completed rides (enables automatic Mac -> iPhone HealthKit sync).
@Model
public final class SavedRideEntity {
    public var id: UUID = UUID()
    public var title: String = "Indoor Ride"
    public var startDate: Date = Date()
    public var durationSeconds: Double = 0
    public var distanceMeters: Double = 0
    public var averagePowerWatts: Int = 0
    public var normalizedPowerWatts: Int = 0
    public var trainingStressScore: Double = 0
    public var effortScore: Int = 5
    public var syncedToHealthKit: Bool = false
    public var healthKitWorkoutUUIDString: String?
    public var syncedToStrava: Bool = false
    public var stravaActivityID: Int64 = 0
    /// JSON-encoded `RideRecord` payload (including 1 Hz telemetry samples & HR comparison).
    public var recordJSON: Data = Data()

    public init(record: RideRecord) {
        self.id = record.id
        self.title = record.title
        self.startDate = record.startDate
        self.durationSeconds = record.stats.durationSeconds
        self.distanceMeters = record.stats.distanceMeters
        self.averagePowerWatts = record.stats.averagePowerWatts
        self.normalizedPowerWatts = record.stats.normalizedPowerWatts
        self.trainingStressScore = record.stats.trainingStressScore
        self.effortScore = record.effortScore
        self.syncedToHealthKit = record.syncedToHealthKit
        self.healthKitWorkoutUUIDString = record.healthKitWorkoutUUID?.uuidString
        self.syncedToStrava = record.syncedToStrava
        self.stravaActivityID = record.stravaActivityID ?? 0
        self.recordJSON = (try? JSONEncoder().encode(record)) ?? Data()
    }

    public func decodeRecord() -> RideRecord? {
        guard var decoded = try? JSONDecoder().decode(RideRecord.self, from: recordJSON) else {
            return nil
        }
        decoded.syncedToHealthKit = syncedToHealthKit
        decoded.syncedToStrava = syncedToStrava
        decoded.effortScore = effortScore
        if let uuidStr = healthKitWorkoutUUIDString {
            decoded.healthKitWorkoutUUID = UUID(uuidString: uuidStr)
        }
        if stravaActivityID > 0 {
            decoded.stravaActivityID = stravaActivityID
        }
        return decoded
    }
}

/// CloudKit-compatible SwiftData entity for imported GPX routes.
@Model
public final class SavedRouteEntity {
    public var id: UUID = UUID()
    public var name: String = "Route"
    public var createdAt: Date = Date()
    public var totalDistanceMeters: Double = 0
    public var totalElevationGainMeters: Double = 0
    public var courseJSON: Data = Data()

    public init(course: RouteCourse) {
        self.id = course.id
        self.name = course.name
        self.createdAt = Date()
        self.totalDistanceMeters = course.totalDistanceMeters
        self.totalElevationGainMeters = course.totalElevationGainMeters
        self.courseJSON = (try? JSONEncoder().encode(course)) ?? Data()
    }

    public func decodeCourse() -> RouteCourse? {
        try? JSONDecoder().decode(RouteCourse.self, from: courseJSON)
    }
}

/// CloudKit-compatible SwiftData entity for custom or imported `.zwo` workouts.
@Model
public final class SavedWorkoutEntity {
    public var id: UUID = UUID()
    public var title: String = "Workout"
    public var createdAt: Date = Date()
    public var workoutJSON: Data = Data()

    public init(workout: StructuredWorkout) {
        self.id = workout.id
        self.title = workout.title
        self.createdAt = Date()
        self.workoutJSON = (try? JSONEncoder().encode(workout)) ?? Data()
    }

    public func decodeWorkout() -> StructuredWorkout? {
        try? JSONDecoder().decode(StructuredWorkout.self, from: workoutJSON)
    }
}
