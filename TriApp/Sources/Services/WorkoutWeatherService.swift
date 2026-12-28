import Foundation
import CoreLocation
import TriCore

public struct HourlyWeatherPoint: Identifiable, Equatable, Sendable {
    public let hour: Int // 0...23
    public let temperatureCelsius: Double
    public let precipitationChancePercent: Int?
    public let windSpeedKph: Double?
    public let conditionText: String
    public let conditionSymbol: String

    public var id: Int { hour }

    public var shortHourLabel: String {
        switch hour {
        case 0: return "12a"
        case 1...11: return "\(hour)a"
        case 12: return "12p"
        default: return "\(hour - 12)p"
        }
    }

    public func formattedCompactTemperature(unitSystem: UnitSystem) -> String {
        if unitSystem == .imperial {
            return "\(Int((temperatureCelsius * 9.0 / 5.0 + 32.0).rounded()))°"
        }
        return "\(Int(temperatureCelsius.rounded()))°"
    }

    public func formattedCompactWind(unitSystem: UnitSystem) -> String? {
        guard let kph = windSpeedKph else { return nil }
        if unitSystem == .imperial {
            return "\(Int((kph * 0.621371).rounded())) mph"
        }
        return "\(Int(kph.rounded())) km/h"
    }
}

/// Lightweight zero-API-key outdoor weather lookup service backed by Open-Meteo:
/// - Fetches daily + hour-by-hour outdoor weather forecasts (today through +14 days) for calendar days & scheduled workouts
/// - Fetches historical hourly outdoor weather for past workouts when Apple Health didn't attach weather metadata
@MainActor
public final class WorkoutWeatherService: ObservableObject {
    public static let shared = WorkoutWeatherService()

    /// Default fallback coordinate (Prospect Park, Brooklyn NY) when a workout has no GPS coordinates yet.
    public static let defaultCoordinate = CLLocationCoordinate2D(latitude: 40.6602, longitude: -73.9690)

    private var forecastCache: [String: WorkoutWeatherInfo] = [:]
    private var hourlyCache: [String: [HourlyWeatherPoint]] = [:]
    private var pastCache: [String: WorkoutWeatherInfo] = [:]

    private init() {}

    /// Fetches hour-by-hour outdoor weather (24 hours, 0...23) for a `YYYY-MM-DD` date.
    public func hourlyWeatherForDayKey(
        _ dayKey: String,
        coordinate: CLLocationCoordinate2D? = nil
    ) async -> [HourlyWeatherPoint] {
        if let cached = hourlyCache[dayKey] {
            return cached
        }
        guard let targetDate = CalendarDayKey.date(from: dayKey) else { return [] }
        let coord = coordinate ?? Self.defaultCoordinate
        let daysDelta = Calendar.current.dateComponents(
            [.day],
            from: Calendar.current.startOfDay(for: Date()),
            to: Calendar.current.startOfDay(for: targetDate)
        ).day ?? 0

        guard daysDelta <= 15 && daysDelta >= -3650 else { return [] }

        let urlString: String
        if daysDelta >= -2 {
            urlString = String(
                format: "https://api.open-meteo.com/v1/forecast?latitude=%.4f&longitude=%.4f&hourly=temperature_2m,weather_code,precipitation_probability,wind_speed_10m&start_date=%@&end_date=%@&timezone=auto",
                coord.latitude, coord.longitude, dayKey, dayKey
            )
        } else {
            urlString = String(
                format: "https://archive-api.open-meteo.com/v1/archive?latitude=%.4f&longitude=%.4f&hourly=temperature_2m,weather_code,precipitation_probability,wind_speed_10m&start_date=%@&end_date=%@&timezone=auto",
                coord.latitude, coord.longitude, dayKey, dayKey
            )
        }

        guard let url = URL(string: urlString) else { return [] }
        do {
            var req = URLRequest(url: url)
            req.timeoutInterval = 12
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode),
                  let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
                  let hourly = json["hourly"] as? [String: Any] else {
                return []
            }

            let temps = (hourly["temperature_2m"] as? [Double]) ?? []
            let codes = (hourly["weather_code"] as? [Int]) ?? []
            let precips = (hourly["precipitation_probability"] as? [Int]) ?? []
            let winds = (hourly["wind_speed_10m"] as? [Double]) ?? []

            let count = min(24, temps.count)
            guard count > 0 else { return [] }
            let points: [HourlyWeatherPoint] = (0..<count).map { hour in
                let code = hour < codes.count ? codes[hour] : 0
                let (condText, condSym) = Self.describeWMO(code)
                return HourlyWeatherPoint(
                    hour: hour,
                    temperatureCelsius: temps[hour],
                    precipitationChancePercent: hour < precips.count ? precips[hour] : nil,
                    windSpeedKph: hour < winds.count ? winds[hour] : nil,
                    conditionText: condText,
                    conditionSymbol: condSym
                )
            }
            hourlyCache[dayKey] = points
            return points
        } catch {
            return []
        }
    }

    /// Fetches daily outdoor weather forecast for a `YYYY-MM-DD` date (supports today through +14 days, or past dates).
    public func weatherForDayKey(
        _ dayKey: String,
        coordinate: CLLocationCoordinate2D? = nil
    ) async -> WorkoutWeatherInfo? {
        if let cached = forecastCache[dayKey] {
            return cached
        }
        guard let targetDate = CalendarDayKey.date(from: dayKey) else { return nil }
        let coord = coordinate ?? Self.defaultCoordinate
        let daysDelta = Calendar.current.dateComponents(
            [.day],
            from: Calendar.current.startOfDay(for: Date()),
            to: Calendar.current.startOfDay(for: targetDate)
        ).day ?? 0

        // Open-Meteo forecasts cover up to 16 days ahead; archive covers historical dates
        guard daysDelta <= 15 && daysDelta >= -3650 else { return nil }

        let urlString: String
        let sourceLabel: String
        if daysDelta >= -2 {
            sourceLabel = daysDelta >= 0 ? "Outdoor Forecast" : "Historical Weather"
            urlString = String(
                format: "https://api.open-meteo.com/v1/forecast?latitude=%.4f&longitude=%.4f&daily=weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max,wind_speed_10m_max&start_date=%@&end_date=%@&timezone=auto",
                coord.latitude, coord.longitude, dayKey, dayKey
            )
        } else {
            sourceLabel = "Historical Weather"
            urlString = String(
                format: "https://archive-api.open-meteo.com/v1/archive?latitude=%.4f&longitude=%.4f&daily=weather_code,temperature_2m_max,temperature_2m_min,wind_speed_10m_max&start_date=%@&end_date=%@&timezone=auto",
                coord.latitude, coord.longitude, dayKey, dayKey
            )
        }

        guard let url = URL(string: urlString) else { return nil }
        do {
            var req = URLRequest(url: url)
            req.timeoutInterval = 12
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode),
                  let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
                  let daily = json["daily"] as? [String: Any] else {
                return nil
            }

            let highs = (daily["temperature_2m_max"] as? [Double]) ?? []
            let lows = (daily["temperature_2m_min"] as? [Double]) ?? []
            let codes = (daily["weather_code"] as? [Int]) ?? []
            let winds = (daily["wind_speed_10m_max"] as? [Double]) ?? []
            let precips = (daily["precipitation_probability_max"] as? [Int]) ?? []

            guard let hi = highs.first, let lo = lows.first else { return nil }
            let code = codes.first ?? 0
            let (condText, condSym) = Self.describeWMO(code)
            let info = WorkoutWeatherInfo(
                temperatureCelsius: (hi + lo) / 2.0,
                tempHighCelsius: hi,
                tempLowCelsius: lo,
                humidityPercent: nil,
                windSpeedKph: winds.first,
                precipitationChancePercent: precips.first,
                conditionText: condText,
                conditionSymbol: condSym,
                sourceLabel: sourceLabel
            )
            forecastCache[dayKey] = info
            return info
        } catch {
            return nil
        }
    }

    /// Fetches hourly outdoor weather for a specific past workout timestamp & GPS coordinate.
    public func weatherForPastWorkout(
        date: Date,
        coordinate: CLLocationCoordinate2D? = nil
    ) async -> WorkoutWeatherInfo? {
        let dayKey = CalendarDayKey.key(for: date)
        let hour = max(0, min(23, Calendar.current.component(.hour, from: date)))
        let cacheKey = "\(dayKey)-\(hour)"
        if let cached = pastCache[cacheKey] {
            return cached
        }

        let coord = coordinate ?? Self.defaultCoordinate
        let daysDelta = Calendar.current.dateComponents(
            [.day],
            from: Calendar.current.startOfDay(for: Date()),
            to: Calendar.current.startOfDay(for: date)
        ).day ?? 0

        let endpoint = daysDelta >= -2 ? "https://api.open-meteo.com/v1/forecast" : "https://archive-api.open-meteo.com/v1/archive"
        let urlString = String(
            format: "%@?latitude=%.4f&longitude=%.4f&hourly=temperature_2m,relative_humidity_2m,weather_code,wind_speed_10m&start_date=%@&end_date=%@&timezone=auto",
            endpoint, coord.latitude, coord.longitude, dayKey, dayKey
        )
        guard let url = URL(string: urlString) else { return nil }

        do {
            var req = URLRequest(url: url)
            req.timeoutInterval = 12
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode),
                  let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
                  let hourly = json["hourly"] as? [String: Any] else {
                return nil
            }

            let temps = (hourly["temperature_2m"] as? [Double]) ?? []
            let hums = (hourly["relative_humidity_2m"] as? [Int]) ?? []
            let codes = (hourly["weather_code"] as? [Int]) ?? []
            let winds = (hourly["wind_speed_10m"] as? [Double]) ?? []
            guard hour < temps.count else { return nil }

            let code = hour < codes.count ? codes[hour] : 0
            let (condText, condSym) = Self.describeWMO(code)
            let info = WorkoutWeatherInfo(
                temperatureCelsius: temps[hour],
                humidityPercent: hour < hums.count ? hums[hour] : nil,
                windSpeedKph: hour < winds.count ? winds[hour] : nil,
                conditionText: condText,
                conditionSymbol: condSym,
                sourceLabel: "Outdoor Weather"
            )
            pastCache[cacheKey] = info
            return info
        } catch {
            return nil
        }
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
}
