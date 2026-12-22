import Foundation

#if canImport(HealthKit)
import HealthKit
#endif

/// Athlete profile data imported directly from Apple Health (Birthday, Height, Weight, FTP, Resting HR, Biological Sex).
public struct HealthKitProfileSnapshot: Equatable, Sendable {
    public var birthday: Date?
    public var heightCm: Double?
    public var weightKg: Double?
    public var ftpWatts: Int?
    public var restingHeartRate: Int?
    public var biologicalSex: String?

    public init(
        birthday: Date? = nil,
        heightCm: Double? = nil,
        weightKg: Double? = nil,
        ftpWatts: Int? = nil,
        restingHeartRate: Int? = nil,
        biologicalSex: String? = nil
    ) {
        self.birthday = birthday
        self.heightCm = heightCm
        self.weightKg = weightKg
        self.ftpWatts = ftpWatts
        self.restingHeartRate = restingHeartRate
        self.biologicalSex = biologicalSex
    }

    public var importedFieldNames: [String] {
        var names: [String] = []
        if birthday != nil { names.append("Birthday") }
        if heightCm != nil { names.append("Height") }
        if weightKg != nil { names.append("Weight") }
        if ftpWatts != nil { names.append("FTP") }
        if restingHeartRate != nil { names.append("Resting HR") }
        return names
    }
}

/// Syncs completed TriFlow indoor rides to Apple Health & Apple Fitness,
/// including full cycling telemetry (Power, Cadence, Speed, Distance, HR, Active Energy)
/// and the iOS 18+ Apple Fitness Exertion Level (`HKQuantityTypeIdentifier.workoutEffortScore`, 1–10 scale),
/// and pulls Athlete Profile biometrics (Birthday, Height, Weight, FTP, Resting HR) from Apple Health.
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
                return "HealthKit permission was not granted."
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
            HKQuantityType(.distanceWalkingRunning),
            HKQuantityType(.distanceSwimming),
            HKQuantityType(.heartRate),
            HKQuantityType(.activeEnergyBurned),
            HKQuantityType(.workoutEffortScore)
        ]

        var readTypes: Set<HKObjectType> = [
            HKObjectType.workoutType(),
            HKCharacteristicType(.dateOfBirth),
            HKCharacteristicType(.biologicalSex),
            HKQuantityType(.height),
            HKQuantityType(.bodyMass),
            HKQuantityType(.heartRate),
            HKQuantityType(.restingHeartRate),
            HKQuantityType(.heartRateVariabilitySDNN),
            HKQuantityType(.cyclingFunctionalThresholdPower),
            HKQuantityType(.workoutEffortScore),
            HKQuantityType(.estimatedWorkoutEffortScore)
        ]

        if let sleepType = HKObjectType.categoryType(forIdentifier: .sleepAnalysis) {
            readTypes.insert(sleepType)
        }

        try await healthStore.requestAuthorization(toShare: shareTypes, read: readTypes)
        isAuthorized = true
        #else
        throw SyncError.unavailableOnPlatform
        #endif
    }

    /// Reads the user's Birthday, Height, Weight, Cycling FTP, Resting HR, and Biological Sex from Apple Health.
    public func fetchAthleteProfile() async throws -> HealthKitProfileSnapshot {
        #if canImport(HealthKit) && !os(macOS)
        guard HKHealthStore.isHealthDataAvailable() else {
            throw SyncError.unavailableOnPlatform
        }
        try await requestAuthorization()

        var snapshot = HealthKitProfileSnapshot()

        // 1) Date of Birth characteristic
        if let dobComponents = try? healthStore.dateOfBirthComponents(),
           let dobDate = Calendar.current.date(from: dobComponents) {
            snapshot.birthday = dobDate
        }

        // 2) Biological Sex characteristic
        if let sexObj = try? healthStore.biologicalSex() {
            switch sexObj.biologicalSex {
            case .male: snapshot.biologicalSex = "male"
            case .female: snapshot.biologicalSex = "female"
            case .other: snapshot.biologicalSex = "other"
            default: break
            }
        }

        // 3) Latest Height (cm)
        if let heightSample = try? await latestQuantitySample(for: .height) {
            snapshot.heightCm = heightSample.quantity.doubleValue(for: .meterUnit(with: .centi))
        }

        // 4) Latest Body Mass (kg)
        if let weightSample = try? await latestQuantitySample(for: .bodyMass) {
            snapshot.weightKg = weightSample.quantity.doubleValue(for: .gramUnit(with: .kilo))
        }

        // 5) Latest Cycling FTP (W)
        if let ftpSample = try? await latestQuantitySample(for: .cyclingFunctionalThresholdPower) {
            let watts = Int(ftpSample.quantity.doubleValue(for: .watt()).rounded())
            if watts >= 50 && watts <= 600 {
                snapshot.ftpWatts = watts
            }
        }

        // 6) Latest Resting Heart Rate (bpm)
        if let rhrSample = try? await latestQuantitySample(for: .restingHeartRate) {
            let bpm = Int(rhrSample.quantity.doubleValue(for: HKUnit.count().unitDivided(by: .minute())).rounded())
            if bpm >= 30 && bpm <= 120 {
                snapshot.restingHeartRate = bpm
            }
        }

        return snapshot
        #else
        throw SyncError.unavailableOnPlatform
        #endif
    }

    #if canImport(HealthKit) && !os(macOS)
    private func latestQuantitySample(for identifier: HKQuantityTypeIdentifier) async throws -> HKQuantitySample? {
        let type = HKQuantityType(identifier)
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: type)],
            sortDescriptors: [SortDescriptor(\.endDate, order: .reverse)],
            limit: 1
        )
        let samples = try await descriptor.result(for: healthStore)
        return samples.first
    }
    #endif

    /// Reads recent Strength, Swimming, Running, and Cycling workouts from Apple Health
    /// so the Triathlon Hub reflects all disciplines automatically.
    public func fetchRecentMultiSportWorkouts(days: Int = 14) async throws -> [MultiSportSession] {
        #if canImport(HealthKit) && !os(macOS)
        guard HKHealthStore.isHealthDataAvailable() else {
            throw SyncError.unavailableOnPlatform
        }
        if !isAuthorized {
            try await requestAuthorization()
        }

        let startDate = Calendar.current.date(byAdding: .day, value: -days, to: Date()) ?? Date()
        let predicate = HKQuery.predicateForSamples(withStart: startDate, end: Date(), options: .strictStartDate)
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.workout(predicate)],
            sortDescriptors: [SortDescriptor(\.startDate, order: .reverse)],
            limit: 60
        )

        let workouts = try await descriptor.result(for: healthStore)
        var results: [MultiSportSession] = []

        for w in workouts {
            let discipline: TrainingDiscipline?
            switch w.workoutActivityType {
            case .cycling:
                discipline = .cycling
            case .running:
                discipline = .running
            case .swimming:
                discipline = .swimming
            case .traditionalStrengthTraining, .functionalStrengthTraining, .coreTraining:
                discipline = .lifting
            default:
                discipline = nil
            }

            guard let discipline else { continue }
            let dist = w.totalDistance?.doubleValue(for: .meter())
            let kcal = w.statistics(for: HKQuantityType(.activeEnergyBurned))?
                .sumQuantity()?
                .doubleValue(for: .kilocalorie())
            let avgHR = w.statistics(for: HKQuantityType(.heartRate))?
                .averageQuantity()?
                .doubleValue(for: HKUnit.count().unitDivided(by: .minute()))
            let avgPower = w.statistics(for: HKQuantityType(.cyclingPower))?
                .averageQuantity()?
                .doubleValue(for: .watt())

            results.append(
                MultiSportSession(
                    id: w.uuid,
                    discipline: discipline,
                    title: "\(discipline.displayName) Session",
                    startDate: w.startDate,
                    durationSeconds: w.duration,
                    distanceMeters: dist,
                    activeCalories: kcal,
                    averagePowerWatts: avgPower.map { Int($0.rounded()) },
                    averageHeartRateBPM: avgHR.map { Int($0.rounded()) },
                    effortScore: nil,
                    notes: "",
                    source: w.sourceRevision.source.name
                )
            )
        }

        return results
        #else
        return []
        #endif
    }

    /// Saves a quick-logged Strength, Swim, or Run session to Apple Health & Fitness with Exertion Level (1–10).
    public func syncMultiSportSession(_ session: MultiSportSession) async throws -> UUID {
        #if canImport(HealthKit) && !os(macOS)
        guard HKHealthStore.isHealthDataAvailable() else {
            throw SyncError.unavailableOnPlatform
        }
        if !isAuthorized {
            try await requestAuthorization()
        }

        let config = HKWorkoutConfiguration()
        switch session.discipline {
        case .cycling:
            config.activityType = .cycling
            config.locationType = .indoor
        case .lifting:
            config.activityType = .traditionalStrengthTraining
            config.locationType = .indoor
        case .swimming:
            config.activityType = .swimming
            config.swimmingLocationType = .pool
        case .running:
            config.activityType = .running
            config.locationType = .outdoor
        }

        let endDate = session.startDate.addingTimeInterval(max(60, session.durationSeconds))
        let builder = HKWorkoutBuilder(healthStore: healthStore, configuration: config, device: .local())
        try await builder.beginCollection(at: session.startDate)

        var samples: [HKSample] = []
        if let dist = session.distanceMeters, dist > 0 {
            let distType: HKQuantityType?
            switch session.discipline {
            case .cycling: distType = HKQuantityType(.distanceCycling)
            case .running: distType = HKQuantityType(.distanceWalkingRunning)
            case .swimming: distType = HKQuantityType(.distanceSwimming)
            case .lifting: distType = nil
            }
            if let distType {
                samples.append(
                    HKQuantitySample(
                        type: distType,
                        quantity: HKQuantity(unit: .meter(), doubleValue: dist),
                        start: session.startDate,
                        end: endDate
                    )
                )
            }
        }
        if !samples.isEmpty {
            try await builder.addSamples(samples)
        }
        try await builder.addMetadata([HKMetadataKeyWorkoutBrandName: "TriFlow"])
        try await builder.endCollection(at: endDate)
        guard let saved = try await builder.finishWorkout() else {
            throw SyncError.workoutSaveFailed("Could not finish multi-sport workout.")
        }

        if let effort = session.effortScore {
            let clamped = Double(max(1, min(10, effort)))
            let effortSample = HKQuantitySample(
                type: HKQuantityType(.workoutEffortScore),
                quantity: HKQuantity(unit: .appleEffortScore(), doubleValue: clamped),
                start: session.startDate,
                end: endDate
            )
            try await healthStore.relateWorkoutEffortSample(effortSample, with: saved, activity: nil)
        }
        return saved.uuid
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
