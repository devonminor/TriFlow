import Foundation

/// A single structured interval step inside a cycling workout (compatible with .zwo).
public struct WorkoutStep: Codable, Identifiable, Equatable, Sendable {
    public enum Kind: String, Codable, Sendable {
        case warmup
        case steady
        case ramp
        case intervalOn
        case intervalOff
        case freeRide
        case cooldown
    }

    public struct TextCue: Codable, Equatable, Sendable {
        public var timeOffsetSeconds: TimeInterval
        public var message: String

        public init(timeOffsetSeconds: TimeInterval, message: String) {
            self.timeOffsetSeconds = timeOffsetSeconds
            self.message = message
        }
    }

    public var id: UUID
    public var kind: Kind
    public var name: String
    public var durationSeconds: TimeInterval
    /// Start target power as fraction of FTP (e.g., 0.75 = 75% FTP). Nil for Free Ride.
    public var startPowerFractionFTP: Double?
    /// End target power as fraction of FTP (differs from start for ramps/warmups/cooldowns).
    public var endPowerFractionFTP: Double?
    /// Optional fixed absolute target watts override (e.g., user wants "hold 180 W").
    public var fixedWatts: Int?
    public var targetCadenceRPM: Int?
    public var textCues: [TextCue]

    public init(
        id: UUID = UUID(),
        kind: Kind,
        name: String,
        durationSeconds: TimeInterval,
        startPowerFractionFTP: Double? = nil,
        endPowerFractionFTP: Double? = nil,
        fixedWatts: Int? = nil,
        targetCadenceRPM: Int? = nil,
        textCues: [TextCue] = []
    ) {
        self.id = id
        self.kind = kind
        self.name = name
        self.durationSeconds = durationSeconds
        self.startPowerFractionFTP = startPowerFractionFTP
        self.endPowerFractionFTP = endPowerFractionFTP ?? startPowerFractionFTP
        self.fixedWatts = fixedWatts
        self.targetCadenceRPM = targetCadenceRPM
        self.textCues = textCues
    }

    /// Computes target watts at a given elapsed time inside this step.
    public func targetWatts(atStepElapsed elapsed: TimeInterval, ftpWatts: Int) -> Int? {
        if kind == .freeRide { return nil }
        if let fixedWatts { return fixedWatts }
        guard let start = startPowerFractionFTP else { return nil }
        let end = endPowerFractionFTP ?? start
        let progress = durationSeconds > 0 ? min(1.0, max(0.0, elapsed / durationSeconds)) : 0.0
        let fraction = start + (end - start) * progress
        return max(30, Int((fraction * Double(ftpWatts)).rounded()))
    }

    public var usesERG: Bool {
        kind != .freeRide
    }
}

/// Complete structured cycling workout (built-in, custom, AI-generated, or imported from .zwo).
public struct StructuredWorkout: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var title: String
    public var author: String
    public var description: String
    public var tags: [String]
    public var steps: [WorkoutStep]

    public init(
        id: UUID = UUID(),
        title: String,
        author: String = "TriFlow",
        description: String = "",
        tags: [String] = [],
        steps: [WorkoutStep]
    ) {
        self.id = id
        self.title = title
        self.author = author
        self.description = description
        self.tags = tags
        self.steps = steps
    }

    public var totalDurationSeconds: TimeInterval {
        steps.reduce(0) { $0 + $1.durationSeconds }
    }

    /// Estimated TSS assuming athlete hits targets accurately at given FTP.
    public func estimatedTSS(ftpWatts: Int) -> Double {
        guard ftpWatts > 0 else { return 0 }
        var total = 0.0
        for step in steps {
            let avgFraction: Double
            if let fixed = step.fixedWatts {
                avgFraction = Double(fixed) / Double(ftpWatts)
            } else if let s = step.startPowerFractionFTP {
                let e = step.endPowerFractionFTP ?? s
                avgFraction = (s + e) / 2.0
            } else {
                avgFraction = 0.60
            }
            let hours = step.durationSeconds / 3600.0
            total += hours * avgFraction * avgFraction * 100.0
        }
        return total
    }

    /// Quick ERG target workout (e.g., "Hold 180W for 45 min").
    public static func quickERG(watts: Int, durationMinutes: Int = 45) -> StructuredWorkout {
        StructuredWorkout(
            title: "Quick ERG \(watts)W",
            author: "TriFlow",
            description: "Direct ERG wattage hold at \(watts) W. Toggle ERG off anytime for unrestricted Free Ride.",
            tags: ["ERG", "Quick Ride"],
            steps: [
                WorkoutStep(
                    kind: .steady,
                    name: "Hold \(watts) W",
                    durationSeconds: TimeInterval(durationMinutes * 60),
                    fixedWatts: watts
                )
            ]
        )
    }

    /// Built-in triathlon-focused cycling workouts.
    public static let builtInLibrary: [StructuredWorkout] = [
        StructuredWorkout(
            title: "Triathlon Aerobic Base (Z2)",
            author: "TriFlow",
            description: "Steady Zone 2 aerobic builder designed to pair cleanly with 4x/week lifting and swim/run volume.",
            tags: ["Triathlon", "Endurance", "Z2"],
            steps: [
                WorkoutStep(kind: .warmup, name: "Warm-up", durationSeconds: 600, startPowerFractionFTP: 0.45, endPowerFractionFTP: 0.68, targetCadenceRPM: 85),
                WorkoutStep(kind: .steady, name: "Aerobic Steady", durationSeconds: 2400, startPowerFractionFTP: 0.70, targetCadenceRPM: 88, textCues: [
                    .init(timeOffsetSeconds: 10, message: "Settle into aero position — smooth, relaxed Zone 2 effort.")
                ]),
                WorkoutStep(kind: .cooldown, name: "Cool-down", durationSeconds: 300, startPowerFractionFTP: 0.65, endPowerFractionFTP: 0.45)
            ]
        ),
        StructuredWorkout(
            title: "Sweet Spot 3×12 (70.3 Pacing)",
            author: "TriFlow",
            description: "Three 12-minute sweet spot blocks at 88–90% FTP to build sustainable triathlon bike-leg power.",
            tags: ["Triathlon", "Sweet Spot", "Z3-Z4"],
            steps: [
                WorkoutStep(kind: .warmup, name: "Warm-up", durationSeconds: 600, startPowerFractionFTP: 0.48, endPowerFractionFTP: 0.75, targetCadenceRPM: 88),
                WorkoutStep(kind: .intervalOn, name: "Sweet Spot 1", durationSeconds: 720, startPowerFractionFTP: 0.89, targetCadenceRPM: 90),
                WorkoutStep(kind: .intervalOff, name: "Recovery 1", durationSeconds: 240, startPowerFractionFTP: 0.55),
                WorkoutStep(kind: .intervalOn, name: "Sweet Spot 2", durationSeconds: 720, startPowerFractionFTP: 0.89, targetCadenceRPM: 90),
                WorkoutStep(kind: .intervalOff, name: "Recovery 2", durationSeconds: 240, startPowerFractionFTP: 0.55),
                WorkoutStep(kind: .intervalOn, name: "Sweet Spot 3", durationSeconds: 720, startPowerFractionFTP: 0.90, targetCadenceRPM: 90),
                WorkoutStep(kind: .cooldown, name: "Cool-down", durationSeconds: 360, startPowerFractionFTP: 0.62, endPowerFractionFTP: 0.45)
            ]
        ),
        StructuredWorkout(
            title: "Threshold Cruise 4×8",
            author: "TriFlow",
            description: "Four 8-minute threshold efforts at 98% FTP with 4-minute easy spins between.",
            tags: ["Threshold", "Z4"],
            steps: [
                WorkoutStep(kind: .warmup, name: "Warm-up", durationSeconds: 600, startPowerFractionFTP: 0.50, endPowerFractionFTP: 0.78),
                WorkoutStep(kind: .intervalOn, name: "Threshold 1", durationSeconds: 480, startPowerFractionFTP: 0.98, targetCadenceRPM: 92),
                WorkoutStep(kind: .intervalOff, name: "Recovery 1", durationSeconds: 240, startPowerFractionFTP: 0.52),
                WorkoutStep(kind: .intervalOn, name: "Threshold 2", durationSeconds: 480, startPowerFractionFTP: 0.98, targetCadenceRPM: 92),
                WorkoutStep(kind: .intervalOff, name: "Recovery 2", durationSeconds: 240, startPowerFractionFTP: 0.52),
                WorkoutStep(kind: .intervalOn, name: "Threshold 3", durationSeconds: 480, startPowerFractionFTP: 0.98, targetCadenceRPM: 92),
                WorkoutStep(kind: .intervalOff, name: "Recovery 3", durationSeconds: 240, startPowerFractionFTP: 0.52),
                WorkoutStep(kind: .intervalOn, name: "Threshold 4", durationSeconds: 480, startPowerFractionFTP: 0.98, targetCadenceRPM: 92),
                WorkoutStep(kind: .cooldown, name: "Cool-down", durationSeconds: 300, startPowerFractionFTP: 0.60, endPowerFractionFTP: 0.42)
            ]
        ),
        StructuredWorkout(
            title: "FTP Ramp Test",
            author: "TriFlow",
            description: "5-min warm-up followed by +20W every minute until exhaustion. FTP ≈ 75% of best 1-minute power.",
            tags: ["FTP Test", "Benchmark"],
            steps: {
                var steps: [WorkoutStep] = [
                    WorkoutStep(kind: .warmup, name: "Easy Warm-up", durationSeconds: 300, fixedWatts: 100, targetCadenceRPM: 85)
                ]
                for idx in 0..<18 {
                    let watts = 120 + idx * 20
                    steps.append(
                        WorkoutStep(
                            kind: .steady,
                            name: "Step \(idx + 1) — \(watts)W",
                            durationSeconds: 60,
                            fixedWatts: watts
                        )
                    )
                }
                steps.append(WorkoutStep(kind: .cooldown, name: "Cool-down", durationSeconds: 300, fixedWatts: 100))
                return steps
            }()
        )
    ]
}
