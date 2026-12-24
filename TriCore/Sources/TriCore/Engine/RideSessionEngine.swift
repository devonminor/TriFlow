import Foundation
import Combine

/// Describes an approaching interval transition (or finish) gate placed along the 3D road
/// up to 15 seconds ahead of the rider at the exact distance `speed * secondsRemaining`.
public struct UpcomingIntervalGate: Equatable, Sendable {
    public let secondsRemaining: Double
    public let distanceAheadMeters: Double
    public let nextStepName: String
    public let nextZoneHex: String
    public let isFinishGate: Bool

    public init(
        secondsRemaining: Double,
        distanceAheadMeters: Double,
        nextStepName: String,
        nextZoneHex: String,
        isFinishGate: Bool
    ) {
        self.secondsRemaining = secondsRemaining
        self.distanceAheadMeters = distanceAheadMeters
        self.nextStepName = nextStepName
        self.nextZoneHex = nextZoneHex
        self.isFinishGate = isFinishGate
    }
}

/// Non-intrusive synthesized audio cue events emitted by `RideSessionEngine`.
public enum RideAudioEvent: Equatable, Sendable {
    case countdownTick(secondsLeft: Int)
    case intervalStart(isHardEffort: Bool)
    case workoutComplete
    case gearShift(up: Bool, gear: Int)
    case speakCue(text: String)
}

/// Periodic disk checkpoint enabling recovery if the app is terminated mid-ride.
public struct RideRecoveryCheckpoint: Codable, Equatable, Sendable {
    public let savedAt: Date
    public let rideStartDate: Date
    public let route: RouteCourse
    public let workout: StructuredWorkout?
    public let controlMode: TrainerControlMode
    public let worldMode: WorldDisplayMode
    public let currentStepIndex: Int
    public let stepElapsedSeconds: TimeInterval
    public let manualERGTargetWatts: Int
    public let workoutIntensityBiasPercent: Int
    public let virtualGear: Int
    public let elapsedSeconds: TimeInterval
    public let distanceMeters: Double
    public let elevationGainMeters: Double
    public let samples: [RideSample]

    public init(
        savedAt: Date = Date(),
        rideStartDate: Date,
        route: RouteCourse,
        workout: StructuredWorkout?,
        controlMode: TrainerControlMode,
        worldMode: WorldDisplayMode,
        currentStepIndex: Int,
        stepElapsedSeconds: TimeInterval,
        manualERGTargetWatts: Int,
        workoutIntensityBiasPercent: Int,
        virtualGear: Int,
        elapsedSeconds: TimeInterval,
        distanceMeters: Double,
        elevationGainMeters: Double,
        samples: [RideSample]
    ) {
        self.savedAt = savedAt
        self.rideStartDate = rideStartDate
        self.route = route
        self.workout = workout
        self.controlMode = controlMode
        self.worldMode = worldMode
        self.currentStepIndex = currentStepIndex
        self.stepElapsedSeconds = stepElapsedSeconds
        self.manualERGTargetWatts = manualERGTargetWatts
        self.workoutIntensityBiasPercent = workoutIntensityBiasPercent
        self.virtualGear = virtualGear
        self.elapsedSeconds = elapsedSeconds
        self.distanceMeters = distanceMeters
        self.elevationGainMeters = elevationGainMeters
        self.samples = samples
    }
}

/// Core 1 Hz indoor cycling orchestrator driving:
/// - ERG structured workouts (or quick target watts like 180W) with 1-tap override to Free Ride / Virtual Gears,
/// - Route simulation (Virtual World 3D & Live World MapKit 3D) with 24-speed Zwift Cog virtual shifting,
/// - Smooth speed-aware trainer grade ramping, anti-death-spiral ERG guard, and context-aware auto-pause,
/// - Distance-matched upcoming interval gates, audio cue events, and crash recovery checkpointing,
/// - Live telemetry streaming to Apple Watch + optical-vs-chest HR comparison,
/// - Full 1 Hz ride recording ready for HealthKit (with Effort Score) & Strava FIT upload.
@MainActor
public final class RideSessionEngine: ObservableObject {
    /// Horizon (seconds before interval transition) during which the 3D interval gate approaches.
    public static let intervalGateLeadSeconds: Double = 15.0

    // MARK: - Published Ride State
    @Published public var isRiding: Bool = false
    @Published public var isPaused: Bool = false
    @Published public var controlMode: TrainerControlMode = .erg
    @Published public var worldMode: WorldDisplayMode = .virtual3D

    @Published public var activeWorkout: StructuredWorkout?
    @Published public var activeRoute: RouteCourse
    @Published public var currentStepIndex: Int = 0
    @Published public var stepElapsedSeconds: TimeInterval = 0
    @Published public var activeCoachCue: String?
    @Published public var activeRouteCue: RouteCue?
    @Published public private(set) var upcomingIntervalGate: UpcomingIntervalGate?
    @Published public private(set) var recoverableCheckpoint: RideRecoveryCheckpoint?

    /// Manual ERG wattage setpoint when riding without a structured workout, or overriding target watts.
    @Published public var manualERGTargetWatts: Int = 180
    /// Percentage intensity bias for structured workouts (e.g., 100 = 100%, 105 = +5%).
    @Published public var workoutIntensityBiasPercent: Int = 100
    /// Manual resistance % in Free Ride mode when virtual shifting is disabled.
    @Published public var freeRideResistancePercent: Double = 35.0
    /// Current 24-speed virtual gear (1...24).
    @Published public var virtualGear: Int = 12
    /// True when the anti-death-spiral guard is temporarily easing ERG power.
    @Published public var isERGRecoveryGuardActive: Bool = false

    @Published public var telemetry: LiveTelemetry = LiveTelemetry()
    @Published public var recentSamples: [RideSample] = []

    /// Callback hook for Apple Watch Connectivity (iOS -> watchOS live streaming).
    public var onTelemetryTick: ((LiveTelemetry) -> Void)?
    /// Callback hook for non-intrusive ride audio cues (3-2-1-GO countdown, shift clicks).
    public var onAudioCueEvent: ((RideAudioEvent) -> Void)?

    // MARK: - Internal State
    public let sensorManager: SensorManager
    public var settings: AthleteSettings

    private var rideStartDate: Date?
    private var allRecordedSamples: [RideSample] = []
    private var powerWindow3s: [Int] = []
    private var lowCadenceStreakSeconds: Int = 0
    private var zeroPowerStreakSeconds: Int = 0
    private var lastWrittenERGWatts: Int?
    private var lastWrittenGradePercent: Double?
    private var smoothedTrainerGradePercent: Double = 0.0
    private var lastCountdownSecondEmitted: Int?
    private var lastSpokenCoachCueKey: String?
    private var lastSpokenRouteCueID: UUID?
    private var lastCheckpointTick: Int = 0
    private var hasCompletedStructuredWorkout: Bool = false
    private let checkpointFileURL: URL?
    private var timer: Timer?
    private var cancellables: Set<AnyCancellable> = []

    public var latestWatchHeartRateBPM: Int?

    nonisolated public static var defaultRecoveryCheckpointURL: URL? {
        guard let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return nil
        }
        return dir.appendingPathComponent("TriFlow", isDirectory: true)
            .appendingPathComponent("active_ride_checkpoint.json")
    }

    public init(
        sensorManager: SensorManager,
        settings: AthleteSettings = AthleteSettings(),
        defaultRoute: RouteCourse = RouteCourse.builtInCourses[0],
        checkpointURL: URL? = RideSessionEngine.defaultRecoveryCheckpointURL
    ) {
        self.sensorManager = sensorManager
        self.settings = settings
        self.activeRoute = defaultRoute
        self.checkpointFileURL = checkpointURL
        self.worldMode = defaultRoute.isRealWorldGPX ? .liveMap3D : .virtual3D
        self.virtualGear = settings.virtualShifting.startGear

        sensorManager.controllerActionSubject
            .receive(on: DispatchQueue.main)
            .sink { [weak self] action in
                self?.handleControllerAction(action)
            }
            .store(in: &cancellables)

        loadRecoverableCheckpoint()
    }

    // MARK: - Session Lifecycle

    /// Loads a structured workout or route into the cockpit preview without starting the timer yet,
    /// so the athlete can review the full interval plan & route cues before pedaling.
    public func prepareRide(
        workout: StructuredWorkout? = nil,
        route: RouteCourse? = nil,
        world: WorldDisplayMode? = nil
    ) {
        if let route { activeRoute = route }
        activeWorkout = workout
        controlMode = workout != nil ? .erg : .freeRide
        if let world {
            worldMode = world
        } else if let route {
            worldMode = route.isRealWorldGPX ? .liveMap3D : .virtual3D
        }
        activeRouteCue = activeRoute.activeCue(atDistance: 0)
    }

    public func startRide(
        workout: StructuredWorkout? = nil,
        route: RouteCourse? = nil,
        mode: TrainerControlMode? = nil,
        world: WorldDisplayMode? = nil
    ) {
        if let route { activeRoute = route }
        activeWorkout = workout
        controlMode = mode ?? (workout != nil ? .erg : .freeRide)
        if let world {
            worldMode = world
        } else {
            worldMode = activeRoute.isRealWorldGPX ? .liveMap3D : .virtual3D
        }

        // Only enable simulated trainer in Debug/TestFlight builds when explicitly toggled ON in Settings.
        // Release builds NEVER simulate hardware.
        if sensorManager.trainerState != .connected {
            if BuildSimulationPolicy.isSimulationAllowedInThisBuild && settings.allowSimulatedTrainer {
                sensorManager.stopScanning()
                sensorManager.useSimulator = true
            } else {
                sensorManager.useSimulator = false
            }
        }

        rideStartDate = Date()
        isRiding = true
        isPaused = false
        currentStepIndex = 0
        stepElapsedSeconds = 0
        activeCoachCue = nil
        activeRouteCue = activeRoute.activeCue(atDistance: 0)
        upcomingIntervalGate = nil
        workoutIntensityBiasPercent = 100
        virtualGear = settings.virtualShifting.startGear
        allRecordedSamples.removeAll()
        recentSamples.removeAll()
        powerWindow3s.removeAll()
        lowCadenceStreakSeconds = 0
        zeroPowerStreakSeconds = 0
        lastWrittenERGWatts = nil
        lastWrittenGradePercent = nil
        lastCountdownSecondEmitted = nil
        lastSpokenCoachCueKey = nil
        lastSpokenRouteCueID = nil
        lastCheckpointTick = 0
        hasCompletedStructuredWorkout = false
        clearRecoveryCheckpoint()

        if let initialRouteCue = activeRouteCue {
            lastSpokenRouteCueID = initialRouteCue.id
            let spoken = initialRouteCue.spokenText
            if !spoken.isEmpty {
                onAudioCueEvent?(.speakCue(text: spoken))
            }
        }

        let startPoint = activeRoute.point(atDistance: 0)
        smoothedTrainerGradePercent = VirtualShiftingEngine.scaledTrainerGrade(
            roadGradePercent: startPoint.gradePercent,
            trainerDifficulty: settings.virtualShifting.trainerDifficulty
        )
        telemetry = LiveTelemetry(
            timestamp: Date(),
            targetPowerWatts: currentTargetWatts(),
            currentAltitudeMeters: startPoint.elevationMeters,
            currentGradePercent: startPoint.gradePercent,
            virtualGear: virtualGear,
            controlMode: controlMode,
            elapsedSeconds: 0,
            isPaused: false,
            latitude: startPoint.latitude,
            longitude: startPoint.longitude,
            headingDegrees: startPoint.headingDegrees
        )

        applyCurrentTrainerControl(force: true)
        startLoop()
    }

    /// Restores an interrupted ride from its saved disk checkpoint so no progress is lost after an app restart.
    @discardableResult
    public func resumeFromCheckpoint() -> Bool {
        guard let cp = recoverableCheckpoint else { return false }

        activeRoute = cp.route
        activeWorkout = cp.workout
        controlMode = cp.controlMode
        worldMode = cp.worldMode
        currentStepIndex = cp.currentStepIndex
        stepElapsedSeconds = cp.stepElapsedSeconds
        manualERGTargetWatts = cp.manualERGTargetWatts
        workoutIntensityBiasPercent = cp.workoutIntensityBiasPercent
        virtualGear = cp.virtualGear
        rideStartDate = cp.rideStartDate
        allRecordedSamples = cp.samples
        recentSamples = Array(cp.samples.suffix(180))
        powerWindow3s = cp.samples.suffix(3).map(\.powerWatts)
        lowCadenceStreakSeconds = 0
        zeroPowerStreakSeconds = 0
        lastWrittenERGWatts = nil
        lastWrittenGradePercent = nil
        lastCountdownSecondEmitted = nil
        lastSpokenCoachCueKey = nil
        lastSpokenRouteCueID = nil
        lastCheckpointTick = Int(cp.elapsedSeconds)
        hasCompletedStructuredWorkout = false

        if sensorManager.trainerState != .connected {
            if BuildSimulationPolicy.isSimulationAllowedInThisBuild && settings.allowSimulatedTrainer {
                sensorManager.stopScanning()
                sensorManager.useSimulator = true
            } else {
                sensorManager.useSimulator = false
            }
        }

        let pt = activeRoute.point(atDistance: cp.distanceMeters)
        smoothedTrainerGradePercent = VirtualShiftingEngine.scaledTrainerGrade(
            roadGradePercent: pt.gradePercent,
            trainerDifficulty: settings.virtualShifting.trainerDifficulty
        )
        activeRouteCue = activeRoute.activeCue(atDistance: cp.distanceMeters)
        lastSpokenRouteCueID = activeRouteCue?.id
        telemetry = LiveTelemetry(
            timestamp: Date(),
            targetPowerWatts: currentTargetWatts(),
            distanceMeters: cp.distanceMeters,
            elevationGainMeters: cp.elevationGainMeters,
            currentAltitudeMeters: pt.elevationMeters,
            currentGradePercent: pt.gradePercent,
            virtualGear: virtualGear,
            controlMode: controlMode,
            elapsedSeconds: cp.elapsedSeconds,
            isPaused: false,
            latitude: pt.latitude,
            longitude: pt.longitude,
            headingDegrees: pt.headingDegrees
        )
        isRiding = true
        isPaused = false
        recoverableCheckpoint = nil
        upcomingIntervalGate = computeUpcomingIntervalGate(speedMPS: max(6.0, cp.samples.last?.speedMetersPerSecond ?? 8.0))

        applyCurrentTrainerControl(force: true)
        startLoop()
        return true
    }

    public func discardRecoverableCheckpoint() {
        clearRecoveryCheckpoint()
    }

    public func togglePause() {
        guard isRiding else { return }
        isPaused.toggle()
        telemetry.isPaused = isPaused
        if isPaused {
            sensorManager.releaseTrainerControl()
            saveRecoveryCheckpointNow()
        } else {
            applyCurrentTrainerControl(force: true)
        }
    }

    /// Stops the ride, releases the trainer from ERG, clears recovery checkpoint, and builds a complete `RideRecord`.
    public func finishRide(customTitle: String? = nil) -> RideRecord? {
        guard isRiding else { return nil }
        timer?.invalidate()
        timer = nil
        isRiding = false
        isPaused = false
        activeCoachCue = nil
        activeRouteCue = nil
        upcomingIntervalGate = nil
        lastSpokenCoachCueKey = nil
        lastSpokenRouteCueID = nil
        sensorManager.releaseTrainerControl()
        clearRecoveryCheckpoint()

        let start = rideStartDate ?? Date()
        let end = Date()
        let stats = RideSummaryStats.compute(from: allRecordedSamples, ftpWatts: settings.ftpWatts)
        let defaultTitle = activeWorkout?.title ?? "\(activeRoute.name) Ride"

        return RideRecord(
            title: customTitle ?? defaultTitle,
            startDate: start,
            endDate: end,
            worldMode: worldMode,
            routeName: activeRoute.name,
            workoutTitle: activeWorkout?.title,
            stats: stats,
            effortScore: stats.suggestedEffortScore,
            samples: allRecordedSamples
        )
    }

    public func discardRide() {
        timer?.invalidate()
        timer = nil
        isRiding = false
        isPaused = false
        upcomingIntervalGate = nil
        lastSpokenCoachCueKey = nil
        lastSpokenRouteCueID = nil
        allRecordedSamples.removeAll()
        recentSamples.removeAll()
        sensorManager.releaseTrainerControl()
        clearRecoveryCheckpoint()
    }

    // MARK: - Live Trainer Overrides & Virtual Shifting

    /// One-tap switch between ERG (trainer holds target watts) and Free Ride (virtual gears + road slope).
    public func setControlMode(_ newMode: TrainerControlMode) {
        controlMode = newMode
        telemetry.controlMode = newMode
        isERGRecoveryGuardActive = false
        lastWrittenERGWatts = nil
        lastWrittenGradePercent = nil
        if isRiding && !isPaused {
            applyCurrentTrainerControl(force: true)
        }
    }

    public func toggleERGOverride() {
        if controlMode == .erg {
            setControlMode(.freeRide)
        } else {
            setControlMode(.erg)
        }
    }

    public func adjustTargetPower(deltaWatts: Int) {
        if activeWorkout != nil {
            // Adjust bias in ±2% increments (~5W for 250W FTP)
            let pctDelta = deltaWatts > 0 ? 2 : -2
            workoutIntensityBiasPercent = max(50, min(150, workoutIntensityBiasPercent + pctDelta))
        } else {
            manualERGTargetWatts = max(50, min(1200, manualERGTargetWatts + deltaWatts))
        }
        if isRiding && controlMode == .erg && !isPaused {
            applyCurrentTrainerControl(force: true)
        }
    }

    public func shiftGear(delta: Int) {
        let prev = virtualGear
        let maxG = max(2, settings.virtualShifting.totalGears)
        virtualGear = max(1, min(maxG, virtualGear + delta))
        telemetry.virtualGear = virtualGear
        if virtualGear != prev {
            onAudioCueEvent?(.gearShift(up: virtualGear > prev, gear: virtualGear))
        }
        if isRiding && controlMode != .erg && !isPaused {
            applyCurrentTrainerControl(force: true)
        }
    }

    public func setVirtualGear(_ gear: Int) {
        let prev = virtualGear
        let maxG = max(2, settings.virtualShifting.totalGears)
        virtualGear = max(1, min(maxG, gear))
        telemetry.virtualGear = virtualGear
        if virtualGear != prev {
            onAudioCueEvent?(.gearShift(up: virtualGear > prev, gear: virtualGear))
        }
        if isRiding && controlMode != .erg && !isPaused {
            applyCurrentTrainerControl(force: true)
        }
    }

    public func skipStep(delta: Int) {
        guard let workout = activeWorkout, !workout.steps.isEmpty else { return }
        let nextIdx = max(0, min(workout.steps.count - 1, currentStepIndex + delta))
        currentStepIndex = nextIdx
        stepElapsedSeconds = 0
        lastCountdownSecondEmitted = nil
        hasCompletedStructuredWorkout = false
        if isRiding && !isPaused {
            applyCurrentTrainerControl(force: true)
        }
    }

    public func handleControllerAction(_ action: ControllerAction) {
        switch action {
        case .shiftUp:
            shiftGear(delta: 1)
        case .shiftDown:
            shiftGear(delta: -1)
        case .setGear(let g):
            setVirtualGear(g)
        case .increaseIntensity:
            if controlMode == .erg {
                adjustTargetPower(deltaWatts: 5)
            } else {
                freeRideResistancePercent = min(100, freeRideResistancePercent + 5)
                applyCurrentTrainerControl(force: true)
            }
        case .decreaseIntensity:
            if controlMode == .erg {
                adjustTargetPower(deltaWatts: -5)
            } else {
                freeRideResistancePercent = max(5, freeRideResistancePercent - 5)
                applyCurrentTrainerControl(force: true)
            }
        case .toggleERGMode:
            toggleERGOverride()
        case .pauseOrResume:
            togglePause()
        case .nextInterval:
            skipStep(delta: 1)
        case .previousInterval:
            skipStep(delta: -1)
        }
    }

    /// Context-aware auto-pause grace period:
    /// - 5 seconds during hard work intervals so missed effort isn't lost,
    /// - 15 seconds during recovery, warmup, cooldown, or free rides so drinking/skipping tracks doesn't interrupt.
    public func autoPauseThresholdSeconds() -> Int {
        guard let workout = activeWorkout, currentStepIndex < workout.steps.count else {
            return 15
        }
        let step = workout.steps[currentStepIndex]
        switch step.kind {
        case .warmup, .cooldown, .intervalOff, .freeRide:
            return 15
        case .steady, .intervalOn, .ramp:
            if let fixed = step.fixedWatts, settings.ftpWatts > 0 {
                return Double(fixed) / Double(settings.ftpWatts) >= 0.65 ? 5 : 15
            }
            if let frac = step.startPowerFractionFTP {
                return frac >= 0.65 ? 5 : 15
            }
            return 5
        }
    }

    /// Computes the approaching 3D workout gate pose (within 15 seconds of next interval or workout finish).
    public func computeUpcomingIntervalGate(speedMPS: Double) -> UpcomingIntervalGate? {
        guard let workout = activeWorkout,
              !hasCompletedStructuredWorkout,
              currentStepIndex < workout.steps.count else {
            return nil
        }
        let current = workout.steps[currentStepIndex]
        let remaining = max(0.0, current.durationSeconds - stepElapsedSeconds)
        guard remaining <= Self.intervalGateLeadSeconds else { return nil }

        let effectiveSpeed = max(3.5, speedMPS)
        let distAhead = max(1.5, effectiveSpeed * remaining)

        if currentStepIndex + 1 < workout.steps.count {
            let nextStep = workout.steps[currentStepIndex + 1]
            let nextHex: String
            if let nextWatts = nextStep.targetWatts(atStepElapsed: 0, ftpWatts: settings.ftpWatts) {
                nextHex = PowerZone.zone(forWatts: nextWatts, ftp: settings.ftpWatts).hexColor
            } else {
                nextHex = "#22D3EE"
            }
            return UpcomingIntervalGate(
                secondsRemaining: remaining,
                distanceAheadMeters: distAhead,
                nextStepName: nextStep.name,
                nextZoneHex: nextHex,
                isFinishGate: false
            )
        } else {
            return UpcomingIntervalGate(
                secondsRemaining: remaining,
                distanceAheadMeters: distAhead,
                nextStepName: "Finish",
                nextZoneHex: "#38BDF8",
                isFinishGate: true
            )
        }
    }

    // MARK: - Crash Recovery Checkpointing

    public func saveRecoveryCheckpointNow() {
        guard isRiding, let url = checkpointFileURL, telemetry.elapsedSeconds >= 5 else { return }
        let cp = RideRecoveryCheckpoint(
            savedAt: Date(),
            rideStartDate: rideStartDate ?? Date(),
            route: activeRoute,
            workout: activeWorkout,
            controlMode: controlMode,
            worldMode: worldMode,
            currentStepIndex: currentStepIndex,
            stepElapsedSeconds: stepElapsedSeconds,
            manualERGTargetWatts: manualERGTargetWatts,
            workoutIntensityBiasPercent: workoutIntensityBiasPercent,
            virtualGear: virtualGear,
            elapsedSeconds: telemetry.elapsedSeconds,
            distanceMeters: telemetry.distanceMeters,
            elevationGainMeters: telemetry.elevationGainMeters,
            samples: allRecordedSamples
        )
        do {
            let dir = url.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(cp)
            try data.write(to: url, options: .atomic)
        } catch {
            // Non-fatal: never disrupt active ride telemetry
        }
    }

    private func loadRecoverableCheckpoint() {
        guard let url = checkpointFileURL,
              FileManager.default.fileExists(atPath: url.path),
              let data = try? Data(contentsOf: url),
              let cp = try? JSONDecoder().decode(RideRecoveryCheckpoint.self, from: data) else {
            recoverableCheckpoint = nil
            return
        }
        // Only offer recovery for rides interrupted within the last 24 hours with >= 5s of data
        if Date().timeIntervalSince(cp.savedAt) <= 86_400 && cp.elapsedSeconds >= 5 {
            recoverableCheckpoint = cp
        } else {
            clearRecoveryCheckpoint()
        }
    }

    private func clearRecoveryCheckpoint() {
        recoverableCheckpoint = nil
        guard let url = checkpointFileURL else { return }
        try? FileManager.default.removeItem(at: url)
    }

    // MARK: - 1 Hz Tick Loop

    private func startLoop() {
        timer?.invalidate()
        let newTimer = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.tickOneSecond()
            }
        }
        RunLoop.main.add(newTimer, forMode: .common)
        timer = newTimer
    }

    private func tickOneSecond() {
        guard isRiding else { return }

        // 1) Read sensors (hardware or realistic simulator)
        let rawPower: Int
        let rawCadence: Double
        let chestHR: Int?
        let rrMs: [Double]

        if sensorManager.useSimulator {
            let sim = sensorManager.simulator.step(virtualGear: virtualGear)
            rawPower = isPaused ? 0 : sim.power
            rawCadence = isPaused ? 0 : sim.cadence
            chestHR = sim.chestHR
            rrMs = sim.rrMs
            if latestWatchHeartRateBPM == nil {
                // Only populate simulated Watch HR when no physical Watch is streaming
                telemetry.watchHeartRateBPM = sim.simulatedWatchHR
            } else {
                telemetry.watchHeartRateBPM = latestWatchHeartRateBPM
            }
        } else {
            rawPower = sensorManager.latestPowerWatts
            rawCadence = sensorManager.latestCadenceRPM
            chestHR = sensorManager.latestChestHR
            rrMs = sensorManager.latestRRIntervalsMs
            telemetry.watchHeartRateBPM = latestWatchHeartRateBPM
        }

        // Context-aware auto-pause (5s in hard intervals, 15s in recovery/free-ride) + instant pedal-to-resume
        if !sensorManager.useSimulator && settings.autoPauseEnabled {
            let threshold = autoPauseThresholdSeconds()
            if rawPower < 5 && rawCadence < 5 {
                zeroPowerStreakSeconds += 1
                if zeroPowerStreakSeconds >= threshold && !isPaused {
                    isPaused = true
                    sensorManager.releaseTrainerControl()
                    saveRecoveryCheckpointNow()
                }
            } else if rawPower >= 15 || rawCadence >= 15 {
                zeroPowerStreakSeconds = 0
                if isPaused {
                    isPaused = false
                    applyCurrentTrainerControl(force: true)
                }
            }
        }

        guard !isPaused else {
            telemetry.isPaused = true
            telemetry.instantPowerWatts = rawPower
            telemetry.cadenceRPM = rawCadence
            telemetry.chestHeartRateBPM = chestHR
            onTelemetryTick?(telemetry)
            return
        }

        // 2) Advance structured workout step & emit countdown / spoken text / transition audio cues
        if let workout = activeWorkout, !hasCompletedStructuredWorkout, currentStepIndex < workout.steps.count {
            let step = workout.steps[currentStepIndex]
            stepElapsedSeconds += 1.0
            if let cue = step.textCues.first(where: {
                abs($0.timeOffsetSeconds - stepElapsedSeconds) < 1.0 ||
                ($0.timeOffsetSeconds <= 0.5 && stepElapsedSeconds <= 1.01)
            }) {
                activeCoachCue = cue.message
                let cueKey = "\(currentStepIndex)-\(Int(cue.timeOffsetSeconds))-\(cue.message)"
                if cueKey != lastSpokenCoachCueKey {
                    lastSpokenCoachCueKey = cueKey
                    onAudioCueEvent?(.speakCue(text: cue.message))
                }
            }
            let remaining = max(0.0, step.durationSeconds - stepElapsedSeconds)
            let bucket = Int(ceil(remaining - 0.0001))
            if bucket >= 1 && bucket <= 3 && bucket != lastCountdownSecondEmitted {
                lastCountdownSecondEmitted = bucket
                onAudioCueEvent?(.countdownTick(secondsLeft: bucket))
            }

            if stepElapsedSeconds >= step.durationSeconds {
                lastCountdownSecondEmitted = nil
                if currentStepIndex + 1 < workout.steps.count {
                    currentStepIndex += 1
                    stepElapsedSeconds = 0
                    activeCoachCue = nil
                    let nextStep = workout.steps[currentStepIndex]
                    let isHard = (nextStep.startPowerFractionFTP ?? 0) >= 0.75 || nextStep.kind == .intervalOn
                    onAudioCueEvent?(.intervalStart(isHardEffort: isHard))
                } else {
                    hasCompletedStructuredWorkout = true
                    let doneMsg = "Workout complete! Cool down or finish whenever ready."
                    activeCoachCue = doneMsg
                    onAudioCueEvent?(.workoutComplete)
                    onAudioCueEvent?(.speakCue(text: doneMsg))
                }
            }
        }

        // 3) 3-second rolling power
        powerWindow3s.append(rawPower)
        if powerWindow3s.count > 3 { powerWindow3s.removeFirst() }
        let avg3s = Int((Double(powerWindow3s.reduce(0, +)) / Double(powerWindow3s.count)).rounded())

        // 4) Physics speed & route position integration (always uses real road grade)
        let prevPoint = activeRoute.point(atDistance: telemetry.distanceMeters)
        let speedMPS = VirtualShiftingEngine.solveRoadSpeedMPS(
            powerWatts: Double(rawPower),
            gradePercent: prevPoint.gradePercent,
            totalMassKg: settings.weightKg + settings.bikeWeightKg
        )
        let newDistance = telemetry.distanceMeters + speedMPS
        let nextPoint = activeRoute.point(atDistance: newDistance)
        let elevDelta = nextPoint.elevationMeters - prevPoint.elevationMeters
        let newElevGain = telemetry.elevationGainMeters + max(0, elevDelta)
        let updatedRouteCue = activeRoute.activeCue(atDistance: newDistance)
        activeRouteCue = updatedRouteCue
        if let updatedRouteCue, updatedRouteCue.id != lastSpokenRouteCueID {
            lastSpokenRouteCueID = updatedRouteCue.id
            let spoken = updatedRouteCue.spokenText
            if !spoken.isEmpty {
                onAudioCueEvent?(.speakCue(text: spoken))
            }
        }

        // Update distance-matched upcoming 3D interval gate
        upcomingIntervalGate = computeUpcomingIntervalGate(speedMPS: speedMPS)

        // Smooth trainer-only grade for comfortable hill transitions on KICKR CORE II
        let scaledTargetGrade = VirtualShiftingEngine.scaledTrainerGrade(
            roadGradePercent: nextPoint.gradePercent,
            trainerDifficulty: settings.virtualShifting.trainerDifficulty
        )
        smoothedTrainerGradePercent = VirtualShiftingEngine.smoothTrainerGrade(
            current: smoothedTrainerGradePercent,
            target: scaledTargetGrade,
            speedMPS: speedMPS,
            dt: 1.0
        )

        // 5) Anti-death-spiral guard in ERG mode
        if controlMode == .erg && settings.ergRecoveryGuardEnabled {
            if rawCadence > 0 && rawCadence < 45 {
                lowCadenceStreakSeconds += 1
                if lowCadenceStreakSeconds >= 3 {
                    isERGRecoveryGuardActive = true
                }
            } else {
                lowCadenceStreakSeconds = 0
                isERGRecoveryGuardActive = false
            }
        } else {
            lowCadenceStreakSeconds = 0
            isERGRecoveryGuardActive = false
        }

        // 6) Publish live telemetry
        let targetW = currentTargetWatts()
        let now = Date()
        let newElapsed = telemetry.elapsedSeconds + 1.0

        telemetry = LiveTelemetry(
            timestamp: now,
            instantPowerWatts: rawPower,
            threeSecondPowerWatts: avg3s,
            targetPowerWatts: targetW,
            cadenceRPM: rawCadence,
            speedMetersPerSecond: speedMPS,
            distanceMeters: newDistance,
            elevationGainMeters: newElevGain,
            currentAltitudeMeters: nextPoint.elevationMeters,
            currentGradePercent: nextPoint.gradePercent,
            chestHeartRateBPM: chestHR,
            latestRRIntervalsMs: rrMs,
            watchHeartRateBPM: telemetry.watchHeartRateBPM,
            virtualGear: virtualGear,
            controlMode: controlMode,
            elapsedSeconds: newElapsed,
            isPaused: false,
            latitude: nextPoint.latitude,
            longitude: nextPoint.longitude,
            headingDegrees: nextPoint.headingDegrees
        )

        // 7) Record 1 Hz sample
        let sample = RideSample(
            elapsedSeconds: newElapsed,
            timestamp: now,
            powerWatts: rawPower,
            targetPowerWatts: targetW,
            cadenceRPM: rawCadence,
            speedMetersPerSecond: speedMPS,
            distanceMeters: newDistance,
            altitudeMeters: nextPoint.elevationMeters,
            gradePercent: nextPoint.gradePercent,
            chestHeartRateBPM: chestHR,
            watchHeartRateBPM: telemetry.watchHeartRateBPM,
            latitude: nextPoint.latitude,
            longitude: nextPoint.longitude
        )
        allRecordedSamples.append(sample)
        recentSamples.append(sample)
        if recentSamples.count > 180 {
            recentSamples.removeFirst()
        }

        // Periodic crash-recovery checkpoint every 10 seconds
        let elapsedInt = Int(newElapsed)
        if elapsedInt - lastCheckpointTick >= 10 {
            lastCheckpointTick = elapsedInt
            saveRecoveryCheckpointNow()
        }

        // 8) Send FTMS control updates to Wahoo KICKR CORE II
        applyCurrentTrainerControl(force: false)

        // 9) Notify Apple Watch companion
        onTelemetryTick?(telemetry)
    }

    public func currentTargetWatts() -> Int? {
        guard controlMode == .erg else { return nil }
        if let workout = activeWorkout, !hasCompletedStructuredWorkout, currentStepIndex < workout.steps.count {
            let step = workout.steps[currentStepIndex]
            guard let base = step.targetWatts(atStepElapsed: stepElapsedSeconds, ftpWatts: settings.ftpWatts) else {
                return nil
            }
            let biased = Int((Double(base) * Double(workoutIntensityBiasPercent) / 100.0).rounded())
            return isERGRecoveryGuardActive ? max(60, Int((Double(biased) * 0.65).rounded())) : biased
        }
        return isERGRecoveryGuardActive ? max(60, Int((Double(manualERGTargetWatts) * 0.65).rounded())) : manualERGTargetWatts
    }

    private func applyCurrentTrainerControl(force: Bool) {
        switch controlMode {
        case .erg:
            if let target = currentTargetWatts() {
                if force || lastWrittenERGWatts == nil || abs(target - (lastWrittenERGWatts ?? 0)) >= 2 {
                    sensorManager.sendTargetPower(watts: target)
                    lastWrittenERGWatts = target
                }
            } else {
                // Free-ride block inside a structured workout -> fall back to virtual gears
                applySIMControl(force: force)
            }

        case .freeRide:
            applySIMControl(force: force)
        }
    }

    private func applySIMControl(force: Bool) {
        // Use smoothed trainer grade (already scaled by trainerDifficulty) so climbs feel smooth & progressive
        let effectiveDifficulty = max(0.01, settings.virtualShifting.trainerDifficulty)
        if settings.virtualShifting.isEnabled {
            // Pass unscaled equivalent into targetWattsForVirtualGear (or use 1.0 difficulty copy with smoothed grade)
            var smoothConfig = settings.virtualShifting
            smoothConfig.trainerDifficulty = 1.0
            let effectiveCadence = max(55.0, telemetry.cadenceRPM)
            let watts = VirtualShiftingEngine.targetWattsForVirtualGear(
                cadenceRPM: effectiveCadence,
                gear: virtualGear,
                gradePercent: smoothedTrainerGradePercent,
                riderMassKg: settings.weightKg,
                bikeMassKg: settings.bikeWeightKg,
                config: smoothConfig
            )
            if force || lastWrittenERGWatts == nil || abs(watts - (lastWrittenERGWatts ?? 0)) >= 3 {
                sensorManager.sendTargetPower(watts: watts)
                lastWrittenERGWatts = watts
            }
        } else {
            let scaledGrade = smoothedTrainerGradePercent
            _ = effectiveDifficulty
            if force || lastWrittenGradePercent == nil || abs(scaledGrade - (lastWrittenGradePercent ?? 0)) >= 0.20 {
                sensorManager.sendIndoorBikeSimulation(gradePercent: scaledGrade)
                lastWrittenGradePercent = scaledGrade
            }
        }
    }
}
