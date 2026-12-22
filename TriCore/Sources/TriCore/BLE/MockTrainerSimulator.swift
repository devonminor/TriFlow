import Foundation

/// Realistic 1 Hz virtual KICKR CORE II + Polar H10 simulator so you can test ERG workouts,
/// virtual shifting, Virtual/Live 3D worlds, HealthKit, and Strava without hooking up hardware.
public final class MockTrainerSimulator: @unchecked Sendable {
    private var currentPower: Double = 150
    private var currentCadence: Double = 86
    private var currentHR: Double = 128
    private var targetPowerWatts: Int? = 180
    private var targetResistancePercent: Double = 35
    private var simGradePercent: Double = 0
    private var mode: TrainerControlMode = .erg
    private var tickCount: Int = 0

    public init() {}

    public func setTargetPower(_ watts: Int) {
        mode = .erg
        targetPowerWatts = max(50, min(1800, watts))
    }

    public func setResistancePercent(_ percent: Double) {
        mode = .freeRide
        targetPowerWatts = nil
        targetResistancePercent = max(5, min(100, percent))
    }

    public func setSimulationGrade(_ gradePercent: Double) {
        mode = .sim
        targetPowerWatts = nil
        simGradePercent = max(-10, min(16, gradePercent))
    }

    /// Generates the next realistic 1-second sample (power, cadence, chest HR, RR intervals, Watch HR).
    public func step(virtualGear: Int) -> (power: Int, cadence: Double, chestHR: Int, rrMs: [Double], simulatedWatchHR: Int) {
        tickCount += 1
        let noise = sin(Double(tickCount) * 0.45) * 3.5 + cos(Double(tickCount) * 1.1) * 2.0

        let desiredPower: Double
        switch mode {
        case .erg:
            desiredPower = Double(targetPowerWatts ?? 180)
        case .sim:
            let gearFactor = 0.65 + (Double(virtualGear) / 24.0) * 1.15
            let gradeBoost = max(0.5, 1.0 + simGradePercent * 0.08)
            desiredPower = max(80, min(520, 155.0 * gearFactor * gradeBoost))
        case .freeRide:
            desiredPower = max(70, min(600, 75.0 + targetResistancePercent * 4.0))
        }

        // Smooth trainer electromagnetic settling (~2-3s convergence)
        currentPower += (desiredPower - currentPower) * 0.45
        let measuredPower = max(0, Int((currentPower + noise).rounded()))

        // Natural cadence drift around 85–92 rpm (drops slightly on steep climbs)
        let targetCadence = mode == .sim ? max(68, 90.0 - max(0, simGradePercent) * 1.6) : 88.0
        currentCadence += (targetCadence - currentCadence) * 0.25 + sin(Double(tickCount) * 0.3) * 0.7

        // Physiologically plausible heart-rate lag (~25s time constant)
        let targetHR = min(192, max(92, 95.0 + (Double(measuredPower) / 220.0) * 68.0))
        currentHR += (targetHR - currentHR) * 0.06
        let chestHR = Int(currentHR.rounded())

        // Synthesize realistic RR interval + slight HRV jitter (~20ms)
        let rrBase = 60_000.0 / max(50.0, Double(chestHR))
        let rrJitter = sin(Double(tickCount) * 1.7) * 14.0
        let rrIntervals = [rrBase + rrJitter, rrBase - rrJitter * 0.6]

        // Simulate realistic optical Apple Watch wrist lag (±2–4 bpm) for comparison UI testing
        let watchLagOffset = Int((sin(Double(tickCount) * 0.22) * 3.0).rounded())
        let watchHR = max(50, chestHR + watchLagOffset)

        return (measuredPower, max(40, currentCadence), chestHR, rrIntervals, watchHR)
    }
}
