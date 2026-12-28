import Foundation
import TriCore
#if canImport(WidgetKit)
import WidgetKit
#endif

/// Writes a fresh `WidgetSnapshot` to the shared App Group container (`group.com.devonminor.triflow`)
/// and requests `WidgetCenter` to reload timelines so Home Screen 2x2 widgets stay instantly up to date.
@MainActor
public final class WidgetSnapshotBridge {
    public static let shared = WidgetSnapshotBridge()

    private var cachedWeatherDayKey: String?
    private var cachedTodayWeather: WorkoutWeatherInfo?
    private var weatherFetchTask: Task<Void, Never>?

    private init() {}

    public func publishSnapshot(
        settings: AthleteSettings,
        completedSessions: [MultiSportSession],
        scheduledWorkouts: [ScheduledWorkout],
        dayStatuses: [String: CalendarDayStatus],
        scheduledRaces: [ScheduledRace],
        fetchWeatherIfNeeded: Bool = true
    ) {
        let now = Date()
        let todayKey = CalendarDayKey.key(for: now)
        if cachedWeatherDayKey != todayKey {
            cachedWeatherDayKey = todayKey
            cachedTodayWeather = nil
        }

        let deduplicated = MultiSportSession.deduplicated(completedSessions)
        let snapshot = WidgetSnapshot.build(
            settings: settings,
            completedSessions: deduplicated,
            scheduledWorkouts: scheduledWorkouts,
            dayStatuses: dayStatuses,
            scheduledRaces: scheduledRaces,
            todayWeather: cachedTodayWeather,
            referenceDate: now
        )
        writeSnapshotToAppGroup(snapshot)

        if fetchWeatherIfNeeded && cachedTodayWeather == nil && weatherFetchTask == nil {
            weatherFetchTask = Task { [weak self] in
                defer { self?.weatherFetchTask = nil }
                guard let weather = await WorkoutWeatherService.shared.weatherForDayKey(todayKey) else {
                    return
                }
                guard let self else { return }
                self.cachedWeatherDayKey = todayKey
                self.cachedTodayWeather = weather
                let refreshed = WidgetSnapshot.build(
                    settings: settings,
                    completedSessions: deduplicated,
                    scheduledWorkouts: scheduledWorkouts,
                    dayStatuses: dayStatuses,
                    scheduledRaces: scheduledRaces,
                    todayWeather: weather,
                    referenceDate: Date()
                )
                self.writeSnapshotToAppGroup(refreshed)
            }
        }
    }

    private func writeSnapshotToAppGroup(_ snapshot: WidgetSnapshot) {
        guard let containerURL = FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: TriFlowWidgetConstants.appGroupID
        ) else {
            return
        }
        let targetURL = containerURL.appendingPathComponent(TriFlowWidgetConstants.snapshotFilename)
        do {
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            let data = try encoder.encode(snapshot)
            try data.write(to: targetURL, options: .atomic)
            #if canImport(WidgetKit) && os(iOS)
            WidgetCenter.shared.reloadAllTimelines()
            #endif
        } catch {
            // Non-fatal; app continues normally if App Group container is unavailable
        }
    }
}
