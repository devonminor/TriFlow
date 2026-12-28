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
        let snap = Self.loadSharedSnapshot() ?? WidgetSnapshot(generatedAt: now)

        var entries: [TriFlowWidgetEntry] = [
            TriFlowWidgetEntry(date: now, snapshot: snap, isPlaceholder: false)
        ]

        // Schedule midnight rollovers so race countdowns and "Today's Plan" stay fresh automatically
        let startOfToday = cal.startOfDay(for: now)
        if let nextMidnight = cal.date(byAdding: .day, value: 1, to: startOfToday) {
            entries.append(TriFlowWidgetEntry(date: nextMidnight, snapshot: snap, isPlaceholder: false))
        }
        if let secondMidnight = cal.date(byAdding: .day, value: 2, to: startOfToday) {
            entries.append(TriFlowWidgetEntry(date: secondMidnight, snapshot: snap, isPlaceholder: false))
        }

        let timeline = Timeline(entries: entries, policy: .atEnd)
        completion(timeline)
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
