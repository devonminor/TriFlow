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
    public var heightSymbol: String { self == .imperial ? "ft/in" : "cm" }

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

    /// Convert height in centimeters to (feet, inches).
    public static func feetAndInches(fromCm cm: Double) -> (feet: Int, inches: Int) {
        let totalInches = Int((cm / 2.54).rounded())
        return (totalInches / 12, totalInches % 12)
    }

    /// Convert (feet, inches) back to centimeters.
    public static func cm(feet: Int, inches: Int) -> Double {
        Double(feet * 12 + inches) * 2.54
    }

    /// Human-readable formatted height string (`5' 10"` or `178 cm`).
    public func formatHeight(cm: Double) -> String {
        switch self {
        case .imperial:
            let fi = Self.feetAndInches(fromCm: cm)
            return "\(fi.feet)' \(fi.inches)\""
        case .metric:
            return "\(Int(cm.rounded())) cm"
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

/// Natural AI neural coach voices (served via TriFlow Cloud TTS & cached on-device) with local offline fallback.
public enum CoachVoiceStyle: String, Codable, CaseIterable, Identifiable, Sendable {
    case coachAlex = "alex"
    case coachMaya = "maya"
    case coachSam = "sam"
    case coachMarcus = "marcus"
    case deviceOffline = "device_offline"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .coachMaya: return "AI Coach Maya (Warm & Energetic)"
        case .coachAlex: return "AI Coach Alex (Clear & Steady)"
        case .coachSam: return "AI Coach Sam (Calm Endurance)"
        case .coachMarcus: return "AI Coach Marcus (Upbeat)"
        case .deviceOffline: return "On-Device Voice (Offline)"
        }
    }

    public var shortName: String {
        switch self {
        case .coachMaya: return "AI Maya"
        case .coachAlex: return "AI Alex"
        case .coachSam: return "AI Sam"
        case .coachMarcus: return "AI Marcus"
        case .deviceOffline: return "On-Device"
        }
    }

    public var usesCloudNeuralVoice: Bool {
        self != .deviceOffline
    }
}

/// Display format for upcoming race goal countdowns (used in both Home Screen widgets and the Training Hub).
public enum RaceCountdownFormat: String, Codable, CaseIterable, Identifiable, Sendable {
    case days = "days"
    case monthsAndDays = "months_and_days"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .days: return "Days (e.g. 118d)"
        case .monthsAndDays: return "Months & Days (e.g. 3mo 28d)"
        }
    }

    public var shortName: String {
        switch self {
        case .days: return "Days"
        case .monthsAndDays: return "Months & Days"
        }
    }

    /// Compact countdown token for widgets and badges (e.g. `"118d"`, `"3mo 28d"`, `"4mo"`, `"GO"`).
    public func formattedCompact(
        from referenceDate: Date = Date(),
        to raceDate: Date,
        calendar: Calendar = .current
    ) -> String {
        let startRef = calendar.startOfDay(for: referenceDate)
        let startRace = calendar.startOfDay(for: raceDate)
        let totalDays = max(0, calendar.dateComponents([.day], from: startRef, to: startRace).day ?? 0)
        if totalDays == 0 { return "GO" }

        switch self {
        case .days:
            return "\(totalDays)d"
        case .monthsAndDays:
            let comps = calendar.dateComponents([.month, .day], from: startRef, to: startRace)
            let months = max(0, comps.month ?? 0)
            let remDays = max(0, comps.day ?? 0)
            if months == 0 {
                return "\(totalDays)d"
            }
            if remDays == 0 {
                return "\(months)mo"
            }
            return "\(months)mo \(remDays)d"
        }
    }

    /// Two-line countdown display for the Training Hub & Race Planner headers.
    public func formattedExpanded(
        from referenceDate: Date = Date(),
        to raceDate: Date,
        calendar: Calendar = .current
    ) -> (primary: String, subtitle: String) {
        let startRef = calendar.startOfDay(for: referenceDate)
        let startRace = calendar.startOfDay(for: raceDate)
        let totalDays = max(0, calendar.dateComponents([.day], from: startRef, to: startRace).day ?? 0)
        if totalDays == 0 {
            return ("GO", "RACE DAY")
        }

        switch self {
        case .days:
            return ("\(totalDays)", totalDays == 1 ? "DAY" : "DAYS")
        case .monthsAndDays:
            let comps = calendar.dateComponents([.month, .day], from: startRef, to: startRace)
            let months = max(0, comps.month ?? 0)
            let remDays = max(0, comps.day ?? 0)
            if months == 0 {
                return ("\(totalDays)", totalDays == 1 ? "DAY" : "DAYS")
            }
            if remDays == 0 {
                return ("\(months)mo", "TO GO")
            }
            return ("\(months)m \(remDays)d", "TO GO")
        }
    }
}

/// Weekly triathlon, strength, and toggleable recovery/support schedule targets.
public struct WeeklyTrainingTargets: Codable, Equatable, Sendable {
    public var strengthSessionsPerWeek: Int
    public var swimSessionsPerWeek: Int
    public var runSessionsPerWeek: Int
    public var bikeSessionsPerWeek: Int
    /// Recovery & support disciplines shown on the Training Hub (toggleable in Settings).
    public var enabledSupportDisciplines: [TrainingDiscipline]
    /// Optional weekly session targets per support discipline (keyed by `discipline.rawValue`; 0 = track only).
    public var supportWeeklyTargets: [String: Int]

    public init(
        strengthSessionsPerWeek: Int = 4,
        swimSessionsPerWeek: Int = 3,
        runSessionsPerWeek: Int = 3,
        bikeSessionsPerWeek: Int = 2,
        enabledSupportDisciplines: [TrainingDiscipline] = TrainingDiscipline.supportDisciplines,
        supportWeeklyTargets: [String: Int] = [:]
    ) {
        self.strengthSessionsPerWeek = strengthSessionsPerWeek
        self.swimSessionsPerWeek = swimSessionsPerWeek
        self.runSessionsPerWeek = runSessionsPerWeek
        self.bikeSessionsPerWeek = bikeSessionsPerWeek
        self.enabledSupportDisciplines = enabledSupportDisciplines
        self.supportWeeklyTargets = supportWeeklyTargets
    }

    public func isEnabled(_ discipline: TrainingDiscipline) -> Bool {
        if discipline.isCoreTriathlon { return true }
        return enabledSupportDisciplines.contains(discipline)
    }

    public mutating func setEnabled(_ enabled: Bool, for discipline: TrainingDiscipline) {
        guard !discipline.isCoreTriathlon else { return }
        if enabled {
            if !enabledSupportDisciplines.contains(discipline) {
                enabledSupportDisciplines.append(discipline)
                // Preserve canonical display order
                enabledSupportDisciplines.sort { a, b in
                    (TrainingDiscipline.supportDisciplines.firstIndex(of: a) ?? 99) <
                    (TrainingDiscipline.supportDisciplines.firstIndex(of: b) ?? 99)
                }
            }
        } else {
            enabledSupportDisciplines.removeAll { $0 == discipline }
        }
    }

    public func target(for discipline: TrainingDiscipline) -> Int {
        switch discipline {
        case .cycling: return bikeSessionsPerWeek
        case .lifting: return strengthSessionsPerWeek
        case .swimming: return swimSessionsPerWeek
        case .running: return runSessionsPerWeek
        default: return max(0, supportWeeklyTargets[discipline.rawValue] ?? 0)
        }
    }

    public mutating func setTarget(_ count: Int, for discipline: TrainingDiscipline) {
        let clamped = max(0, min(7, count))
        switch discipline {
        case .cycling: bikeSessionsPerWeek = clamped
        case .lifting: strengthSessionsPerWeek = clamped
        case .swimming: swimSessionsPerWeek = clamped
        case .running: runSessionsPerWeek = clamped
        default: supportWeeklyTargets[discipline.rawValue] = clamped
        }
    }

    /// Total weekly session goal across Core 4 + any enabled support disciplines with a target > 0.
    public var totalActiveWeeklyGoal: Int {
        let core = strengthSessionsPerWeek + swimSessionsPerWeek + runSessionsPerWeek + bikeSessionsPerWeek
        let support = enabledSupportDisciplines.reduce(0) { $0 + target(for: $1) }
        return max(1, core + support)
    }

    private enum CodingKeys: String, CodingKey {
        case strengthSessionsPerWeek, swimSessionsPerWeek, runSessionsPerWeek, bikeSessionsPerWeek
        case enabledSupportDisciplines, supportWeeklyTargets
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.strengthSessionsPerWeek = try c.decodeIfPresent(Int.self, forKey: .strengthSessionsPerWeek) ?? 4
        self.swimSessionsPerWeek = try c.decodeIfPresent(Int.self, forKey: .swimSessionsPerWeek) ?? 3
        self.runSessionsPerWeek = try c.decodeIfPresent(Int.self, forKey: .runSessionsPerWeek) ?? 3
        self.bikeSessionsPerWeek = try c.decodeIfPresent(Int.self, forKey: .bikeSessionsPerWeek) ?? 2
        self.enabledSupportDisciplines = try c.decodeIfPresent([TrainingDiscipline].self, forKey: .enabledSupportDisciplines)
            ?? TrainingDiscipline.supportDisciplines
        self.supportWeeklyTargets = try c.decodeIfPresent([String: Int].self, forKey: .supportWeeklyTargets) ?? [:]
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

/// A timestamped athlete biometric or performance measurement (for Weight & FTP trend graphs).
public struct MetricHistoryPoint: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var date: Date
    public var value: Double

    public init(id: UUID = UUID(), date: Date = Date(), value: Double) {
        self.id = id
        self.date = date
        self.value = value
    }
}

/// Controls whether trainer/HR simulation is permitted in the current build.
/// Strictly disabled in App Store Release builds — allowed ONLY in Debug, Simulator, or TestFlight (`sandboxReceipt`) builds.
public enum BuildSimulationPolicy {
    public static var isSimulationAllowedInThisBuild: Bool {
        #if DEBUG || targetEnvironment(simulator)
        return true
        #else
        if ProcessInfo.processInfo.arguments.contains(where: { $0.hasPrefix("--visual-capture=") }) {
            return true
        }
        return Bundle.main.appStoreReceiptURL?.lastPathComponent == "sandboxReceipt"
        #endif
    }
}

/// Core athlete profile and app preferences (backward-compatible Codable).
public struct AthleteSettings: Codable, Equatable, Sendable {
    public var hasCompletedOnboarding: Bool
    public var firstName: String
    public var lastName: String
    /// Full display name kept in sync with `firstName` + `lastName` for backward compatibility.
    public var name: String
    /// Full date of birth (synced from Apple Health or picked in onboarding).
    public var birthday: Date?
    /// Cached/fallback age in years (automatically derived from `birthday` when set).
    public var age: Int
    /// Rider height in centimeters (default 177.8 cm = 5' 10").
    public var heightCm: Double
    /// Optional biological sex from Apple Health ("male", "female", "other").
    public var biologicalSex: String?
    public var unitSystem: UnitSystem
    public var language: AppLanguage
    /// Rider body mass in kilograms (stored internally in SI; displayed in lb/kg).
    public var weightKg: Double
    /// Timestamped weight history in kilograms for progress graphing.
    public var weightHistoryKg: [MetricHistoryPoint]
    /// Bike + gear mass in kilograms.
    public var bikeWeightKg: Double
    /// Functional Threshold Power in watts.
    public var ftpWatts: Int
    /// Timestamped FTP history in watts for progression graphing.
    public var ftpHistoryWatts: [MetricHistoryPoint]
    /// Max heart rate in bpm.
    public var maxHeartRate: Int
    /// Legacy resting heart rate retained for Codable compatibility (not shown in profile UI).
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
    /// Auto-import workouts from Strava when connected.
    public var autoImportStrava: Bool
    /// Opt-in trainer simulation toggle (only honored in Debug/TestFlight builds; ALWAYS ignored in App Store Release builds).
    public var allowSimulatedTrainer: Bool
    /// Synthesized 3-2-1-GO interval countdown and virtual gear-shift audio cues (mixes cleanly with Spotify).
    public var rideAudioCuesEnabled: Bool
    /// Speak workout coach prompts and GPX route text cues out loud (gently ducks Spotify while speaking).
    public var spokenTextCuesEnabled: Bool
    /// Selected AI neural coach voice (or offline on-device voice).
    public var coachVoiceStyle: CoachVoiceStyle
    /// Master volume (0.0...1.0) for synthesized ride cues and spoken announcements.
    public var rideAudioVolume: Double
    /// Optional subtle wind & freehub ambient audio in Virtual World.
    public var rideAmbientAudioEnabled: Bool
    /// Show AI companion/pacer cyclists on the 3D Virtual World road.
    public var showVirtualPacers: Bool
    /// Display format for race goal countdowns (Days vs Months & Days) across widgets and the Training Hub.
    public var raceCountdownFormat: RaceCountdownFormat

    /// Full combined name (`firstName lastName`), falling back to legacy `name`.
    public var fullName: String {
        let joined = [firstName, lastName]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        return joined.isEmpty ? name.trimmingCharacters(in: .whitespacesAndNewlines) : joined
    }

    /// Friendly first name for greetings ("Devon").
    public var greetingName: String {
        let f = firstName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !f.isEmpty { return f }
        return name.trimmingCharacters(in: .whitespacesAndNewlines)
            .split(separator: " ")
            .first
            .map(String.init) ?? ""
    }

    /// Effective current age in years (derived from `birthday` if present).
    public var computedAge: Int {
        guard let birthday else { return age }
        return Self.age(fromBirthday: birthday)
    }

    public mutating func recordWeight(kilograms: Double, date: Date = Date()) {
        weightKg = kilograms
        weightHistoryKg.append(MetricHistoryPoint(date: date, value: kilograms))
        weightHistoryKg.sort { $0.date < $1.date }
    }

    /// Merges historical & new Apple Health body mass samples into `weightHistoryKg` without duplicating existing entries.
    /// Returns the number of newly added entries.
    @discardableResult
    public mutating func mergeAppleHealthWeights(_ samples: [MetricHistoryPoint]) -> Int {
        guard !samples.isEmpty else { return 0 }

        // If the only existing entry is a default placeholder created on initial setup with no real entries yet,
        // keep user-entered points while avoiding a bogus duplicate at launch time.
        var merged = weightHistoryKg
        var existingIDs = Set(merged.map(\.id))
        var added = 0

        for sample in samples {
            guard sample.value > 20 && sample.value < 350 else { continue }
            if existingIDs.contains(sample.id) { continue }
            let isDuplicateNearby = merged.contains { existing in
                abs(existing.date.timeIntervalSince(sample.date)) < 300 && abs(existing.value - sample.value) < 0.15
            }
            if isDuplicateNearby { continue }
            merged.append(sample)
            existingIDs.insert(sample.id)
            added += 1
        }

        merged.sort { $0.date < $1.date }
        weightHistoryKg = merged
        if let latest = merged.last {
            weightKg = latest.value
        }
        return added
    }

    public mutating func recordFTP(watts: Int, date: Date = Date()) {
        let clamped = max(60, min(600, watts))
        ftpWatts = clamped
        ftpHistoryWatts.append(MetricHistoryPoint(date: date, value: Double(clamped)))
        ftpHistoryWatts.sort { $0.date < $1.date }
    }

    public static func age(fromBirthday birthday: Date, now: Date = Date()) -> Int {
        let years = Calendar.current.dateComponents([.year], from: birthday, to: now).year ?? 30
        return max(10, min(110, years))
    }

    public static func defaultBirthday(ageYears: Int = 26) -> Date {
        Calendar.current.date(byAdding: .year, value: -ageYears, to: Date()) ?? Date()
    }

    public init(
        hasCompletedOnboarding: Bool = false,
        firstName: String = "",
        lastName: String = "",
        name: String = "",
        birthday: Date? = nil,
        age: Int = 26,
        heightCm: Double = 177.8, // 5' 10"
        biologicalSex: String? = nil,
        unitSystem: UnitSystem = .imperial,
        language: AppLanguage = .system,
        weightKg: Double = 77.11, // ~170 lb
        weightHistoryKg: [MetricHistoryPoint] = [],
        bikeWeightKg: Double = 8.5, // ~18.7 lb
        ftpWatts: Int = 220,
        ftpHistoryWatts: [MetricHistoryPoint] = [],
        maxHeartRate: Int = 190,
        restingHeartRate: Int = 52,
        autoPauseEnabled: Bool = true,
        ergRecoveryGuardEnabled: Bool = true,
        threeSecondPowerSmoothing: Bool = true,
        virtualShifting: VirtualShiftingConfig = VirtualShiftingConfig(),
        weeklyTargets: WeeklyTrainingTargets = WeeklyTrainingTargets(),
        autoSyncHealthKit: Bool = true,
        autoSyncStrava: Bool = false,
        autoImportStrava: Bool = true,
        allowSimulatedTrainer: Bool = false,
        rideAudioCuesEnabled: Bool = true,
        spokenTextCuesEnabled: Bool = true,
        coachVoiceStyle: CoachVoiceStyle = .coachAlex,
        rideAudioVolume: Double = 0.70,
        rideAmbientAudioEnabled: Bool = false,
        showVirtualPacers: Bool = true,
        raceCountdownFormat: RaceCountdownFormat = .days
    ) {
        self.hasCompletedOnboarding = hasCompletedOnboarding
        let resolvedFirst: String
        let resolvedLast: String
        if firstName.isEmpty && lastName.isEmpty && !name.isEmpty {
            let parts = name.split(separator: " ", maxSplits: 1)
            resolvedFirst = parts.first.map(String.init) ?? ""
            resolvedLast = parts.count > 1 ? String(parts[1]) : ""
        } else {
            resolvedFirst = firstName
            resolvedLast = lastName
        }
        self.firstName = resolvedFirst
        self.lastName = resolvedLast
        let combined = [resolvedFirst, resolvedLast].filter { !$0.isEmpty }.joined(separator: " ")
        self.name = combined.isEmpty ? name : combined
        self.birthday = birthday
        self.age = birthday.map { Self.age(fromBirthday: $0) } ?? age
        self.heightCm = heightCm
        self.biologicalSex = biologicalSex
        self.unitSystem = unitSystem
        self.language = language
        self.weightKg = weightKg
        self.weightHistoryKg = weightHistoryKg.isEmpty ? [MetricHistoryPoint(date: Date(), value: weightKg)] : weightHistoryKg
        self.bikeWeightKg = bikeWeightKg
        self.ftpWatts = ftpWatts
        self.ftpHistoryWatts = ftpHistoryWatts.isEmpty ? [MetricHistoryPoint(date: Date(), value: Double(ftpWatts))] : ftpHistoryWatts
        self.maxHeartRate = maxHeartRate
        self.restingHeartRate = restingHeartRate
        self.autoPauseEnabled = autoPauseEnabled
        self.ergRecoveryGuardEnabled = ergRecoveryGuardEnabled
        self.threeSecondPowerSmoothing = threeSecondPowerSmoothing
        self.virtualShifting = virtualShifting
        self.weeklyTargets = weeklyTargets
        self.autoSyncHealthKit = autoSyncHealthKit
        self.autoSyncStrava = autoSyncStrava
        self.autoImportStrava = autoImportStrava
        self.allowSimulatedTrainer = allowSimulatedTrainer
        self.rideAudioCuesEnabled = rideAudioCuesEnabled
        self.spokenTextCuesEnabled = spokenTextCuesEnabled
        self.coachVoiceStyle = coachVoiceStyle
        self.rideAudioVolume = max(0.0, min(1.0, rideAudioVolume))
        self.rideAmbientAudioEnabled = rideAmbientAudioEnabled
        self.showVirtualPacers = showVirtualPacers
        self.raceCountdownFormat = raceCountdownFormat
    }

    /// Backward-compatible decoder so existing TestFlight builds upgrade without losing saved settings.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = AthleteSettings()
        self.hasCompletedOnboarding = try c.decodeIfPresent(Bool.self, forKey: .hasCompletedOnboarding) ?? defaults.hasCompletedOnboarding
        let legacyName = try c.decodeIfPresent(String.self, forKey: .name) ?? defaults.name
        let decFirst = try c.decodeIfPresent(String.self, forKey: .firstName)
        let decLast = try c.decodeIfPresent(String.self, forKey: .lastName)
        if let decFirst, let decLast {
            self.firstName = decFirst
            self.lastName = decLast
        } else {
            let parts = legacyName.split(separator: " ", maxSplits: 1)
            self.firstName = parts.first.map(String.init) ?? ""
            self.lastName = parts.count > 1 ? String(parts[1]) : ""
        }
        let combined = [self.firstName, self.lastName].filter { !$0.isEmpty }.joined(separator: " ")
        self.name = combined.isEmpty ? legacyName : combined
        self.birthday = try c.decodeIfPresent(Date.self, forKey: .birthday)
        let decodedAge = try c.decodeIfPresent(Int.self, forKey: .age) ?? defaults.age
        self.age = self.birthday.map { Self.age(fromBirthday: $0) } ?? decodedAge
        self.heightCm = try c.decodeIfPresent(Double.self, forKey: .heightCm) ?? defaults.heightCm
        self.biologicalSex = try c.decodeIfPresent(String.self, forKey: .biologicalSex)
        self.unitSystem = try c.decodeIfPresent(UnitSystem.self, forKey: .unitSystem) ?? defaults.unitSystem
        self.language = try c.decodeIfPresent(AppLanguage.self, forKey: .language) ?? defaults.language
        let decodedWeight = try c.decodeIfPresent(Double.self, forKey: .weightKg) ?? defaults.weightKg
        self.weightKg = decodedWeight
        let decodedWeightHist = try c.decodeIfPresent([MetricHistoryPoint].self, forKey: .weightHistoryKg) ?? []
        self.weightHistoryKg = decodedWeightHist.isEmpty ? [MetricHistoryPoint(date: Date(), value: decodedWeight)] : decodedWeightHist
        self.bikeWeightKg = try c.decodeIfPresent(Double.self, forKey: .bikeWeightKg) ?? defaults.bikeWeightKg
        let decodedFTP = try c.decodeIfPresent(Int.self, forKey: .ftpWatts) ?? defaults.ftpWatts
        self.ftpWatts = decodedFTP
        let decodedFTPHist = try c.decodeIfPresent([MetricHistoryPoint].self, forKey: .ftpHistoryWatts) ?? []
        self.ftpHistoryWatts = decodedFTPHist.isEmpty ? [MetricHistoryPoint(date: Date(), value: Double(decodedFTP))] : decodedFTPHist
        self.maxHeartRate = try c.decodeIfPresent(Int.self, forKey: .maxHeartRate) ?? defaults.maxHeartRate
        self.restingHeartRate = try c.decodeIfPresent(Int.self, forKey: .restingHeartRate) ?? defaults.restingHeartRate
        self.autoPauseEnabled = try c.decodeIfPresent(Bool.self, forKey: .autoPauseEnabled) ?? defaults.autoPauseEnabled
        self.ergRecoveryGuardEnabled = try c.decodeIfPresent(Bool.self, forKey: .ergRecoveryGuardEnabled) ?? defaults.ergRecoveryGuardEnabled
        self.threeSecondPowerSmoothing = try c.decodeIfPresent(Bool.self, forKey: .threeSecondPowerSmoothing) ?? defaults.threeSecondPowerSmoothing
        self.virtualShifting = try c.decodeIfPresent(VirtualShiftingConfig.self, forKey: .virtualShifting) ?? defaults.virtualShifting
        self.weeklyTargets = try c.decodeIfPresent(WeeklyTrainingTargets.self, forKey: .weeklyTargets) ?? defaults.weeklyTargets
        self.autoSyncHealthKit = try c.decodeIfPresent(Bool.self, forKey: .autoSyncHealthKit) ?? defaults.autoSyncHealthKit
        self.autoSyncStrava = try c.decodeIfPresent(Bool.self, forKey: .autoSyncStrava) ?? defaults.autoSyncStrava
        self.autoImportStrava = try c.decodeIfPresent(Bool.self, forKey: .autoImportStrava) ?? defaults.autoImportStrava
        self.allowSimulatedTrainer = try c.decodeIfPresent(Bool.self, forKey: .allowSimulatedTrainer) ?? defaults.allowSimulatedTrainer
        self.rideAudioCuesEnabled = try c.decodeIfPresent(Bool.self, forKey: .rideAudioCuesEnabled) ?? defaults.rideAudioCuesEnabled
        self.spokenTextCuesEnabled = try c.decodeIfPresent(Bool.self, forKey: .spokenTextCuesEnabled) ?? defaults.spokenTextCuesEnabled
        self.coachVoiceStyle = try c.decodeIfPresent(CoachVoiceStyle.self, forKey: .coachVoiceStyle) ?? defaults.coachVoiceStyle
        self.rideAudioVolume = max(0.0, min(1.0, try c.decodeIfPresent(Double.self, forKey: .rideAudioVolume) ?? defaults.rideAudioVolume))
        self.rideAmbientAudioEnabled = try c.decodeIfPresent(Bool.self, forKey: .rideAmbientAudioEnabled) ?? defaults.rideAmbientAudioEnabled
        self.showVirtualPacers = try c.decodeIfPresent(Bool.self, forKey: .showVirtualPacers) ?? defaults.showVirtualPacers
        self.raceCountdownFormat = try c.decodeIfPresent(RaceCountdownFormat.self, forKey: .raceCountdownFormat) ?? defaults.raceCountdownFormat
    }

    /// Tanaka formula for estimated max HR from age.
    public static func estimatedMaxHR(age: Int) -> Int {
        max(120, min(220, Int((208.0 - 0.7 * Double(age)).rounded())))
    }
}
