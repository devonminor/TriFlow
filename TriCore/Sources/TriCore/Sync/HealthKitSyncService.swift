import Foundation

#if canImport(HealthKit)
import HealthKit
#endif

/// Syncs completed TriFlow indoor rides to Apple Health & Apple Fitness,
/// including full cycling telemetry (Power, Cadence, Speed, Distance, HR, Active Energy)
/// and the iOS 18+ Apple Fitness Exertion Level (`HKQuantityTypeIdentifier.workoutEffortScore`, 1–10 scale).
@MainActor
public final class HealthKitSyncService: ObservableObject {
    public enum SyncError: Error, LocalizedError {
        case unavailableOnPlatform
        case authorizationDenied
        case workoutSaveFailed(String)

        public var errorDescription: String? {
            switch self {
            case .unavailableOnPlatform:
                return "Apple Health is only available on iPhone/iPad. Your Mac ride is queued and will auto-sync to Apple Fitness next time you open TriFlow on iPhone."
            case .authorizationDenied:
                return "HealthKit write permission was not granted."
            case .workoutSaveFailed(let detail):
                return "Failed to save workout to Apple Health: \(detail)"
            }
        }
    }

    @Published public var isAuthorized: Bool = false
    @Published public var lastSyncStatus: String?

    public var isAvailableOnThisDevice: Bool {
        #if canImport(HealthKit) && !os(macOS)
        return HKHealthStore.isHealthDataAvailable()
        #else
        return false
        #endif
    }

    #if canImport(HealthKit) && !os(macOS)
    private let healthStore = HKHealthStore()
    #endif

    public init() {}

    public func requestAuthorization() async throws {
        #if canImport(HealthKit) && !os(macOS)
        guard HKHealthStore.isHealthDataAvailable() else {
            throw SyncError.unavailableOnPlatform
        }

        let shareTypes: Set<HKSampleType> = [
            HKObjectType.workoutType(),
            HKQuantityType(.cyclingPower),
            HKQuantityType(.cyclingCadence),
            HKQuantityType(.cyclingSpeed),
            HKQuantityType(.distanceCycling),
            HKQuantityType(.heartRate),
            HKQuantityType(.activeEnergyBurned),
            HKQuantityType(.workoutEffortScore)
        ]

        var readTypes: Set<HKObjectType> = [
            HKObjectType.workoutType(),
            HKQuantityType(.heartRate),
            HKQuantityType(.restingHeartRate),
            HKQuantityType(.heartRateVariabilitySDNN),
            HKQuantityType(.bodyMass),
            HKQuantityType(.cyclingFunctionalThresholdPower),
            HKQuantityType(.workoutEffortScore),
            HKQuantityType(.estimatedWorkoutEffortScore)
        ]

        // Include sleep analysis for Phase 2 recovery readiness
        if let sleepType = HKObjectType.categoryType(forIdentifier: .sleepAnalysis) {
            readTypes.insert(sleepType)
        }

        try await healthStore.requestAuthorization(toShare: shareTypes, read: readTypes)
        isAuthorized = true
        #else
        throw SyncError.unavailableOnPlatform
        #endif
    }

    /// Saves a completed cycling `RideRecord` to Apple Health & Apple Fitness,
    /// attaching the user's 1–10 Exertion Level via `relateWorkoutEffortSample`.
    public func syncRide(_ ride: RideRecord) async throws -> UUID {
        #if canImport(HealthKit) && !os(macOS)
        guard HKHealthStore.isHealthDataAvailable() else {
            throw SyncError.unavailableOnPlatform
        }
        if !isAuthorized {
            try await requestAuthorization()
        }

        let config = HKWorkoutConfiguration()
        config.activityType = .cycling
        config.locationType = .indoor

        let builder = HKWorkoutBuilder(healthStore: healthStore, configuration: config, device: .local())
        try await builder.beginCollection(at: ride.startDate)

        // Add time-series samples (batch in chunks for smooth performance)
        var samplesToAdd: [HKSample] = []
        let wattUnit = HKUnit.watt()
        let rpmUnit = HKUnit.count().unitDivided(by: .minute())
        let speedUnit = HKUnit.meter().unitDivided(by: .second())
        let bpmUnit = HKUnit.count().unitDivided(by: .minute())
        let meterUnit = HKUnit.meter()

        var prevDist = 0.0
        for sample in ride.samples {
            let t0 = sample.timestamp
            let t1 = t0.addingTimeInterval(1.0)

            samplesToAdd.append(
                HKQuantitySample(
                    type: HKQuantityType(.cyclingPower),
                    quantity: HKQuantity(unit: wattUnit, doubleValue: Double(sample.powerWatts)),
                    start: t0,
                    end: t1
                )
            )

            samplesToAdd.append(
                HKQuantitySample(
                    type: HKQuantityType(.cyclingCadence),
                    quantity: HKQuantity(unit: rpmUnit, doubleValue: sample.cadenceRPM),
                    start: t0,
                    end: t1
                )
            )

            samplesToAdd.append(
                HKQuantitySample(
                    type: HKQuantityType(.cyclingSpeed),
                    quantity: HKQuantity(unit: speedUnit, doubleValue: sample.speedMetersPerSecond),
                    start: t0,
                    end: t1
                )
            )

            let deltaDist = max(0, sample.distanceMeters - prevDist)
            prevDist = sample.distanceMeters
            if deltaDist > 0 {
                samplesToAdd.append(
                    HKQuantitySample(
                        type: HKQuantityType(.distanceCycling),
                        quantity: HKQuantity(unit: meterUnit, doubleValue: deltaDist),
                        start: t0,
                        end: t1
                    )
                )
            }

            if let hr = sample.chestHeartRateBPM ?? sample.watchHeartRateBPM {
                samplesToAdd.append(
                    HKQuantitySample(
                        type: HKQuantityType(.heartRate),
                        quantity: HKQuantity(unit: bpmUnit, doubleValue: Double(hr)),
                        start: t0,
                        end: t1
                    )
                )
            }
        }

        // Active energy burned (mechanical kJ ≈ kcal for human cycling efficiency ~24%)
        let activeKcal = max(1.0, ride.stats.workKilojoules)
        samplesToAdd.append(
            HKQuantitySample(
                type: HKQuantityType(.activeEnergyBurned),
                quantity: HKQuantity(unit: .kilocalorie(), doubleValue: activeKcal),
                start: ride.startDate,
                end: ride.endDate
            )
        )

        if !samplesToAdd.isEmpty {
            try await builder.addSamples(samplesToAdd)
        }

        var metadata: [String: Any] = [
            HKMetadataKeyIndoorWorkout: true,
            HKMetadataKeyWorkoutBrandName: "TriFlow"
        ]
        if let routeName = ride.routeName {
            metadata["TriFlowRoute"] = routeName
        }
        try await builder.addMetadata(metadata)

        try await builder.endCollection(at: ride.endDate)
        guard let savedWorkout = try await builder.finishWorkout() else {
            throw SyncError.workoutSaveFailed("Workout builder returned nil.")
        }

        // Attach Apple Fitness Exertion Level (1–10 scale) via iOS 18+ Effort API
        let clampedEffort = Double(max(1, min(10, ride.effortScore)))
        let effortSample = HKQuantitySample(
            type: HKQuantityType(.workoutEffortScore),
            quantity: HKQuantity(unit: .appleEffortScore(), doubleValue: clampedEffort),
            start: ride.startDate,
            end: ride.endDate
        )
        try await healthStore.relateWorkoutEffortSample(effortSample, with: savedWorkout, activity: nil)

        lastSyncStatus = "Synced to Apple Health & Fitness (Effort \(ride.effortScore)/10)"
        return savedWorkout.uuid
        #else
        throw SyncError.unavailableOnPlatform
        #endif
    }
}
