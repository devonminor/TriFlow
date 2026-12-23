import Foundation

#if canImport(HealthKit)
import HealthKit
#endif
#if canImport(CoreLocation)
import CoreLocation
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

/// A single timestamped telemetry point fetched from Apple Health for imported workout graphs.
public struct WorkoutSeriesPoint: Identifiable, Equatable, Sendable {
    public let id: Int
    public let elapsedMinutes: Double
    public let value: Double

    public init(id: Int, elapsedMinutes: Double, value: Double) {
        self.id = id
        self.elapsedMinutes = elapsedMinutes
        self.value = value
    }
}

/// A lightweight GPS coordinate extracted from an Apple Health `HKWorkoutRoute`.
public struct WorkoutRouteCoordinate: Equatable, Sendable {
    public let latitude: Double
    public let longitude: Double
    public let altitudeMeters: Double

    public init(latitude: Double, longitude: Double, altitudeMeters: Double = 0) {
        self.latitude = latitude
        self.longitude = longitude
        self.altitudeMeters = altitudeMeters
    }
}

/// Rich per-workout time-series graphs and GPS route loaded on demand when inspecting an imported activity.
public struct WorkoutTelemetryDetail: Equatable, Sendable {
    public var heartRatePoints: [WorkoutSeriesPoint]
    public var powerPoints: [WorkoutSeriesPoint]
    public var speedPoints: [WorkoutSeriesPoint]
    public var routeCoordinates: [WorkoutRouteCoordinate]

    public init(
        heartRatePoints: [WorkoutSeriesPoint] = [],
        powerPoints: [WorkoutSeriesPoint] = [],
        speedPoints: [WorkoutSeriesPoint] = [],
        routeCoordinates: [WorkoutRouteCoordinate] = []
    ) {
        self.heartRatePoints = heartRatePoints
        self.powerPoints = powerPoints
        self.speedPoints = speedPoints
        self.routeCoordinates = routeCoordinates
    }

    public var hasAnyGraphData: Bool {
        heartRatePoints.count >= 2 || powerPoints.count >= 2 || speedPoints.count >= 2
    }

    public var hasRouteMap: Bool {
        routeCoordinates.count >= 2
    }
}

/// Syncs completed TriFlow indoor rides to Apple Health & Apple Fitness,
/// including full cycling telemetry (Power, Cadence, Speed, Distance, HR, Active Energy)
/// and the iOS 18+ Apple Fitness Exertion Level (`HKQuantityTypeIdentifier.workoutEffortScore`, 1–10 scale),
/// pulls Athlete Profile biometrics, and loads detailed time-series graphs & GPS route maps for imported workouts.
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
            HKQuantityType(.bodyMass),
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
            HKSeriesType.workoutRoute(),
            HKCharacteristicType(.dateOfBirth),
            HKCharacteristicType(.biologicalSex),
            HKQuantityType(.height),
            HKQuantityType(.bodyMass),
            HKQuantityType(.heartRate),
            HKQuantityType(.restingHeartRate),
            HKQuantityType(.heartRateVariabilitySDNN),
            HKQuantityType(.activeEnergyBurned),
            HKQuantityType(.cyclingPower),
            HKQuantityType(.cyclingSpeed),
            HKQuantityType(.cyclingCadence),
            HKQuantityType(.runningPower),
            HKQuantityType(.runningSpeed),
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

    /// Pulls ALL historical body mass (weight) entries from Apple Health (no date limit) sorted chronologically.
    public func fetchAllBodyMassHistory() async throws -> [MetricHistoryPoint] {
        #if canImport(HealthKit) && !os(macOS)
        guard HKHealthStore.isHealthDataAvailable() else {
            throw SyncError.unavailableOnPlatform
        }
        try await requestAuthorization()

        let type = HKQuantityType(.bodyMass)
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: type)],
            sortDescriptors: [SortDescriptor(\.startDate, order: .forward)]
        )
        let samples = try await descriptor.result(for: healthStore)
        return samples.compactMap { sample in
            let kg = sample.quantity.doubleValue(for: .gramUnit(with: .kilo))
            guard kg > 20 && kg < 350 else { return nil }
            return MetricHistoryPoint(id: sample.uuid, date: sample.startDate, value: kg)
        }
        #else
        throw SyncError.unavailableOnPlatform
        #endif
    }

    /// Writes a newly logged body weight entry back to Apple Health so future weights stay 2-way synced.
    public func saveBodyWeight(kilograms: Double, date: Date = Date()) async throws {
        #if canImport(HealthKit) && !os(macOS)
        guard HKHealthStore.isHealthDataAvailable() else {
            throw SyncError.unavailableOnPlatform
        }
        guard kilograms > 20 && kilograms < 350 else { return }
        try await requestAuthorization()

        let type = HKQuantityType(.bodyMass)
        let quantity = HKQuantity(unit: .gramUnit(with: .kilo), doubleValue: kilograms)
        let sample = HKQuantitySample(type: type, quantity: quantity, start: date, end: date)
        try await healthStore.save(sample)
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
    public func fetchRecentMultiSportWorkouts(days: Int = 14, limit: Int? = 60) async throws -> [MultiSportSession] {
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
            limit: limit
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
            case .traditionalStrengthTraining, .functionalStrengthTraining:
                discipline = .lifting
            case .coreTraining:
                discipline = .coreStability
            case .preparationAndRecovery, .mindAndBody:
                discipline = .physicalTherapy
            case .flexibility:
                discipline = .mobility
            case .pilates:
                discipline = .pilates
            case .yoga:
                discipline = .yoga
            case .walking:
                discipline = .walking
            case .hiking:
                discipline = .hiking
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

            // Indoor vs. Outdoor detection from Apple Health metadata
            var isIndoor: Bool? = w.metadata?[HKMetadataKeyIndoorWorkout] as? Bool
            if discipline == .swimming,
               let swimLoc = w.metadata?[HKMetadataKeySwimmingLocationType] as? Int,
               let loc = HKWorkoutSwimmingLocationType(rawValue: swimLoc) {
                switch loc {
                case .pool: isIndoor = true
                case .openWater: isIndoor = false
                default: break
                }
            }

            // Outdoor weather metadata recorded by Apple Watch / Apple Health
            let weatherInfo = Self.extractHealthKitWeather(from: w.metadata)

            let titlePrefix: String = {
                guard let isIndoor else { return "\(discipline.displayName) Session" }
                switch discipline {
                case .running: return isIndoor ? "Treadmill Run" : "Outdoor Run"
                case .cycling: return isIndoor ? "Indoor Ride" : "Outdoor Ride"
                case .swimming: return isIndoor ? "Pool Swim" : "Open Water Swim"
                default: return "\(discipline.displayName) Session"
                }
            }()

            results.append(
                MultiSportSession(
                    id: w.uuid,
                    discipline: discipline,
                    title: titlePrefix,
                    startDate: w.startDate,
                    durationSeconds: w.duration,
                    distanceMeters: dist,
                    activeCalories: kcal,
                    averagePowerWatts: avgPower.map { Int($0.rounded()) },
                    averageHeartRateBPM: avgHR.map { Int($0.rounded()) },
                    effortScore: nil,
                    notes: "",
                    source: w.sourceRevision.source.name,
                    isIndoor: isIndoor,
                    weather: weatherInfo
                )
            )
        }

        return results
        #else
        return []
        #endif
    }

    #if canImport(HealthKit) && !os(macOS)
    private static func extractHealthKitWeather(from metadata: [String: Any]?) -> WorkoutWeatherInfo? {
        guard let metadata else { return nil }
        guard let tempQty = metadata[HKMetadataKeyWeatherTemperature] as? HKQuantity else { return nil }
        let tempC = tempQty.doubleValue(for: .degreeCelsius())
        let humidityPct: Int? = (metadata[HKMetadataKeyWeatherHumidity] as? HKQuantity)
            .map { Int(($0.doubleValue(for: .percent()) * 100.0).rounded()) }
        let (condText, condSymbol): (String, String) = {
            guard let rawCond = metadata[HKMetadataKeyWeatherCondition] as? Int,
                  let cond = HKWeatherCondition(rawValue: rawCond) else {
                return ("Outdoor", "cloud.sun.fill")
            }
            switch cond {
            case .clear: return ("Clear", "sun.max.fill")
            case .fair: return ("Fair", "sun.max.fill")
            case .partlyCloudy: return ("Partly Cloudy", "cloud.sun.fill")
            case .mostlyCloudy, .cloudy: return ("Cloudy", "cloud.fill")
            case .foggy, .haze, .smoky: return ("Foggy", "cloud.fog.fill")
            case .breezy, .windy: return ("Windy", "wind")
            case .drizzle: return ("Drizzle", "cloud.drizzle.fill")
            case .heavyRain, .showers: return ("Rain", "cloud.rain.fill")
            case .thunderstorms: return ("Thunderstorms", "cloud.bolt.rain.fill")
            case .flurries, .snow, .sleet, .freezingDrizzle, .freezingRain, .mixedRainAndSleet, .mixedRainAndSnow, .mixedRainfall, .mixedSnowAndSleet, .hail:
                return ("Snow / Mix", "cloud.snow.fill")
            default: return ("Outdoor", "cloud.sun.fill")
            }
        }()
        return WorkoutWeatherInfo(
            temperatureCelsius: tempC,
            humidityPercent: humidityPct,
            conditionText: condText,
            conditionSymbol: condSymbol,
            sourceLabel: "Apple Health"
        )
    }
    #endif

    /// Loads detailed per-sample time-series graphs (Heart Rate, Power, Speed) and GPS map coordinates
    /// (`HKWorkoutRoute`) from Apple Health for any imported workout.
    public func fetchWorkoutTelemetryDetail(for session: MultiSportSession) async -> WorkoutTelemetryDetail {
        #if canImport(HealthKit) && !os(macOS)
        guard HKHealthStore.isHealthDataAvailable() else { return WorkoutTelemetryDetail() }
        if !isAuthorized {
            try? await requestAuthorization()
        }

        let start = session.startDate
        let end = start.addingTimeInterval(max(60, session.durationSeconds))
        let windowPredicate = HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate)

        // 1) Heart Rate time-series
        let hrUnit = HKUnit.count().unitDivided(by: .minute())
        let hrPoints = await fetchQuantitySeries(identifier: .heartRate, unit: hrUnit, start: start, predicate: windowPredicate)

        // 2) Power time-series (cyclingPower or runningPower)
        let powerID: HKQuantityTypeIdentifier = (session.discipline == .running) ? .runningPower : .cyclingPower
        let powerPoints = await fetchQuantitySeries(identifier: powerID, unit: .watt(), start: start, predicate: windowPredicate)

        // 3) Speed time-series (cyclingSpeed or runningSpeed)
        let speedID: HKQuantityTypeIdentifier = (session.discipline == .running) ? .runningSpeed : .cyclingSpeed
        let speedUnit = HKUnit.meter().unitDivided(by: .second())
        let speedPoints = await fetchQuantitySeries(identifier: speedID, unit: speedUnit, start: start, predicate: windowPredicate)

        // 4) GPS Route coordinates from HKWorkoutRoute (for outdoor rides, runs, & open-water swims)
        let routeCoords = await fetchWorkoutRouteCoordinates(workoutID: session.id, start: start, end: end)

        return WorkoutTelemetryDetail(
            heartRatePoints: hrPoints,
            powerPoints: powerPoints,
            speedPoints: speedPoints,
            routeCoordinates: routeCoords
        )
        #else
        return WorkoutTelemetryDetail()
        #endif
    }

    #if canImport(HealthKit) && !os(macOS)
    private func fetchQuantitySeries(
        identifier: HKQuantityTypeIdentifier,
        unit: HKUnit,
        start: Date,
        predicate: NSPredicate
    ) async -> [WorkoutSeriesPoint] {
        let type = HKQuantityType(identifier)
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: type, predicate: predicate)],
            sortDescriptors: [SortDescriptor(\.startDate, order: .forward)],
            limit: 4000
        )
        guard let samples = try? await descriptor.result(for: healthStore), !samples.isEmpty else {
            return []
        }

        // Downsample smoothly to <= 150 points for silky Swift Charts rendering
        let step = max(1, samples.count / 150)
        var points: [WorkoutSeriesPoint] = []
        points.reserveCapacity(min(samples.count, 160))
        var idx = 0
        for i in stride(from: 0, to: samples.count, by: step) {
            let s = samples[i]
            let mins = max(0, s.startDate.timeIntervalSince(start) / 60.0)
            let val = s.quantity.doubleValue(for: unit)
            points.append(WorkoutSeriesPoint(id: idx, elapsedMinutes: mins, value: val))
            idx += 1
        }
        return points
    }

    private func fetchWorkoutRouteCoordinates(workoutID: UUID, start: Date, end: Date) async -> [WorkoutRouteCoordinate] {
        // Look up the matching HKWorkout first by UUID, falling back to overlapping window
        let uuidPred = HKQuery.predicateForObject(with: workoutID)
        let workoutDesc = HKSampleQueryDescriptor(
            predicates: [.workout(uuidPred)],
            sortDescriptors: [],
            limit: 1
        )
        var targetWorkout = (try? await workoutDesc.result(for: healthStore))?.first

        if targetWorkout == nil {
            let windowPred = HKQuery.predicateForSamples(
                withStart: start.addingTimeInterval(-300),
                end: end.addingTimeInterval(300),
                options: []
            )
            let fallbackDesc = HKSampleQueryDescriptor(
                predicates: [.workout(windowPred)],
                sortDescriptors: [SortDescriptor(\.startDate, order: .forward)],
                limit: 5
            )
            targetWorkout = (try? await fallbackDesc.result(for: healthStore))?.first(where: {
                abs($0.startDate.timeIntervalSince(start)) <= 300
            })
        }

        guard let workout = targetWorkout else { return [] }

        let routePred = HKQuery.predicateForObjects(from: workout)
        let routeDesc = HKSampleQueryDescriptor(
            predicates: [.workoutRoute(routePred)],
            sortDescriptors: [SortDescriptor(\.startDate, order: .forward)],
            limit: 5
        )
        guard let routes = try? await routeDesc.result(for: healthStore), !routes.isEmpty else {
            return []
        }

        var allLocations: [WorkoutRouteCoordinate] = []
        for route in routes {
            let coords: [WorkoutRouteCoordinate] = await withCheckedContinuation { continuation in
                var collected: [WorkoutRouteCoordinate] = []
                let query = HKWorkoutRouteQuery(route: route) { _, locationsOrNil, done, _ in
                    if let locs = locationsOrNil {
                        for loc in locs {
                            collected.append(
                                WorkoutRouteCoordinate(
                                    latitude: loc.coordinate.latitude,
                                    longitude: loc.coordinate.longitude,
                                    altitudeMeters: loc.altitude
                                )
                            )
                        }
                    }
                    if done {
                        continuation.resume(returning: collected)
                    }
                }
                healthStore.execute(query)
            }
            allLocations.append(contentsOf: coords)
        }

        guard allLocations.count > 220 else { return allLocations }
        let step = max(1, allLocations.count / 220)
        return stride(from: 0, to: allLocations.count, by: step).map { allLocations[$0] }
    }
    #endif

    /// Saves a quick-logged Strength, Swim, or Run session to Apple Health & Fitness with
    /// active calorie burn (`activeEnergyBurned`) and Exertion Level (1–10).
    public func syncMultiSportSession(_ session: MultiSportSession, athleteWeightKg: Double = 75.0) async throws -> UUID {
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
        case .physicalTherapy:
            config.activityType = .preparationAndRecovery
            config.locationType = .indoor
        case .mobility:
            config.activityType = .flexibility
            config.locationType = .indoor
        case .pilates:
            config.activityType = .pilates
            config.locationType = .indoor
        case .yoga:
            config.activityType = .yoga
            config.locationType = .indoor
        case .coreStability:
            config.activityType = .coreTraining
            config.locationType = .indoor
        case .walking:
            config.activityType = .walking
            config.locationType = .outdoor
        case .hiking:
            config.activityType = .hiking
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
            case .running, .walking, .hiking: distType = HKQuantityType(.distanceWalkingRunning)
            case .swimming: distType = HKQuantityType(.distanceSwimming)
            case .lifting, .physicalTherapy, .mobility, .pilates, .yoga, .coreStability: distType = nil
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

        // Always record active energy burn (explicit value or MET × body weight × effort estimate)
        let activeKcal = session.activeCalories ?? MultiSportSession.estimatedActiveCalories(
            discipline: session.discipline,
            durationSeconds: session.durationSeconds,
            weightKg: athleteWeightKg,
            effortScore: session.effortScore
        )
        samples.append(
            HKQuantitySample(
                type: HKQuantityType(.activeEnergyBurned),
                quantity: HKQuantity(unit: .kilocalorie(), doubleValue: max(1.0, activeKcal)),
                start: session.startDate,
                end: endDate
            )
        )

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
