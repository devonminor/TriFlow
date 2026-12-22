import Foundation
import HealthKit

/// Streams live 1 Hz Apple Watch optical wrist heart rate during an indoor ride
/// so you can compare it side-by-side against your Polar H10 chest strap on both Watch and iPhone.
/// Discards the local Watch workout container on stop so only the iPhone saves the authoritative
/// Power + Cadence + Polar H10 + Exertion Level workout to Apple Fitness (zero duplicate workouts).
@MainActor
final class WatchHeartRateMonitor: NSObject, ObservableObject {
    @Published var liveWristHeartRateBPM: Int?
    @Published var isMonitoring: Bool = false

    var onHeartRateUpdate: ((Int) -> Void)?

    private let healthStore = HKHealthStore()
    private var session: HKWorkoutSession?
    private var builder: HKLiveWorkoutBuilder?

    func startMonitoring() async {
        guard HKHealthStore.isHealthDataAvailable(), !isMonitoring else { return }

        let readTypes: Set<HKObjectType> = [HKQuantityType(.heartRate)]
        let shareTypes: Set<HKSampleType> = [HKObjectType.workoutType()]
        try? await healthStore.requestAuthorization(toShare: shareTypes, read: readTypes)

        let config = HKWorkoutConfiguration()
        config.activityType = .cycling
        config.locationType = .indoor

        do {
            let workoutSession = try HKWorkoutSession(healthStore: healthStore, configuration: config)
            let liveBuilder = workoutSession.associatedWorkoutBuilder()
            liveBuilder.dataSource = HKLiveWorkoutDataSource(healthStore: healthStore, workoutConfiguration: config)
            liveBuilder.delegate = self
            workoutSession.delegate = self

            self.session = workoutSession
            self.builder = liveBuilder

            let now = Date()
            workoutSession.startActivity(with: now)
            try await liveBuilder.beginCollection(at: now)
            isMonitoring = true
        } catch {
            isMonitoring = false
        }
    }

    func stopMonitoring() {
        guard isMonitoring else { return }
        session?.end()
        builder?.discardWorkout()
        session = nil
        builder = nil
        isMonitoring = false
    }
}

extension WatchHeartRateMonitor: HKWorkoutSessionDelegate, HKLiveWorkoutBuilderDelegate {
    nonisolated func workoutSession(
        _ workoutSession: HKWorkoutSession,
        didChangeTo toState: HKWorkoutSessionState,
        from fromState: HKWorkoutSessionState,
        date: Date
    ) {}

    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession, didFailWithError error: Error) {
        Task { @MainActor in
            self.isMonitoring = false
        }
    }

    nonisolated func workoutBuilderDidCollectEvent(_ workoutBuilder: HKLiveWorkoutBuilder) {}

    nonisolated func workoutBuilder(
        _ workoutBuilder: HKLiveWorkoutBuilder,
        didCollectDataOf collectedTypes: Set<HKSampleType>
    ) {
        let hrType = HKQuantityType(.heartRate)
        guard collectedTypes.contains(hrType),
              let stats = workoutBuilder.statistics(for: hrType),
              let quantity = stats.mostRecentQuantity() else { return }

        let bpm = Int(quantity.doubleValue(for: HKUnit.count().unitDivided(by: .minute())).rounded())
        Task { @MainActor in
            self.liveWristHeartRateBPM = bpm
            self.onHeartRateUpdate?(bpm)
        }
    }
}
