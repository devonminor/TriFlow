import Foundation
import TriCore
#if os(iOS)
import HealthKit
import WorkoutKit
#endif

/// Syncs scheduled Running and Swimming plans directly to the native Apple Watch Workout app (Apple Fitness)
/// using Apple's official iOS 18+ `WorkoutKit` (`WorkoutScheduler` & `CustomWorkout`).
@MainActor
public final class AppleFitnessWorkoutSyncService: ObservableObject {
    public enum SyncError: LocalizedError {
        case unsupportedPlatform
        case unsupportedDiscipline
        case schedulerNotSupported
        case authorizationDenied
        case invalidWorkoutPlan

        public var errorDescription: String? {
            switch self {
            case .unsupportedPlatform:
                return "Syncing workouts to Apple Watch requires TriFlow on iPhone."
            case .unsupportedDiscipline:
                return "Only Running and Swimming workouts are synced to the Apple Watch Workout app."
            case .schedulerNotSupported:
                return "Apple Watch workout scheduling is unavailable on this device (pair an Apple Watch on watchOS 10+)."
            case .authorizationDenied:
                return "Permission to schedule workouts on Apple Watch was denied. Enable TriFlow in Apple Watch → Workout settings."
            case .invalidWorkoutPlan:
                return "Could not build a valid Apple Fitness workout plan for this session."
            }
        }
    }

    @Published public private(set) var isSyncing: Bool = false
    @Published public private(set) var lastStatusMessage: String?

    public init() {}

    #if os(iOS)
    /// Converts a scheduled Running or Swimming workout into a validated native `WorkoutKit.WorkoutPlan`.
    public func buildWorkoutPlan(
        for workout: ScheduledWorkout,
        unitSystem: UnitSystem
    ) -> WorkoutPlan? {
        guard workout.supportsAppleFitnessWatchSync else { return nil }

        let activity: HKWorkoutActivityType = (workout.discipline == .swimming) ? .swimming : .running
        let location: HKWorkoutSessionLocationType = workout.effectiveIsIndoor ? .indoor : .outdoor
        let isSwim = (workout.discipline == .swimming)

        var warmupStep: WorkoutKit.WorkoutStep? = nil
        var cooldownStep: WorkoutKit.WorkoutStep? = nil
        var intervalBlocks: [IntervalBlock] = []

        if let plannedBlocks = workout.intervalBlocks, !plannedBlocks.isEmpty {
            for block in plannedBlocks {
                guard !block.steps.isEmpty else { continue }
                if block.iterations == 1, block.steps.count == 1, let only = block.steps.first {
                    if only.kind == .warmup && warmupStep == nil {
                        warmupStep = makeWKStep(from: only, activity: activity, location: location, unitSystem: unitSystem, isSwimming: isSwim)
                        continue
                    }
                    if only.kind == .cooldown && cooldownStep == nil {
                        cooldownStep = makeWKStep(from: only, activity: activity, location: location, unitSystem: unitSystem, isSwimming: isSwim)
                        continue
                    }
                }
                let wkSteps: [IntervalStep] = block.steps.map { step in
                    let purpose: IntervalStep.Purpose = (step.kind == .recovery) ? .recovery : .work
                    let wkStep = makeWKStep(from: step, activity: activity, location: location, unitSystem: unitSystem, isSwimming: isSwim)
                    return IntervalStep(purpose, step: wkStep)
                }
                if !wkSteps.isEmpty {
                    intervalBlocks.append(IntervalBlock(steps: wkSteps, iterations: max(1, block.iterations)))
                }
            }
        }

        // If no explicit interval blocks were provided, generate a clean warmup + main set + cooldown
        if intervalBlocks.isEmpty {
            let inferredZone = parseZoneFromIntensityLabel(workout.targetIntensityLabel)
            let mainGoal: WorkoutGoal
            if let distMeters = workout.plannedDistanceMeters, distMeters >= 50 {
                mainGoal = makeDistanceGoal(meters: distMeters, unitSystem: unitSystem, isSwimming: isSwim)
            } else {
                let mainMins = max(5, workout.plannedDurationMinutes)
                mainGoal = .time(Double(mainMins), .minutes)
            }

            let validatedGoal = CustomWorkout.supportsGoal(mainGoal, activity: activity, location: location) ? mainGoal : .open
            let alert = validatedHRAlert(zone: inferredZone, activity: activity, location: location)
            let mainStep = WorkoutKit.WorkoutStep(
                goal: validatedGoal,
                alert: alert,
                displayName: workout.targetIntensityLabel.isEmpty ? workout.title : workout.targetIntensityLabel
            )
            intervalBlocks = [
                IntervalBlock(steps: [IntervalStep(.work, step: mainStep)], iterations: 1)
            ]

            if !isSwim && workout.plannedDurationMinutes >= 25 && workout.plannedDistanceMeters == nil {
                let wuGoal: WorkoutGoal = .time(5, .minutes)
                if CustomWorkout.supportsGoal(wuGoal, activity: activity, location: location) {
                    warmupStep = WorkoutKit.WorkoutStep(goal: wuGoal, alert: nil, displayName: "Warm-up")
                }
                cooldownStep = WorkoutKit.WorkoutStep(goal: .open, alert: nil, displayName: "Cool-down")
            }
        }

        let custom = CustomWorkout(
            activity: activity,
            location: location,
            displayName: workout.title,
            warmup: warmupStep,
            blocks: intervalBlocks,
            cooldown: cooldownStep
        )
        return WorkoutPlan(.custom(custom))
    }

    /// Requests WorkoutKit permission and schedules a Running or Swimming workout straight onto Apple Watch Workout app.
    public func syncWorkoutToAppleWatch(
        _ workout: ScheduledWorkout,
        unitSystem: UnitSystem
    ) async throws -> Date {
        guard workout.supportsAppleFitnessWatchSync else {
            throw SyncError.unsupportedDiscipline
        }
        guard WorkoutScheduler.isSupported else {
            throw SyncError.schedulerNotSupported
        }
        guard let plan = buildWorkoutPlan(for: workout, unitSystem: unitSystem) else {
            throw SyncError.invalidWorkoutPlan
        }

        isSyncing = true
        defer { isSyncing = false }

        let auth = await WorkoutScheduler.shared.requestAuthorization()
        guard auth == .authorized else {
            throw SyncError.authorizationDenied
        }

        let scheduleComponents = scheduledDateComponents(for: workout)
        await WorkoutScheduler.shared.schedule(plan, at: scheduleComponents)

        let syncedAt = Date()
        lastStatusMessage = "Sent \"\(workout.title)\" to Apple Watch Workout app."
        return syncedAt
    }

    /// Batch-syncs all provided upcoming Running & Swimming workouts to Apple Watch.
    public func syncMultipleToAppleWatch(
        _ workouts: [ScheduledWorkout],
        unitSystem: UnitSystem
    ) async throws -> [UUID: Date] {
        let eligible = workouts.filter { $0.supportsAppleFitnessWatchSync && !$0.isCompleted }
        guard !eligible.isEmpty else { return [:] }
        guard WorkoutScheduler.isSupported else {
            throw SyncError.schedulerNotSupported
        }

        isSyncing = true
        defer { isSyncing = false }

        let auth = await WorkoutScheduler.shared.requestAuthorization()
        guard auth == .authorized else {
            throw SyncError.authorizationDenied
        }

        var synced: [UUID: Date] = [:]
        let now = Date()
        for workout in eligible {
            guard let plan = buildWorkoutPlan(for: workout, unitSystem: unitSystem) else { continue }
            let comps = scheduledDateComponents(for: workout)
            await WorkoutScheduler.shared.schedule(plan, at: comps)
            synced[workout.id] = now
        }
        lastStatusMessage = "Synced \(synced.count) run/swim workout\(synced.count == 1 ? "" : "s") to Apple Watch."
        return synced
    }

    private func makeWKStep(
        from planned: PlannedWorkoutStep,
        activity: HKWorkoutActivityType,
        location: HKWorkoutSessionLocationType,
        unitSystem: UnitSystem,
        isSwimming: Bool
    ) -> WorkoutKit.WorkoutStep {
        let rawGoal: WorkoutGoal
        switch planned.goalType {
        case .open:
            rawGoal = .open
        case .time:
            let secs = max(5, planned.goalValue)
            if secs >= 60 && Int(secs.rounded()) % 60 == 0 {
                rawGoal = .time(secs / 60.0, .minutes)
            } else {
                rawGoal = .time(secs, .seconds)
            }
        case .distance:
            rawGoal = makeDistanceGoal(meters: max(25, planned.goalValue), unitSystem: unitSystem, isSwimming: isSwimming)
        }

        let goal = CustomWorkout.supportsGoal(rawGoal, activity: activity, location: location) ? rawGoal : .open
        let alert = validatedHRAlert(zone: planned.targetHRZone, activity: activity, location: location)
        let label = planned.name.trimmingCharacters(in: .whitespacesAndNewlines)
        return WorkoutKit.WorkoutStep(
            goal: goal,
            alert: alert,
            displayName: label.isEmpty ? nil : label
        )
    }

    private func makeDistanceGoal(meters: Double, unitSystem: UnitSystem, isSwimming: Bool) -> WorkoutGoal {
        if isSwimming {
            if unitSystem == .imperial {
                let yards = max(25, (meters * 1.0936133).rounded())
                return .distance(yards, .yards)
            } else {
                return .distance(max(25, meters.rounded()), .meters)
            }
        } else {
            if unitSystem == .imperial {
                let miles = meters / 1609.344
                if miles >= 0.25 {
                    return .distance((miles * 100).rounded() / 100, .miles)
                } else {
                    return .distance(max(50, meters.rounded()), .meters)
                }
            } else {
                if meters >= 1000 {
                    return .distance(((meters / 1000.0) * 100).rounded() / 100, .kilometers)
                } else {
                    return .distance(max(50, meters.rounded()), .meters)
                }
            }
        }
    }

    private func validatedHRAlert(
        zone: Int?,
        activity: HKWorkoutActivityType,
        location: HKWorkoutSessionLocationType
    ) -> (any WorkoutAlert)? {
        guard let z = zone, (1...5).contains(z) else { return nil }
        let candidate = HeartRateZoneAlert.heartRate(zone: z)
        return CustomWorkout.supportsAlert(candidate, activity: activity, location: location) ? candidate : nil
    }

    private func parseZoneFromIntensityLabel(_ label: String) -> Int? {
        let lower = label.lowercased()
        for z in 1...5 {
            if lower.contains("z\(z)") || lower.contains("zone \(z)") {
                return z
            }
        }
        return nil
    }

    private func scheduledDateComponents(for workout: ScheduledWorkout) -> DateComponents {
        let cal = Calendar.current
        let todayKey = CalendarDayKey.key(for: Date(), calendar: cal)
        if workout.dayKey <= todayKey {
            let soon = Date().addingTimeInterval(300)
            return cal.dateComponents([.year, .month, .day, .hour, .minute], from: soon)
        }
        var comps = cal.dateComponents([.year, .month, .day], from: workout.date)
        comps.hour = 7
        comps.minute = 0
        return comps
    }
    #else
    public func syncWorkoutToAppleWatch(
        _ workout: ScheduledWorkout,
        unitSystem: UnitSystem
    ) async throws -> Date {
        throw SyncError.unsupportedPlatform
    }

    public func syncMultipleToAppleWatch(
        _ workouts: [ScheduledWorkout],
        unitSystem: UnitSystem
    ) async throws -> [UUID: Date] {
        throw SyncError.unsupportedPlatform
    }
    #endif
}
