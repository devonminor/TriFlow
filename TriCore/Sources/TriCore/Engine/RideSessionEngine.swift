import Foundation
import Combine

/// Core 1 Hz indoor cycling orchestrator driving:
/// - ERG structured workouts (or quick target watts like 180W) with 1-tap override to Free Ride / Virtual Gears,
/// - Route simulation (Virtual World 3D & Live World MapKit 3D) with 24-speed Zwift Cog virtual shifting,
/// - Anti-death-spiral ERG recovery guard & auto-pause,
/// - Live telemetry streaming to Apple Watch + optical-vs-chest HR comparison,
/// - Full 1 Hz ride recording ready for HealthKit (with Effort Score) & Strava FIT upload.
@MainActor
public final class RideSessionEngine: ObservableObject {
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
    private var timer: Timer?
    private var cancellables: Set<AnyCancellable> = []

    public var latestWatchHeartRateBPM: Int?

    public init(
        sensorManager: SensorManager,
        settings: AthleteSettings = AthleteSettings(),
        defaultRoute: RouteCourse = RouteCourse.builtInCourses[0]
    ) {
        self.sensorManager = sensorManager
        self.settings = settings
        self.activeRoute = defaultRoute
        self.worldMode = defaultRoute.isRealWorldGPX ? .liveMap3D : .virtual3D
        self.virtualGear = settings.virtualShifting.startGear

        sensorManager.controllerActionSubject
            .receive(on: DispatchQueue.main)
            .sink { [weak self] action in
                self?.handleControllerAction(action)
            }
            .store(in: &cancellables)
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
        controlMode = workout != nil ? .erg : .sim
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
        controlMode = mode ?? (workout != nil ? .erg : .sim)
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
        workoutIntensityBiasPercent = 100
        virtualGear = settings.virtualShifting.startGear
        allRecordedSamples.removeAll()
        recentSamples.removeAll()
        powerWindow3s.removeAll()
        lowCadenceStreakSeconds = 0
        zeroPowerStreakSeconds = 0
        lastWrittenERGWatts = nil
        lastWrittenGradePercent = nil

        let startPoint = activeRoute.point(atDistance: 0)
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

    public func togglePause() {
        guard isRiding else { return }
        isPaused.toggle()
        telemetry.isPaused = isPaused
        if isPaused {
            sensorManager.releaseTrainerControl()
        } else {
            applyCurrentTrainerControl(force: true)
        }
    }

    /// Stops the ride, releases the trainer from ERG, and builds a complete `RideRecord`.
    public func finishRide(customTitle: String? = nil) -> RideRecord? {
        guard isRiding else { return nil }
        timer?.invalidate()
        timer = nil
        isRiding = false
        isPaused = false
        activeCoachCue = nil
        activeRouteCue = nil
        sensorManager.releaseTrainerControl()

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
        allRecordedSamples.removeAll()
        recentSamples.removeAll()
        sensorManager.releaseTrainerControl()
    }

    // MARK: - Live Trainer Overrides & Virtual Shifting

    /// One-tap switch between ERG (trainer holds target watts) and SIM / Free Ride (push whatever you want).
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
            setControlMode(.sim)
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
        let maxG = max(2, settings.virtualShifting.totalGears)
        virtualGear = max(1, min(maxG, virtualGear + delta))
        telemetry.virtualGear = virtualGear
        if isRiding && controlMode != .erg && !isPaused {
            applyCurrentTrainerControl(force: true)
        }
    }

    public func setVirtualGear(_ gear: Int) {
        let maxG = max(2, settings.virtualShifting.totalGears)
        virtualGear = max(1, min(maxG, gear))
        telemetry.virtualGear = virtualGear
        if isRiding && controlMode != .erg && !isPaused {
            applyCurrentTrainerControl(force: true)
        }
    }

    public func skipStep(delta: Int) {
        guard let workout = activeWorkout, !workout.steps.isEmpty else { return }
        let nextIdx = max(0, min(workout.steps.count - 1, currentStepIndex + delta))
        currentStepIndex = nextIdx
        stepElapsedSeconds = 0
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

        // Auto-pause check (if enabled and real hardware stops pedaling)
        if !sensorManager.useSimulator && settings.autoPauseEnabled {
            if rawPower == 0 && rawCadence < 5 {
                zeroPowerStreakSeconds += 1
                if zeroPowerStreakSeconds >= 3 && !isPaused {
                    isPaused = true
                }
            } else {
                zeroPowerStreakSeconds = 0
                if isPaused {
                    isPaused = false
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

        // 2) Advance structured workout step if active
        if let workout = activeWorkout, currentStepIndex < workout.steps.count {
            let step = workout.steps[currentStepIndex]
            stepElapsedSeconds += 1.0
            if let cue = step.textCues.first(where: { abs($0.timeOffsetSeconds - stepElapsedSeconds) < 1.0 }) {
                activeCoachCue = cue.message
            }
            if stepElapsedSeconds >= step.durationSeconds {
                if currentStepIndex + 1 < workout.steps.count {
                    currentStepIndex += 1
                    stepElapsedSeconds = 0
                    activeCoachCue = nil
                }
            }
        }

        // 3) 3-second rolling power
        powerWindow3s.append(rawPower)
        if powerWindow3s.count > 3 { powerWindow3s.removeFirst() }
        let avg3s = Int((Double(powerWindow3s.reduce(0, +)) / Double(powerWindow3s.count)).rounded())

        // 4) Physics speed & route position integration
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
        activeRouteCue = activeRoute.activeCue(atDistance: newDistance)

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

        // 8) Send FTMS control updates to Wahoo KICKR CORE II
        applyCurrentTrainerControl(force: false)

        // 9) Notify Apple Watch companion
        onTelemetryTick?(telemetry)
    }

    public func currentTargetWatts() -> Int? {
        guard controlMode == .erg else { return nil }
        if let workout = activeWorkout, currentStepIndex < workout.steps.count {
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

        case .sim:
            applySIMControl(force: force)

        case .freeRide:
            if settings.virtualShifting.isEnabled {
                // Flat-road virtual gearing so rider can shift freely and push any wattage
                let cadence = max(65.0, telemetry.cadenceRPM)
                let watts = VirtualShiftingEngine.targetWattsForVirtualGear(
                    cadenceRPM: cadence,
                    gear: virtualGear,
                    gradePercent: 0.0,
                    riderMassKg: settings.weightKg,
                    bikeMassKg: settings.bikeWeightKg,
                    config: settings.virtualShifting
                )
                if force || lastWrittenERGWatts == nil || abs(watts - (lastWrittenERGWatts ?? 0)) >= 3 {
                    sensorManager.sendTargetPower(watts: watts)
                    lastWrittenERGWatts = watts
                }
            } else {
                sensorManager.sendResistance(percent: freeRideResistancePercent)
            }
        }
    }

    private func applySIMControl(force: Bool) {
        let grade = telemetry.currentGradePercent
        if settings.virtualShifting.isEnabled {
            // Zwift Cog software virtual shifting: cadence + gear + route gradient -> FTMS ERG watts
            let effectiveCadence = max(55.0, telemetry.cadenceRPM)
            let watts = VirtualShiftingEngine.targetWattsForVirtualGear(
                cadenceRPM: effectiveCadence,
                gear: virtualGear,
                gradePercent: grade,
                riderMassKg: settings.weightKg,
                bikeMassKg: settings.bikeWeightKg,
                config: settings.virtualShifting
            )
            if force || lastWrittenERGWatts == nil || abs(watts - (lastWrittenERGWatts ?? 0)) >= 3 {
                sensorManager.sendTargetPower(watts: watts)
                lastWrittenERGWatts = watts
            }
        } else {
            // Physical cassette: write native FTMS Indoor Bike Simulation grade directly
            let scaledGrade = grade * settings.virtualShifting.trainerDifficulty
            if force || lastWrittenGradePercent == nil || abs(scaledGrade - (lastWrittenGradePercent ?? 0)) >= 0.25 {
                sensorManager.sendIndoorBikeSimulation(gradePercent: scaledGrade)
                lastWrittenGradePercent = scaledGrade
            }
        }
    }
}
