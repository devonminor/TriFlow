import Foundation

/// Cycling power training zones (Coggan / classic Zwift palette).
public enum PowerZone: Int, Codable, CaseIterable, Sendable {
    case recovery = 1     // <= 55% FTP
    case endurance = 2    // 56–75% FTP
    case tempo = 3        // 76–90% FTP
    case threshold = 4    // 91–105% FTP
    case vo2Max = 5       // 106–120% FTP
    case anaerobic = 6    // > 120% FTP

    public var label: String {
        switch self {
        case .recovery: return "Z1 Recovery"
        case .endurance: return "Z2 Endurance"
        case .tempo: return "Z3 Tempo"
        case .threshold: return "Z4 Threshold"
        case .vo2Max: return "Z5 VO2 Max"
        case .anaerobic: return "Z6 Anaerobic"
        }
    }

    public var shortCode: String { "Z\(rawValue)" }

    /// Hex color aligned with Zwift / zwo-trainer zone styling.
    public var hexColor: String {
        switch self {
        case .recovery: return "#8E9AAF"
        case .endurance: return "#338CFF"
        case .tempo: return "#34C759"
        case .threshold: return "#FFCC00"
        case .vo2Max: return "#FF6B35"
        case .anaerobic: return "#FF2D55"
        }
    }

    public static func zone(forWatts watts: Int, ftp: Int) -> PowerZone {
        guard ftp > 0 else { return .recovery }
        let ratio = Double(watts) / Double(ftp)
        switch ratio {
        case ..<0.56: return .recovery
        case ..<0.76: return .endurance
        case ..<0.91: return .tempo
        case ..<1.06: return .threshold
        case ..<1.21: return .vo2Max
        default: return .anaerobic
        }
    }
}

/// Active trainer resistance control mode.
public enum TrainerControlMode: String, Codable, CaseIterable, Identifiable, Sendable {
    /// Trainer holds exact target watts (e.g., 180W) regardless of cadence.
    case erg
    /// Unrestricted free riding with road-gradient resistance and 24-speed virtual shifting (for Zwift Cog) or real gears.
    case freeRide

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .erg: return "ERG"
        case .freeRide: return "Free Ride"
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        if raw == "erg" {
            self = .erg
        } else {
            self = .freeRide
        }
    }
}

/// World visual rendering style during indoor rides.
public enum WorldDisplayMode: String, Codable, CaseIterable, Identifiable, Sendable {
    /// Stylized 3D procedural virtual world (SceneKit Metal).
    case virtual3D
    /// Real-world 3D satellite flyover along imported GPX route (MapKit 3D).
    case liveMap3D
    /// Focused HUD + telemetry charts only (minimalist / compact).
    case dataOnly

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .virtual3D: return "Virtual World"
        case .liveMap3D: return "Live World"
        case .dataOnly: return "Data HUD"
        }
    }

    public var shortLabel: String {
        switch self {
        case .virtual3D: return "Virtual"
        case .liveMap3D: return "Live Map"
        case .dataOnly: return "Data"
        }
    }
}

/// Real-time 1 Hz cycling + dual heart-rate telemetry snapshot (also sent to Apple Watch).
public struct LiveTelemetry: Codable, Equatable, Sendable {
    public var timestamp: Date
    public var instantPowerWatts: Int
    public var threeSecondPowerWatts: Int
    public var targetPowerWatts: Int?
    public var cadenceRPM: Double
    public var speedMetersPerSecond: Double
    public var distanceMeters: Double
    public var elevationGainMeters: Double
    public var currentAltitudeMeters: Double
    public var currentGradePercent: Double
    /// Chest strap heart rate (e.g., Polar H10 via BLE 0x180D).
    public var chestHeartRateBPM: Int?
    /// Latest RR intervals in milliseconds from Polar H10 (for HRV / DFA α1).
    public var latestRRIntervalsMs: [Double]
    /// Apple Watch optical wrist heart rate streamed back from TriFlowWatch for live comparison.
    public var watchHeartRateBPM: Int?
    /// Virtual gear index (1...24) when virtual shifting is active.
    public var virtualGear: Int
    public var controlMode: TrainerControlMode
    public var elapsedSeconds: TimeInterval
    public var isPaused: Bool
    /// Optional GPS coordinates from active route for Live World & FIT recording.
    public var latitude: Double?
    public var longitude: Double?
    public var headingDegrees: Double?

    public init(
        timestamp: Date = Date(),
        instantPowerWatts: Int = 0,
        threeSecondPowerWatts: Int = 0,
        targetPowerWatts: Int? = nil,
        cadenceRPM: Double = 0,
        speedMetersPerSecond: Double = 0,
        distanceMeters: Double = 0,
        elevationGainMeters: Double = 0,
        currentAltitudeMeters: Double = 0,
        currentGradePercent: Double = 0,
        chestHeartRateBPM: Int? = nil,
        latestRRIntervalsMs: [Double] = [],
        watchHeartRateBPM: Int? = nil,
        virtualGear: Int = 12,
        controlMode: TrainerControlMode = .erg,
        elapsedSeconds: TimeInterval = 0,
        isPaused: Bool = false,
        latitude: Double? = nil,
        longitude: Double? = nil,
        headingDegrees: Double? = nil
    ) {
        self.timestamp = timestamp
        self.instantPowerWatts = instantPowerWatts
        self.threeSecondPowerWatts = threeSecondPowerWatts
        self.targetPowerWatts = targetPowerWatts
        self.cadenceRPM = cadenceRPM
        self.speedMetersPerSecond = speedMetersPerSecond
        self.distanceMeters = distanceMeters
        self.elevationGainMeters = elevationGainMeters
        self.currentAltitudeMeters = currentAltitudeMeters
        self.currentGradePercent = currentGradePercent
        self.chestHeartRateBPM = chestHeartRateBPM
        self.latestRRIntervalsMs = latestRRIntervalsMs
        self.watchHeartRateBPM = watchHeartRateBPM
        self.virtualGear = virtualGear
        self.controlMode = controlMode
        self.elapsedSeconds = elapsedSeconds
        self.isPaused = isPaused
        self.latitude = latitude
        self.longitude = longitude
        self.headingDegrees = headingDegrees
    }

    /// Difference between Apple Watch wrist HR and Polar H10 chest strap HR (Watch - Chest).
    public var watchVsChestHeartRateDelta: Int? {
        guard let watch = watchHeartRateBPM, let chest = chestHeartRateBPM else { return nil }
        return watch - chest
    }

    /// Best available HR for workout recording (prefers Polar H10 chest strap, falls back to Apple Watch).
    public var primaryHeartRateBPM: Int? {
        chestHeartRateBPM ?? watchHeartRateBPM
    }
}

/// Compact per-second recorded data point stored in ride history & encoded to FIT / HealthKit.
public struct RideSample: Codable, Equatable, Sendable {
    public var elapsedSeconds: TimeInterval
    public var timestamp: Date
    public var powerWatts: Int
    public var targetPowerWatts: Int?
    public var cadenceRPM: Double
    public var speedMetersPerSecond: Double
    public var distanceMeters: Double
    public var altitudeMeters: Double
    public var gradePercent: Double
    public var chestHeartRateBPM: Int?
    public var watchHeartRateBPM: Int?
    public var latitude: Double?
    public var longitude: Double?

    public init(
        elapsedSeconds: TimeInterval,
        timestamp: Date,
        powerWatts: Int,
        targetPowerWatts: Int? = nil,
        cadenceRPM: Double,
        speedMetersPerSecond: Double,
        distanceMeters: Double,
        altitudeMeters: Double,
        gradePercent: Double,
        chestHeartRateBPM: Int? = nil,
        watchHeartRateBPM: Int? = nil,
        latitude: Double? = nil,
        longitude: Double? = nil
    ) {
        self.elapsedSeconds = elapsedSeconds
        self.timestamp = timestamp
        self.powerWatts = powerWatts
        self.targetPowerWatts = targetPowerWatts
        self.cadenceRPM = cadenceRPM
        self.speedMetersPerSecond = speedMetersPerSecond
        self.distanceMeters = distanceMeters
        self.altitudeMeters = altitudeMeters
        self.gradePercent = gradePercent
        self.chestHeartRateBPM = chestHeartRateBPM
        self.watchHeartRateBPM = watchHeartRateBPM
        self.latitude = latitude
        self.longitude = longitude
    }
}

/// Summary statistics computed across recorded ride samples (NP, IF, TSS, kJ, HR comparison).
public struct RideSummaryStats: Codable, Equatable, Sendable {
    public var durationSeconds: TimeInterval
    public var distanceMeters: Double
    public var elevationGainMeters: Double
    public var averagePowerWatts: Int
    public var maxPowerWatts: Int
    public var normalizedPowerWatts: Int
    public var intensityFactor: Double
    public var trainingStressScore: Double
    public var workKilojoules: Double
    public var averageCadenceRPM: Double
    public var averageSpeedMetersPerSecond: Double
    public var averageChestHeartRateBPM: Int?
    public var maxChestHeartRateBPM: Int?
    public var averageWatchHeartRateBPM: Int?
    /// Mean absolute difference (bpm) between Apple Watch optical HR and Polar H10 chest strap.
    public var meanWatchVsChestHRDifference: Double?
    /// Suggested Apple Fitness Effort Score (1–10) derived from Intensity Factor and duration.
    public var suggestedEffortScore: Int

    public static func compute(from samples: [RideSample], ftpWatts: Int) -> RideSummaryStats {
        guard !samples.isEmpty else {
            return RideSummaryStats(
                durationSeconds: 0,
                distanceMeters: 0,
                elevationGainMeters: 0,
                averagePowerWatts: 0,
                maxPowerWatts: 0,
                normalizedPowerWatts: 0,
                intensityFactor: 0,
                trainingStressScore: 0,
                workKilojoules: 0,
                averageCadenceRPM: 0,
                averageSpeedMetersPerSecond: 0,
                averageChestHeartRateBPM: nil,
                maxChestHeartRateBPM: nil,
                averageWatchHeartRateBPM: nil,
                meanWatchVsChestHRDifference: nil,
                suggestedEffortScore: 3
            )
        }

        let count = Double(samples.count)
        let duration = max(samples.last?.elapsedSeconds ?? count, count)
        let distance = samples.last?.distanceMeters ?? 0

        var elevGain = 0.0
        for i in 1..<samples.count {
            let delta = samples[i].altitudeMeters - samples[i - 1].altitudeMeters
            if delta > 0 { elevGain += delta }
        }

        let powers = samples.map(\.powerWatts)
        let avgPower = Int((Double(powers.reduce(0, +)) / count).rounded())
        let maxPower = powers.max() ?? 0
        // Integrate actual elapsed-time deltas (watts × Δt) so mechanical work (kJ ≈ active kcal)
        // stays exact at both 1 Hz and variable/downsampled intervals.
        var totalJoules = 0.0
        if samples.count == 1 {
            totalJoules = Double(samples[0].powerWatts) * max(1.0, samples[0].elapsedSeconds)
        } else {
            for i in 1..<samples.count {
                let dt = max(0.0, min(60.0, samples[i].elapsedSeconds - samples[i - 1].elapsedSeconds))
                let segWatts = 0.5 * Double(samples[i - 1].powerWatts + samples[i].powerWatts)
                totalJoules += segWatts * dt
            }
            if totalJoules <= 0 {
                totalJoules = Double(powers.reduce(0, +))
            }
        }
        let workKJ = totalJoules / 1000.0

        // Normalized Power: 30-second rolling average raised to 4th power
        let np = computeNormalizedPower(powers: powers)
        let safeFTP = max(50.0, Double(ftpWatts))
        let intensityFactor = Double(np) / safeFTP
        let tss = (duration * Double(np) * intensityFactor) / (safeFTP * 3600.0) * 100.0

        let avgCadence = samples.map(\.cadenceRPM).reduce(0, +) / count
        let avgSpeed = samples.map(\.speedMetersPerSecond).reduce(0, +) / count

        let chestHRs = samples.compactMap(\.chestHeartRateBPM)
        let avgChestHR = chestHRs.isEmpty ? nil : Int((Double(chestHRs.reduce(0, +)) / Double(chestHRs.count)).rounded())
        let maxChestHR = chestHRs.max()

        let watchHRs = samples.compactMap(\.watchHeartRateBPM)
        let avgWatchHR = watchHRs.isEmpty ? nil : Int((Double(watchHRs.reduce(0, +)) / Double(watchHRs.count)).rounded())

        let pairedDiffs: [Double] = samples.compactMap { s in
            guard let c = s.chestHeartRateBPM, let w = s.watchHeartRateBPM else { return nil }
            return abs(Double(w - c))
        }
        let meanDiff = pairedDiffs.isEmpty ? nil : pairedDiffs.reduce(0, +) / Double(pairedDiffs.count)

        let suggestedEffort = suggestAppleEffortScore(intensityFactor: intensityFactor, durationSeconds: duration)

        return RideSummaryStats(
            durationSeconds: duration,
            distanceMeters: distance,
            elevationGainMeters: elevGain,
            averagePowerWatts: avgPower,
            maxPowerWatts: maxPower,
            normalizedPowerWatts: np,
            intensityFactor: intensityFactor,
            trainingStressScore: tss,
            workKilojoules: workKJ,
            averageCadenceRPM: avgCadence,
            averageSpeedMetersPerSecond: avgSpeed,
            averageChestHeartRateBPM: avgChestHR,
            maxChestHeartRateBPM: maxChestHR,
            averageWatchHeartRateBPM: avgWatchHR,
            meanWatchVsChestHRDifference: meanDiff,
            suggestedEffortScore: suggestedEffort
        )
    }

    private static func computeNormalizedPower(powers: [Int]) -> Int {
        guard powers.count >= 30 else {
            guard !powers.isEmpty else { return 0 }
            return Int((Double(powers.reduce(0, +)) / Double(powers.count)).rounded())
        }
        var windowSum = 0.0
        var fourthPowerSum = 0.0
        var windowCount = 0
        for i in 0..<powers.count {
            windowSum += Double(powers[i])
            if i >= 30 {
                windowSum -= Double(powers[i - 30])
            }
            if i >= 29 {
                let rollingAvg = windowSum / 30.0
                fourthPowerSum += pow(rollingAvg, 4.0)
                windowCount += 1
            }
        }
        guard windowCount > 0 else { return 0 }
        return Int(pow(fourthPowerSum / Double(windowCount), 0.25).rounded())
    }

    /// Maps cycling Intensity Factor + duration onto Apple Fitness's 1–10 Effort Scale.
    public static func suggestAppleEffortScore(intensityFactor: Double, durationSeconds: TimeInterval) -> Int {
        let baseScore: Double
        switch intensityFactor {
        case ..<0.55: baseScore = 2.0
        case ..<0.70: baseScore = 4.0
        case ..<0.82: baseScore = 5.5
        case ..<0.92: baseScore = 7.0
        case ..<1.02: baseScore = 8.5
        default: baseScore = 9.5
        }
        let durationBonus = durationSeconds > 5400 ? 1.0 : (durationSeconds > 3600 ? 0.5 : 0.0)
        return max(1, min(10, Int((baseScore + durationBonus).rounded())))
    }
}
