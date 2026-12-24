import Foundation

/// 24-speed virtual shifting and cycling road-physics engine.
/// Uses the open-spec cadence-driven virtual gearing method popularized by `zwo-trainer` so single-sprocket
/// Zwift Cog trainers (like KICKR CORE II) get crisp, realistic shifting across steep climbs and fast descents
/// over standard Bluetooth FTMS without proprietary Zwift firmware locks.
public enum VirtualShiftingEngine {
    private static let gravity: Double = 9.80665
    private static let airDensity: Double = 1.225 // kg/m^3 at sea level
    private static let defaultCdA: Double = 0.32  // m^2 (hoods / aero-tri average)
    private static let defaultCrr: Double = 0.0040

    /// Returns the exponentially-spaced gear ratio for a 1-based virtual gear index (1...totalGears).
    public static func gearRatio(for gear: Int, config: VirtualShiftingConfig) -> Double {
        let total = max(2, config.totalGears)
        let clamped = max(1, min(total, gear))
        let fraction = Double(clamped - 1) / Double(total - 1)
        // Geometric progression so every single click feels like an equal ~9% cadence step
        return config.minGearRatio * pow(config.maxGearRatio / config.minGearRatio, fraction)
    }

    /// Computes virtual wheel speed (m/s) from rider cadence and current virtual gear.
    public static func virtualSpeedMPS(cadenceRPM: Double, gear: Int, config: VirtualShiftingConfig) -> Double {
        guard cadenceRPM > 0 else { return 0 }
        let ratio = gearRatio(for: gear, config: config)
        return (cadenceRPM / 60.0) * ratio * config.wheelCircumferenceMeters
    }

    /// Computes target ERG watts the trainer should hold to simulate the given road grade in the selected virtual gear.
    public static func targetWattsForVirtualGear(
        cadenceRPM: Double,
        gear: Int,
        gradePercent: Double,
        riderMassKg: Double,
        bikeMassKg: Double,
        config: VirtualShiftingConfig
    ) -> Int {
        guard cadenceRPM >= 15 else { return 50 }
        let speed = virtualSpeedMPS(cadenceRPM: cadenceRPM, gear: gear, config: config)
        let totalMass = max(40.0, riderMassKg + bikeMassKg)

        // Scale slope by configured trainer difficulty with comfortable capping
        let scaledGrade = scaledTrainerGrade(
            roadGradePercent: gradePercent,
            trainerDifficulty: config.trainerDifficulty
        ) / 100.0
        let slopeAngle = atan(scaledGrade)

        let fGravity = totalMass * gravity * sin(slopeAngle)
        let fRolling = totalMass * gravity * cos(slopeAngle) * defaultCrr
        let fAero = 0.5 * airDensity * defaultCdA * speed * speed
        let totalForce = max(4.0, fGravity + fRolling + fAero) // small drivetrain floor on descents

        let watts = totalForce * speed
        return max(50, min(1500, Int(watts.rounded())))
    }

    /// Output policy for trainer resistance only — never alters virtual road speed physics.
    /// Clamps raw road grade to ±15%; when Trainer Difficulty < 100%, caps comfortable grade to ±8% before scaling.
    public static func scaledTrainerGrade(
        roadGradePercent: Double,
        trainerDifficulty: Double
    ) -> Double {
        guard roadGradePercent.isFinite else { return 0.0 }
        let difficulty = max(0.0, min(1.0, trainerDifficulty))
        let clamped = max(-15.0, min(15.0, roadGradePercent))
        if difficulty < 0.999 {
            return max(-8.0, min(8.0, clamped)) * difficulty
        }
        return clamped
    }

    /// Speed-aware exponential smoother for trainer grade changes so resistance ramps smoothly into climbs
    /// instead of jolting on sharp GPX elevation transitions, while releasing promptly when cresting.
    public static func smoothTrainerGrade(
        current: Double,
        target: Double,
        speedMPS: Double,
        dt: Double
    ) -> Double {
        let clampedDt = max(0.0, min(2.0, dt))
        guard clampedDt > 0 else { return current }
        let speed = max(0.0, speedMPS)
        let tau: Double
        if target > current + 0.05 {
            var riseTau = 0.50 + speed / gravity
            if current < 0.5 {
                riseTau += 0.70 * speed / gravity
            }
            tau = riseTau
        } else {
            tau = 0.30
        }
        var next = current + (target - current) * (1.0 - exp(-clampedDt / max(0.05, tau)))
        if abs(next - target) < 0.01 {
            next = target
        }
        return max(-15.0, min(15.0, next))
    }

    /// Solves steady-state road speed (m/s) from actual measured power (W) and road gradient (%)
    /// via Newton-Raphson iteration. Used to drive accurate virtual distance & 3D world speed in ERG and SIM modes.
    public static func solveRoadSpeedMPS(
        powerWatts: Double,
        gradePercent: Double,
        totalMassKg: Double,
        crr: Double = 0.0040,
        cda: Double = 0.32
    ) -> Double {
        guard powerWatts > 1.0 else { return 0.0 }
        let slopeAngle = atan(gradePercent / 100.0)
        let fStatic = max(40.0, totalMassKg) * gravity * (sin(slopeAngle) + cos(slopeAngle) * crr)
        let kAero = 0.5 * airDensity * cda

        // Solve: kAero * v^3 + fStatic * v - powerWatts = 0
        var v = 8.0 // initial guess ~18 mph
        for _ in 0..<12 {
            let f = kAero * v * v * v + fStatic * v - powerWatts
            let df = 3.0 * kAero * v * v + fStatic
            guard abs(df) > 1e-6 else { break }
            let next = v - f / df
            v = max(0.5, min(32.0, next))
        }
        return v
    }
}
