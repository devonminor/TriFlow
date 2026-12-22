import Foundation

/// Measurement system preference (defaults to Imperial per TriFlow onboarding).
public enum UnitSystem: String, Codable, CaseIterable, Identifiable, Sendable {
    case imperial
    case metric

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .imperial: return "Imperial (mi, mph, ft, lb)"
        case .metric: return "Metric (km, km/h, m, kg)"
        }
    }

    public var shortName: String {
        switch self {
        case .imperial: return "Imperial"
        case .metric: return "Metric"
        }
    }

    public var distanceSymbol: String { self == .imperial ? "mi" : "km" }
    public var speedSymbol: String { self == .imperial ? "mph" : "km/h" }
    public var elevationSymbol: String { self == .imperial ? "ft" : "m" }
    public var weightSymbol: String { self == .imperial ? "lb" : "kg" }

    /// Convert meters to display distance (miles or kilometers).
    public func formatDistance(meters: Double) -> Double {
        switch self {
        case .imperial: return meters / 1609.344
        case .metric: return meters / 1000.0
        }
    }

    /// Convert m/s to display speed (mph or km/h).
    public func formatSpeed(metersPerSecond: Double) -> Double {
        switch self {
        case .imperial: return metersPerSecond * 2.23693629
        case .metric: return metersPerSecond * 3.6
        }
    }

    /// Convert meters to display elevation (feet or meters).
    public func formatElevation(meters: Double) -> Double {
        switch self {
        case .imperial: return meters * 3.2808399
        case .metric: return meters
        }
    }

    /// Convert kilograms to display weight (lb or kg).
    public func formatWeight(kilograms: Double) -> Double {
        switch self {
        case .imperial: return kilograms * 2.20462262
        case .metric: return kilograms
        }
    }

    /// Convert display weight back into kilograms for cycling physics.
    public func toKilograms(displayWeight: Double) -> Double {
        switch self {
        case .imperial: return displayWeight / 2.20462262
        case .metric: return displayWeight
        }
    }
}

/// Supported UI language preferences (applied alongside system locale).
public enum AppLanguage: String, Codable, CaseIterable, Identifiable, Sendable {
    case system = "system"
    case english = "en"
    case spanish = "es"
    case french = "fr"
    case german = "de"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .system: return "System Default"
        case .english: return "English"
        case .spanish: return "Español"
        case .french: return "Français"
        case .german: return "Deutsch"
        }
    }

    public var locale: Locale {
        if self == .system { return .autoupdatingCurrent }
        return Locale(identifier: rawValue)
    }
}

/// Weekly triathlon & strength schedule targets.
public struct WeeklyTrainingTargets: Codable, Equatable, Sendable {
    public var strengthSessionsPerWeek: Int
    public var swimSessionsPerWeek: Int
    public var runSessionsPerWeek: Int
    public var bikeSessionsPerWeek: Int

    public init(
        strengthSessionsPerWeek: Int = 4,
        swimSessionsPerWeek: Int = 3,
        runSessionsPerWeek: Int = 3,
        bikeSessionsPerWeek: Int = 2
    ) {
        self.strengthSessionsPerWeek = strengthSessionsPerWeek
        self.swimSessionsPerWeek = swimSessionsPerWeek
        self.runSessionsPerWeek = runSessionsPerWeek
        self.bikeSessionsPerWeek = bikeSessionsPerWeek
    }
}

/// Virtual shifting configuration for Zwift Cog single-sprocket trainers.
public struct VirtualShiftingConfig: Codable, Equatable, Sendable {
    /// Enabled by default for Zwift Cog setups.
    public var isEnabled: Bool
    /// Number of virtual gears (matches Zwift's 24-speed drivetrain).
    public var totalGears: Int
    /// Default starting gear when entering SIM/Free Ride mode.
    public var startGear: Int
    /// Minimum gear ratio (climbing gear, e.g. 0.75 ~ 30x40).
    public var minGearRatio: Double
    /// Maximum gear ratio (descent/sprint gear, e.g. 5.49 ~ 55x10).
    public var maxGearRatio: Double
    /// Trainer difficulty multiplier (0.0...1.0; 0.75 = 75% gradient feel).
    public var trainerDifficulty: Double
    /// Wheel circumference in meters (700x28c road tire = 2.136 m).
    public var wheelCircumferenceMeters: Double

    public init(
        isEnabled: Bool = true,
        totalGears: Int = 24,
        startGear: Int = 12,
        minGearRatio: Double = 0.75,
        maxGearRatio: Double = 5.49,
        trainerDifficulty: Double = 0.75,
        wheelCircumferenceMeters: Double = 2.136
    ) {
        self.isEnabled = isEnabled
        self.totalGears = totalGears
        self.startGear = startGear
        self.minGearRatio = minGearRatio
        self.maxGearRatio = maxGearRatio
        self.trainerDifficulty = trainerDifficulty
        self.wheelCircumferenceMeters = wheelCircumferenceMeters
    }
}

/// Core athlete profile and app preferences.
public struct AthleteSettings: Codable, Equatable, Sendable {
    public var hasCompletedOnboarding: Bool
    public var name: String
    public var age: Int
    public var unitSystem: UnitSystem
    public var language: AppLanguage
    /// Rider body mass in kilograms (stored internally in SI; displayed in lb/kg).
    public var weightKg: Double
    /// Bike + gear mass in kilograms.
    public var bikeWeightKg: Double
    /// Functional Threshold Power in watts.
    public var ftpWatts: Int
    /// Max heart rate in bpm.
    public var maxHeartRate: Int
    /// Resting heart rate in bpm.
    public var restingHeartRate: Int
    /// Auto-pause workout when cadence and power drop to 0 for 3+ seconds.
    public var autoPauseEnabled: Bool
    /// Anti-death-spiral guard in ERG mode (eases power if cadence drops below threshold).
    public var ergRecoveryGuardEnabled: Bool
    /// Display 3-second rolling power instead of raw 1-second watts.
    public var threeSecondPowerSmoothing: Bool
    public var virtualShifting: VirtualShiftingConfig
    public var weeklyTargets: WeeklyTrainingTargets
    /// Auto-sync finished rides to Apple Health / Fitness (including iOS 18 Effort Score).
    public var autoSyncHealthKit: Bool
    /// Auto-upload finished rides to Strava when connected.
    public var autoSyncStrava: Bool

    public init(
        hasCompletedOnboarding: Bool = false,
        name: String = "",
        age: Int = 30,
        unitSystem: UnitSystem = .imperial,
        language: AppLanguage = .system,
        weightKg: Double = 77.11, // ~170 lb
        bikeWeightKg: Double = 8.5, // ~18.7 lb
        ftpWatts: Int = 220,
        maxHeartRate: Int = 187,
        restingHeartRate: Int = 52,
        autoPauseEnabled: Bool = true,
        ergRecoveryGuardEnabled: Bool = true,
        threeSecondPowerSmoothing: Bool = true,
        virtualShifting: VirtualShiftingConfig = VirtualShiftingConfig(),
        weeklyTargets: WeeklyTrainingTargets = WeeklyTrainingTargets(),
        autoSyncHealthKit: Bool = true,
        autoSyncStrava: Bool = false
    ) {
        self.hasCompletedOnboarding = hasCompletedOnboarding
        self.name = name
        self.age = age
        self.unitSystem = unitSystem
        self.language = language
        self.weightKg = weightKg
        self.bikeWeightKg = bikeWeightKg
        self.ftpWatts = ftpWatts
        self.maxHeartRate = maxHeartRate
        self.restingHeartRate = restingHeartRate
        self.autoPauseEnabled = autoPauseEnabled
        self.ergRecoveryGuardEnabled = ergRecoveryGuardEnabled
        self.threeSecondPowerSmoothing = threeSecondPowerSmoothing
        self.virtualShifting = virtualShifting
        self.weeklyTargets = weeklyTargets
        self.autoSyncHealthKit = autoSyncHealthKit
        self.autoSyncStrava = autoSyncStrava
    }

    /// Tanaka formula for estimated max HR from age.
    public static func estimatedMaxHR(age: Int) -> Int {
        max(120, min(220, Int((208.0 - 0.7 * Double(age)).rounded())))
    }
}
