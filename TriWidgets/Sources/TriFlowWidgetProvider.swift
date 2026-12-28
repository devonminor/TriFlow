import Foundation
import SwiftUI
import WidgetKit
import TriCore

struct TriFlowWidgetEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot
    let isPlaceholder: Bool
}

struct TriFlowWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> TriFlowWidgetEntry {
        TriFlowWidgetEntry(
            date: Date(),
            snapshot: WidgetSnapshot.previewSample(),
            isPlaceholder: true
        )
    }

    func getSnapshot(in context: Context, completion: @escaping (TriFlowWidgetEntry) -> Void) {
        if context.isPreview {
            completion(TriFlowWidgetEntry(date: Date(), snapshot: WidgetSnapshot.previewSample(), isPlaceholder: true))
            return
        }
        let snap = Self.loadSharedSnapshot() ?? WidgetSnapshot.previewSample()
        completion(TriFlowWidgetEntry(date: Date(), snapshot: snap, isPlaceholder: false))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<TriFlowWidgetEntry>) -> Void) {
        let now = Date()
        let cal = Calendar.current
        let baseSnap = Self.loadSharedSnapshot() ?? WidgetSnapshot(generatedAt: now)

        Task {
            var snap = baseSnap
            if let liveWeather = await Self.fetchCurrentWeather() {
                snap.todayWeather = liveWeather
            }

            var entries: [TriFlowWidgetEntry] = [
                TriFlowWidgetEntry(date: now, snapshot: snap, isPlaceholder: false)
            ]

            // Schedule midnight rollovers so race countdowns and "Today's Plan" stay fresh automatically
            let startOfToday = cal.startOfDay(for: now)
            let nextMidnight = cal.date(byAdding: .day, value: 1, to: startOfToday) ?? now.addingTimeInterval(3600 * 6)
            entries.append(TriFlowWidgetEntry(date: nextMidnight, snapshot: snap, isPlaceholder: false))
            if let secondMidnight = cal.date(byAdding: .day, value: 2, to: startOfToday) {
                entries.append(TriFlowWidgetEntry(date: secondMidnight, snapshot: snap, isPlaceholder: false))
            }

            // Ask WidgetKit to refresh weather automatically every ~2 hours (or at midnight if sooner)
            let twoHoursLater = now.addingTimeInterval(2 * 3600)
            let refreshDate = min(twoHoursLater, nextMidnight)
            let timeline = Timeline(entries: entries, policy: .after(refreshDate))
            completion(timeline)
        }
    }

    /// Lightweight background Open-Meteo current-conditions fetch so widget temperature stays live without opening the app.
    private static func fetchCurrentWeather() async -> WorkoutWeatherInfo? {
        let urlString = "https://api.open-meteo.com/v1/forecast?latitude=40.6602&longitude=-73.9690&current=temperature_2m,weather_code,wind_speed_10m&daily=temperature_2m_max,temperature_2m_min,precipitation_probability_max&forecast_days=1&timezone=auto"
        guard let url = URL(string: urlString) else { return nil }
        var req = URLRequest(url: url)
        req.timeoutInterval = 5
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode),
              let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let current = json["current"] as? [String: Any],
              let temp = current["temperature_2m"] as? Double else {
            return nil
        }

        let code = (current["weather_code"] as? Int) ?? 0
        let wind = current["wind_speed_10m"] as? Double
        let daily = json["daily"] as? [String: Any]
        let hi = (daily?["temperature_2m_max"] as? [Double])?.first
        let lo = (daily?["temperature_2m_min"] as? [Double])?.first
        let precip = (daily?["precipitation_probability_max"] as? [Int])?.first
        let (condText, condSym) = describeWMO(code)

        return WorkoutWeatherInfo(
            temperatureCelsius: temp,
            tempHighCelsius: hi,
            tempLowCelsius: lo,
            humidityPercent: nil,
            windSpeedKph: wind,
            precipitationChancePercent: precip,
            conditionText: condText,
            conditionSymbol: condSym,
            sourceLabel: "Outdoor Forecast"
        )
    }

    private static func describeWMO(_ code: Int) -> (String, String) {
        switch code {
        case 0: return ("Clear Sky", "sun.max.fill")
        case 1, 2: return ("Partly Cloudy", "cloud.sun.fill")
        case 3: return ("Overcast", "cloud.fill")
        case 45, 48: return ("Foggy", "cloud.fog.fill")
        case 51, 53, 55, 56, 57: return ("Drizzle", "cloud.drizzle.fill")
        case 61, 63, 65, 66, 67, 80, 81, 82: return ("Rain", "cloud.rain.fill")
        case 71, 73, 75, 77, 85, 86: return ("Snow", "cloud.snow.fill")
        case 95, 96, 99: return ("Thunderstorms", "cloud.bolt.rain.fill")
        default: return ("Mild", "cloud.sun.fill")
        }
    }

    static func loadSharedSnapshot() -> WidgetSnapshot? {
        guard let containerURL = FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: TriFlowWidgetConstants.appGroupID
        ) else {
            return nil
        }
        let fileURL = containerURL.appendingPathComponent(TriFlowWidgetConstants.snapshotFilename)
        guard let data = try? Data(contentsOf: fileURL) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(WidgetSnapshot.self, from: data)
    }
}

// MARK: - Shared Widget Styling Helpers

enum WidgetPalette {
    static let bgTop = Color(red: 0.05, green: 0.09, blue: 0.17)
    static let bgBottom = Color(red: 0.03, green: 0.05, blue: 0.11)
    static let cardFill = Color.white.opacity(0.08)
    static let cardStroke = Color.white.opacity(0.12)
    static let electricCyan = Color(red: 0.0, green: 0.71, blue: 0.85)
    static let runEmerald = Color(red: 0.20, green: 0.78, blue: 0.35)
    static let raceGold = Color(red: 1.0, green: 0.82, blue: 0.22)
    static let coralOrange = Color(red: 1.0, green: 0.42, blue: 0.21)

    static func color(for discipline: TrainingDiscipline) -> Color {
        color(hex: discipline.accentHex)
    }

    static func color(hex: String) -> Color {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r = Double((int >> 16) & 0xFF) / 255.0
        let g = Double((int >> 8) & 0xFF) / 255.0
        let b = Double(int & 0xFF) / 255.0
        return Color(red: r, green: g, blue: b)
    }

    static func shortDayPrefix(for dayKey: String, relativeTo referenceDate: Date) -> String {
        let cal = Calendar.current
        let todayKey = CalendarDayKey.key(for: referenceDate, calendar: cal)
        if dayKey == todayKey { return "Today" }
        if let tomorrow = cal.date(byAdding: .day, value: 1, to: referenceDate),
           CalendarDayKey.key(for: tomorrow, calendar: cal) == dayKey {
            return "Tmrw"
        }
        guard let date = CalendarDayKey.date(from: dayKey, calendar: cal) else { return dayKey }
        return date.formatted(.dateTime.weekday(.abbreviated))
    }

    /// Compact temperature string for small widgets (e.g. `"48°"` instead of `"48°F"`).
    static func compactTemperature(_ weather: WorkoutWeatherInfo, unitSystem: UnitSystem) -> String {
        if unitSystem == .imperial {
            let f = Int((weather.temperatureCelsius * 9.0 / 5.0 + 32.0).rounded())
            return "\(f)°"
        }
        return "\(Int(weather.temperatureCelsius.rounded()))°"
    }
}
