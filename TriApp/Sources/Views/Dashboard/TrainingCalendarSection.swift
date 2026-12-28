import SwiftUI
import UniformTypeIdentifiers
import TriCore
#if os(iOS)
import UIKit
import WorkoutKit
#elseif os(macOS)
import AppKit
#endif

/// Interactive Month Calendar embedded in the Training Hub supporting:
/// - Navigating past and future months
/// - Marking ANY day (past or future) as Missed / Off with reason (Vacation, Sick, Not Feeling It / Burnt Out, Rest Day, etc.)
/// - Viewing completed workouts, future scheduled workouts, and launching the External AI Schedule Importer
public struct TrainingCalendarCard: View {
    @EnvironmentObject private var store: TriFlowStore

    let completedSessions: [MultiSportSession]
    let onSelectCompletedSession: (MultiSportSession) -> Void
    let onSelectDayKey: (String) -> Void
    let onOpenAISchedule: () -> Void
    var showPrimaryRaceInStrip: Bool = true

    @State private var displayedMonthStart: Date = {
        let cal = Calendar.current
        let comps = cal.dateComponents([.year, .month], from: Date())
        return cal.date(from: comps) ?? Date()
    }()

    private let calendar = Calendar.current
    private let weekdayLabels = ["S", "M", "T", "W", "T", "F", "S"]

    private var monthTitle: String {
        displayedMonthStart.formatted(.dateTime.month(.wide).year())
    }

    private var todayKey: String {
        CalendarDayKey.key(for: Date(), calendar: calendar)
    }

    private var sessionsByDay: [String: [MultiSportSession]] {
        Dictionary(grouping: completedSessions) { CalendarDayKey.key(for: $0.startDate, calendar: calendar) }
    }

    private var scheduledByDay: [String: [ScheduledWorkout]] {
        Dictionary(grouping: store.scheduledWorkouts) { $0.dayKey }
    }

    private var monthGridDays: [Date?] {
        guard let range = calendar.range(of: .day, in: .month, for: displayedMonthStart) else { return [] }
        let firstWeekday = calendar.component(.weekday, from: displayedMonthStart) // 1 = Sun ... 7 = Sat
        let leadingBlanks = max(0, firstWeekday - 1)
        var slots: [Date?] = Array(repeating: nil, count: leadingBlanks)
        for day in range {
            if let date = calendar.date(byAdding: .day, value: day - 1, to: displayedMonthStart) {
                slots.append(date)
            }
        }
        return slots
    }

    @State private var showAddRaceSheet = false
    @State private var selectedRaceForPlanner: ScheduledRace? = nil

    private var racesByDay: [String: [ScheduledRace]] {
        Dictionary(grouping: store.scheduledRaces) { $0.dayKey }
    }

    private var stripRaces: [ScheduledRace] {
        showPrimaryRaceInStrip ? store.upcomingRaces : Array(store.upcomingRaces.dropFirst())
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Text("TRAINING CALENDAR")
                    .font(.caption.bold())
                    .tracking(1.2)
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    showAddRaceSheet = true
                } label: {
                    Label("Race", systemImage: "flag.checkered")
                        .font(.caption.bold())
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(Color.yellow.opacity(0.18), in: Capsule())
                        .foregroundStyle(.yellow)
                }
                .buttonStyle(.plain)

                Button(action: onOpenAISchedule) {
                    Label("AI Plan", systemImage: "sparkles")
                        .font(.caption.bold())
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(TriTheme.electricCyan.opacity(0.20), in: Capsule())
                        .foregroundStyle(TriTheme.electricCyan)
                }
                .buttonStyle(.plain)
            }

            // Upcoming Scheduled Race Countdown Strip (excludes primary race when shown above the calendar)
            if !stripRaces.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(stripRaces) { race in
                            let countdown = race.formattedExpandedCountdown(format: store.settings.raceCountdownFormat)
                            Button {
                                selectedRaceForPlanner = race
                            } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: race.category.systemImage)
                                        .font(.subheadline.bold())
                                        .foregroundStyle(.black)
                                        .frame(width: 32, height: 32)
                                        .background(Color.yellow, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                                    VStack(alignment: .leading, spacing: 2) {
                                        HStack(spacing: 5) {
                                            Text("RACE \(race.priority)")
                                                .font(.system(size: 9, weight: .black))
                                                .foregroundStyle(.yellow)
                                            Text("• \(race.date.formatted(.dateTime.month(.abbreviated).day().year()))")
                                                .font(.system(size: 10, weight: .semibold))
                                                .foregroundStyle(.secondary)
                                        }
                                        Text(race.name)
                                            .font(.caption.bold())
                                            .foregroundStyle(.white)
                                            .lineLimit(1)
                                    }
                                    VStack(alignment: .trailing, spacing: 0) {
                                        Text(countdown.primary)
                                            .font(.system(size: 15, weight: .heavy, design: .rounded))
                                            .monospacedDigit()
                                            .foregroundStyle(.yellow)
                                        Text(countdown.subtitle)
                                            .font(.system(size: 8, weight: .bold))
                                            .foregroundStyle(.secondary)
                                    }
                                    .fixedSize(horizontal: true, vertical: false)
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 9)
                                .background(Color.yellow.opacity(0.10), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color.yellow.opacity(0.40), lineWidth: 1))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            TriGlassCard {
                VStack(spacing: 12) {
                    // Month navigation header
                    HStack {
                        Button { shiftMonth(by: -1) } label: {
                            Image(systemName: "chevron.left")
                                .font(.subheadline.bold())
                                .frame(width: 30, height: 30)
                                .background(Color.white.opacity(0.08), in: Circle())
                        }
                        .buttonStyle(.plain)

                        Spacer()

                        Text(monthTitle)
                            .font(.subheadline.bold())

                        Spacer()

                        Button("Today") {
                            let comps = calendar.dateComponents([.year, .month], from: Date())
                            withAnimation(.easeInOut(duration: 0.2)) {
                                displayedMonthStart = calendar.date(from: comps) ?? Date()
                            }
                        }
                        .font(.caption2.bold())
                        .foregroundStyle(TriTheme.electricCyan)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(TriTheme.electricCyan.opacity(0.14), in: Capsule())
                        .buttonStyle(.plain)

                        Button { shiftMonth(by: 1) } label: {
                            Image(systemName: "chevron.right")
                                .font(.subheadline.bold())
                                .frame(width: 30, height: 30)
                                .background(Color.white.opacity(0.08), in: Circle())
                        }
                        .buttonStyle(.plain)
                    }

                    // Weekday header
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 4) {
                        ForEach(Array(weekdayLabels.enumerated()), id: \.offset) { _, label in
                            Text(label)
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity)
                        }
                    }

                    // Day cells
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 6) {
                        ForEach(Array(monthGridDays.enumerated()), id: \.offset) { _, maybeDate in
                            if let date = maybeDate {
                                dayCell(for: date)
                            } else {
                                Color.clear.frame(height: 44)
                            }
                        }
                    }

                    // Compact Legend
                    HStack(spacing: 10) {
                        legendItem(dot: TriTheme.runEmerald, filled: true, label: "Done")
                        legendItem(dot: TriTheme.electricCyan, filled: false, label: "Plan")
                        HStack(spacing: 3) {
                            Image(systemName: "flag.checkered")
                                .font(.system(size: 9))
                                .foregroundStyle(.yellow)
                            Text("Race")
                                .font(.system(size: 10))
                                .foregroundStyle(.secondary)
                        }
                        HStack(spacing: 3) {
                            Image(systemName: "airplane")
                                .font(.system(size: 9))
                                .foregroundStyle(Color.cyan)
                            Text("Off")
                                .font(.system(size: 10))
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text("Tap day")
                            .font(.system(size: 10))
                            .foregroundStyle(.tertiary)
                    }
                    .padding(.top, 2)
                }
            }
        }
        .sheet(isPresented: $showAddRaceSheet) {
            ScheduleRaceSheet()
                .environmentObject(store)
                #if os(macOS)
                .frame(minWidth: 440, minHeight: 500)
                #endif
        }
        .sheet(item: $selectedRaceForPlanner) { race in
            RacePlannerSheet(race: race)
                .environmentObject(store)
                #if os(macOS)
                .frame(minWidth: 460, minHeight: 600)
                #endif
        }
    }

    private func dayCell(for date: Date) -> some View {
        let key = CalendarDayKey.key(for: date, calendar: calendar)
        let dayNum = calendar.component(.day, from: date)
        let isToday = (key == todayKey)
        let status = store.calendarDayStatuses[key]
        let completed = sessionsByDay[key] ?? []
        let planned = scheduledByDay[key] ?? []
        let races = racesByDay[key] ?? []

        let cellBg: Color = {
            if !races.isEmpty {
                return Color.yellow.opacity(0.22)
            }
            if let status {
                let hex = status.primaryReason?.badgeHexColor ?? "#94A3B8"
                return colorFromHex(hex).opacity(0.18)
            }
            if isToday {
                return TriTheme.electricCyan.opacity(0.16)
            }
            return Color.white.opacity(0.03)
        }()

        let borderColor: Color = {
            if !races.isEmpty { return .yellow }
            if isToday { return TriTheme.electricCyan }
            if let status {
                let hex = status.primaryReason?.badgeHexColor ?? "#94A3B8"
                return colorFromHex(hex).opacity(0.55)
            }
            if !planned.isEmpty { return Color.white.opacity(0.18) }
            return Color.clear
        }()

        return Button {
            onSelectDayKey(key)
        } label: {
            VStack(spacing: 3) {
                Text("\(dayNum)")
                    .font(.system(size: 12, weight: (isToday || !races.isEmpty) ? .heavy : .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(!races.isEmpty ? .yellow : (isToday ? TriTheme.electricCyan : .white))

                if !races.isEmpty {
                    Image(systemName: "flag.checkered")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.yellow)
                        .frame(height: 10)
                } else if let status {
                    if status.reasons.isEmpty {
                        Image(systemName: "text.bubble.fill")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(.secondary)
                            .frame(height: 10)
                    } else if status.reasons.count == 1, let r = status.reasons.first {
                        Image(systemName: r.systemImage)
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(colorFromHex(r.badgeHexColor))
                            .frame(height: 10)
                    } else {
                        HStack(spacing: 2) {
                            ForEach(status.reasons.prefix(2)) { r in
                                Image(systemName: r.systemImage)
                                    .font(.system(size: 8, weight: .bold))
                                    .foregroundStyle(colorFromHex(r.badgeHexColor))
                            }
                            if status.reasons.count > 2 {
                                Text("+\(status.reasons.count - 2)")
                                    .font(.system(size: 7, weight: .heavy))
                                    .foregroundStyle(.white.opacity(0.85))
                            }
                        }
                        .frame(height: 10)
                    }
                } else if !completed.isEmpty || !planned.isEmpty {
                    HStack(spacing: 2.5) {
                        ForEach(Array(completed.prefix(3).enumerated()), id: \.offset) { _, s in
                            Circle()
                                .fill(TriTheme.color(for: s.discipline))
                                .frame(width: 5, height: 5)
                        }
                        ForEach(Array(planned.prefix(max(0, 3 - completed.count)).enumerated()), id: \.offset) { _, w in
                            Circle()
                                .stroke(TriTheme.color(for: w.discipline), lineWidth: 1.4)
                                .frame(width: 5, height: 5)
                        }
                    }
                    .frame(height: 10)
                } else {
                    Color.clear.frame(height: 10)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 44)
            .background(cellBg, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(borderColor, lineWidth: (isToday || !races.isEmpty) ? 1.4 : 0.9)
            )
        }
        .buttonStyle(.plain)
    }

    private func legendItem(dot: Color, filled: Bool, label: String) -> some View {
        HStack(spacing: 4) {
            if filled {
                Circle().fill(dot).frame(width: 6, height: 6)
            } else {
                Circle().stroke(dot, lineWidth: 1.5).frame(width: 6, height: 6)
            }
            Text(label)
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
        }
    }

    private func shiftMonth(by delta: Int) {
        if let next = calendar.date(byAdding: .month, value: delta, to: displayedMonthStart) {
            withAnimation(.easeInOut(duration: 0.2)) {
                displayedMonthStart = next
            }
        }
    }
}

/// Day inspector sheet for ANY past or future date:
/// - Mark day as Missed / Off with one or more reasons (Vacation, Sick, Not Feeling It / Burnt Out, Rest Day, etc.) + custom reasoning
/// - Schedule a new workout on this day or open the External AI Schedule Importer
/// - View & tap completed activities or launch scheduled cycling workouts on the Wahoo KICKR CORE II
public struct CalendarDayDetailSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: TriFlowStore

    let dayKey: String
    let completedSessions: [MultiSportSession]
    let onSelectCompletedSession: (MultiSportSession) -> Void
    let onOpenAISchedule: () -> Void

    @State private var selectedReasons: [MissedDayReason] = []
    @State private var statusNote: String = ""
    @State private var showAddWorkoutSheet = false
    @State private var showAddRaceSheet = false
    @State private var selectedRaceForPlanner: ScheduledRace? = nil
    @State private var dayWeather: WorkoutWeatherInfo? = nil
    @State private var dayHourlyWeather: [HourlyWeatherPoint] = []
    #if os(iOS)
    @State private var previewWorkoutPlan: WorkoutPlan? = nil
    @State private var showWorkoutPreview: Bool = false
    #endif

    private var date: Date {
        CalendarDayKey.date(from: dayKey) ?? Date()
    }

    private var todayKey: String {
        CalendarDayKey.key(for: Date())
    }

    private var dayTemporalBadge: String {
        if dayKey == todayKey { return "TODAY" }
        return dayKey > todayKey ? "UPCOMING" : "PAST DAY"
    }

    private var dayScheduledWorkouts: [ScheduledWorkout] {
        store.scheduledWorkouts.filter { $0.dayKey == dayKey }
    }

    private var dayRaces: [ScheduledRace] {
        store.scheduledRaces.filter { $0.dayKey == dayKey }
    }

    private var hasAnyDayStatus: Bool {
        !selectedReasons.isEmpty || !statusNote.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    // Date Hero
                    TriGlassCard(accent: dayRaces.isEmpty ? TriTheme.electricCyan : .yellow) {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(dayTemporalBadge)
                                    .font(.caption2.bold())
                                    .tracking(1.1)
                                    .foregroundStyle(dayRaces.isEmpty ? TriTheme.electricCyan : .yellow)
                                Text(date.formatted(.dateTime.weekday(.wide).month(.abbreviated).day().year()))
                                    .font(.title3.bold())
                            }
                            Spacer()
                            VStack(alignment: .trailing, spacing: 6) {
                                Button {
                                    showAddWorkoutSheet = true
                                } label: {
                                    Label("Workout", systemImage: "plus")
                                        .font(.caption.bold())
                                        .padding(.horizontal, 11)
                                        .padding(.vertical, 6)
                                        .background(TriTheme.electricCyan, in: Capsule())
                                        .foregroundStyle(.black)
                                }
                                .buttonStyle(.plain)

                                Button {
                                    showAddRaceSheet = true
                                } label: {
                                    Label("Race", systemImage: "flag.checkered")
                                        .font(.caption2.bold())
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                        .background(Color.yellow.opacity(0.22), in: Capsule())
                                        .foregroundStyle(.yellow)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    // Outdoor Weather Card (Daily summary + Hour-by-Hour scrollable strip)
                    if let weather = dayWeather {
                        let units = store.settings.unitSystem
                        let currentHour = Calendar.current.component(.hour, from: Date())
                        let isTodayDay = (dayKey == todayKey)

                        TriGlassCard(accent: TriTheme.electricCyan) {
                            VStack(alignment: .leading, spacing: 12) {
                                HStack(spacing: 12) {
                                    Image(systemName: weather.conditionSymbol)
                                        .font(.title2)
                                        .symbolRenderingMode(.multicolor)
                                        .frame(width: 40, height: 40)
                                        .background(TriTheme.electricCyan.opacity(0.14), in: RoundedRectangle(cornerRadius: 11, style: .continuous))

                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(weather.sourceLabel.uppercased())
                                            .font(.system(size: 9, weight: .bold))
                                            .tracking(0.8)
                                            .foregroundStyle(TriTheme.electricCyan)
                                        HStack(spacing: 6) {
                                            Text(weather.conditionText)
                                                .font(.subheadline.bold())
                                                .foregroundStyle(.white)
                                            if let range = weather.formattedHighLow(unitSystem: units) {
                                                Text("• \(range)")
                                                    .font(.caption.bold().monospacedDigit())
                                                    .foregroundStyle(.white.opacity(0.9))
                                            }
                                        }
                                        HStack(spacing: 10) {
                                            if let rain = weather.precipitationChancePercent {
                                                Label("\(rain)% rain", systemImage: "drop.fill")
                                            }
                                            if let wind = weather.formattedWind(unitSystem: units) {
                                                Label(wind, systemImage: "wind")
                                            }
                                        }
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                    }
                                    Spacer(minLength: 0)
                                }

                                if !dayHourlyWeather.isEmpty {
                                    Divider().overlay(Color.white.opacity(0.10))

                                    VStack(alignment: .leading, spacing: 8) {
                                        Text("HOUR-BY-HOUR")
                                            .font(.system(size: 9, weight: .bold))
                                            .tracking(0.9)
                                            .foregroundStyle(.secondary)

                                        ScrollViewReader { proxy in
                                            ScrollView(.horizontal, showsIndicators: false) {
                                                HStack(spacing: 8) {
                                                    ForEach(dayHourlyWeather) { point in
                                                        let isNow = isTodayDay && point.hour == currentHour
                                                        VStack(spacing: 5) {
                                                            Text(isNow ? "Now" : point.shortHourLabel)
                                                                .font(.system(size: 10, weight: isNow ? .black : .semibold, design: .rounded))
                                                                .foregroundStyle(isNow ? TriTheme.electricCyan : .secondary)

                                                            Image(systemName: point.conditionSymbol)
                                                                .symbolRenderingMode(.multicolor)
                                                                .font(.system(size: 15))
                                                                .frame(height: 18)

                                                            Text(point.formattedCompactTemperature(unitSystem: units))
                                                                .font(.system(size: 13, weight: .bold, design: .rounded).monospacedDigit())
                                                                .foregroundStyle(.white)

                                                            if let rain = point.precipitationChancePercent, rain >= 10 {
                                                                Text("\(rain)%")
                                                                    .font(.system(size: 9, weight: .bold, design: .rounded).monospacedDigit())
                                                                    .foregroundStyle(TriTheme.electricCyan)
                                                            } else {
                                                                Text(" ")
                                                                    .font(.system(size: 9))
                                                            }

                                                            if let wind = point.formattedCompactWind(unitSystem: units) {
                                                                Text(wind)
                                                                    .font(.system(size: 8.5, weight: .medium, design: .rounded))
                                                                    .foregroundStyle(.secondary)
                                                                    .lineLimit(1)
                                                            }
                                                        }
                                                        .frame(width: 50)
                                                        .padding(.vertical, 8)
                                                        .padding(.horizontal, 4)
                                                        .background(
                                                            isNow ? TriTheme.electricCyan.opacity(0.16) : Color.white.opacity(0.05),
                                                            in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                        )
                                                        .overlay(
                                                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                                .stroke(
                                                                    isNow ? TriTheme.electricCyan.opacity(0.65) : Color.white.opacity(0.08),
                                                                    lineWidth: isNow ? 1.2 : 0.6
                                                                )
                                                        )
                                                        .id(point.hour)
                                                    }
                                                }
                                            }
                                            .onAppear {
                                                let anchorHour = isTodayDay ? max(0, currentHour - 1) : 7
                                                proxy.scrollTo(anchorHour, anchor: .leading)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Scheduled Races on this date
                    if !dayRaces.isEmpty {
                        ForEach(dayRaces) { race in
                            let days = race.daysUntil()
                            let countdownLabel: String = {
                                if days < 0 { return "Completed" }
                                if days == 0 { return "Race Day!" }
                                return "\(race.formattedCompactCountdown(format: store.settings.raceCountdownFormat)) away"
                            }()
                            TriGlassCard(accent: .yellow) {
                                VStack(alignment: .leading, spacing: 8) {
                                    HStack {
                                        Label("PRIORITY \(race.priority) RACE • \(race.category.shortLabel.uppercased())", systemImage: race.category.systemImage)
                                            .font(.caption2.bold())
                                            .foregroundStyle(.yellow)
                                        Spacer()
                                        Text(countdownLabel)
                                            .font(.caption2.bold().monospacedDigit())
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 3)
                                            .background(Color.yellow.opacity(0.18), in: Capsule())
                                            .foregroundStyle(.yellow)
                                            .fixedSize(horizontal: true, vertical: false)
                                    }
                                    Text(race.name)
                                        .font(.headline.bold())
                                    if !race.location.isEmpty || !race.goalTime.isEmpty {
                                        Text([race.location.isEmpty ? nil : race.location, race.goalTime.isEmpty ? nil : "Goal: \(race.goalTime)"].compactMap { $0 }.joined(separator: " • "))
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    if !race.notes.isEmpty {
                                        Text(race.notes)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    HStack(spacing: 10) {
                                        Button {
                                            selectedRaceForPlanner = race
                                        } label: {
                                            Label("Edit Race", systemImage: "pencil")
                                                .font(.caption.bold())
                                                .padding(.horizontal, 12)
                                                .padding(.vertical, 6)
                                                .background(Color.yellow, in: Capsule())
                                                .foregroundStyle(.black)
                                        }
                                        .buttonStyle(.plain)

                                        Spacer()

                                        Button(role: .destructive) {
                                            store.deleteScheduledRace(id: race.id)
                                        } label: {
                                            Label("Remove Race", systemImage: "trash")
                                                .font(.caption)
                                                .foregroundStyle(.red.opacity(0.85))
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                        }
                    }

                    // Missed / Off Day Multi-Reason Picker + Always-Available Reasoning Field
                    TriGlassCard(accent: selectedReasons.first.map { colorFromHex($0.badgeHexColor) }) {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                Label(
                                    dayKey > todayKey ? "Plan Off / Missed Day" : "Mark Day as Missed / Off",
                                    systemImage: "calendar.badge.exclamationmark"
                                )
                                .font(.subheadline.bold())
                                Spacer()
                                if hasAnyDayStatus {
                                    Button("Clear") {
                                        selectedReasons = []
                                        statusNote = ""
                                        store.setDayStatus(for: dayKey, reasons: [], note: "")
                                    }
                                    .font(.caption.bold())
                                    .foregroundStyle(.secondary)
                                }
                            }

                            Text(selectedReasons.isEmpty
                                 ? "Select all that apply (you can pick multiple reasons) and/or add your own reasoning below."
                                 : "Selected: \(selectedReasons.map(\.shortLabel).joined(separator: " • "))")
                                .font(.caption2)
                                .foregroundStyle(selectedReasons.isEmpty ? Color.secondary : TriTheme.electricCyan)

                            let cols = [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)]
                            LazyVGrid(columns: cols, spacing: 8) {
                                ForEach(MissedDayReason.allCases) { reason in
                                    let isSelected = selectedReasons.contains(reason)
                                    let tint = colorFromHex(reason.badgeHexColor)
                                    Button {
                                        withAnimation(.spring(response: 0.22)) {
                                            if let idx = selectedReasons.firstIndex(of: reason) {
                                                selectedReasons.remove(at: idx)
                                            } else {
                                                selectedReasons.append(reason)
                                            }
                                            store.setDayStatus(for: dayKey, reasons: selectedReasons, note: statusNote)
                                        }
                                    } label: {
                                        HStack(spacing: 6) {
                                            Image(systemName: isSelected ? "checkmark.circle.fill" : reason.systemImage)
                                                .font(.caption)
                                                .foregroundStyle(isSelected ? .black : tint)
                                            Text(reason.displayName)
                                                .font(.caption2.bold())
                                                .lineLimit(2)
                                                .minimumScaleFactor(0.85)
                                                .multilineTextAlignment(.leading)
                                                .foregroundStyle(isSelected ? .black : .white)
                                            Spacer(minLength: 0)
                                        }
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 9)
                                        .background(
                                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                .fill(isSelected ? tint : Color.white.opacity(0.06))
                                        )
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                .stroke(isSelected ? tint : Color.white.opacity(0.10), lineWidth: 1)
                                        )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }

                            VStack(alignment: .leading, spacing: 6) {
                                Text("REASONING / NOTES")
                                    .font(.system(size: 10, weight: .bold))
                                    .tracking(0.8)
                                    .foregroundStyle(.secondary)
                                TextField("Add your reasoning (e.g., head cold + traveling for work, sore knee, low sleep)", text: $statusNote, axis: .vertical)
                                    .lineLimit(2...4)
                                    .textFieldStyle(.roundedBorder)
                                    .onChange(of: statusNote) { _, newValue in
                                        store.setDayStatus(for: dayKey, reasons: selectedReasons, note: newValue)
                                    }
                                Text("Saved to calendar & automatically included when you copy your External AI prompt.")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }

                    // Scheduled Workouts for this day
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("SCHEDULED WORKOUTS")
                                .font(.caption.bold())
                                .tracking(1.1)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Button {
                                dismiss()
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                                    onOpenAISchedule()
                                }
                            } label: {
                                Label("Import from AI", systemImage: "sparkles")
                                    .font(.caption.bold())
                                    .foregroundStyle(TriTheme.electricCyan)
                            }
                            .buttonStyle(.plain)
                        }

                        if dayScheduledWorkouts.isEmpty {
                            TriGlassCard {
                                HStack {
                                    Text("No workouts scheduled for this date.")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    Spacer()
                                    Button("+ Add") { showAddWorkoutSheet = true }
                                        .font(.caption.bold())
                                        .foregroundStyle(TriTheme.electricCyan)
                                }
                            }
                        } else {
                            ForEach(dayScheduledWorkouts) { workout in
                                scheduledWorkoutCard(workout)
                            }
                        }
                    }

                    // Completed Sessions on this day
                    if !completedSessions.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("COMPLETED ACTIVITIES")
                                .font(.caption.bold())
                                .tracking(1.1)
                                .foregroundStyle(.secondary)

                            ForEach(completedSessions) { session in
                                let accent = TriTheme.color(for: session.discipline)
                                Button {
                                    dismiss()
                                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                                        onSelectCompletedSession(session)
                                    }
                                } label: {
                                    TriGlassCard {
                                        HStack(spacing: 12) {
                                            Image(systemName: session.discipline.systemImage)
                                                .font(.headline)
                                                .foregroundStyle(accent)
                                                .frame(width: 36, height: 36)
                                                .background(accent.opacity(0.18), in: RoundedRectangle(cornerRadius: 10))
                                            VStack(alignment: .leading, spacing: 3) {
                                                Text(session.title)
                                                    .font(.subheadline.bold())
                                                    .foregroundStyle(.white)
                                                Text("\(Int((session.durationSeconds / 60).rounded())) min • \(session.source)")
                                                    .font(.caption)
                                                    .foregroundStyle(.secondary)
                                            }
                                            Spacer()
                                            Image(systemName: "chevron.right")
                                                .font(.caption2)
                                                .foregroundStyle(.tertiary)
                                        }
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .padding(16)
            }
            .background(TriTheme.heroBackground)
            .preferredColorScheme(.dark)
            .navigationTitle("Day Planner")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            .workoutPreview(
                previewWorkoutPlan ?? WorkoutPlan(.custom(CustomWorkout(activity: .running, location: .outdoor, blocks: []))),
                isPresented: $showWorkoutPreview
            )
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .bold()
                }
            }
            .onAppear {
                if let existing = store.calendarDayStatuses[dayKey] {
                    selectedReasons = existing.reasons
                    statusNote = existing.note
                }
            }
            .task(id: dayKey) {
                async let daily = WorkoutWeatherService.shared.weatherForDayKey(dayKey)
                async let hourly = WorkoutWeatherService.shared.hourlyWeatherForDayKey(dayKey)
                dayWeather = await daily
                dayHourlyWeather = await hourly
            }
            .sheet(isPresented: $showAddWorkoutSheet) {
                ScheduleWorkoutSheet(initialDate: date)
                    .environmentObject(store)
                    #if os(macOS)
                    .frame(minWidth: 440, minHeight: 500)
                    #endif
            }
            .sheet(isPresented: $showAddRaceSheet) {
                ScheduleRaceSheet(initialDate: date)
                    .environmentObject(store)
                    #if os(macOS)
                    .frame(minWidth: 440, minHeight: 520)
                    #endif
            }
            .sheet(item: $selectedRaceForPlanner) { race in
                RacePlannerSheet(race: race)
                    .environmentObject(store)
                    #if os(macOS)
                    .frame(minWidth: 480, minHeight: 620)
                    #endif
            }
        }
    }

    private func scheduledWorkoutCard(_ workout: ScheduledWorkout) -> some View {
        let accent = TriTheme.color(for: workout.discipline)
        let units = store.settings.unitSystem

        return TriGlassCard(accent: workout.isCompleted ? TriTheme.runEmerald : accent) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    Button {
                        store.toggleScheduledWorkoutCompleted(id: workout.id)
                    } label: {
                        Image(systemName: workout.isCompleted ? "checkmark.circle.fill" : "circle")
                            .font(.title3)
                            .foregroundStyle(workout.isCompleted ? TriTheme.runEmerald : accent)
                    }
                    .buttonStyle(.plain)

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(workout.title)
                                .font(.subheadline.bold())
                                .strikethrough(workout.isCompleted)
                            Spacer()
                            Text(workout.sourceAI)
                                .font(.system(size: 10, weight: .bold))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(Color.white.opacity(0.10), in: Capsule())
                                .foregroundStyle(.secondary)
                        }
                        HStack(spacing: 8) {
                            Text(workout.discipline.displayName)
                                .foregroundStyle(accent)
                            Text("• \(workout.plannedDurationMinutes) min")
                            if let w = workout.targetPowerWatts {
                                Text("• \(w)W ERG")
                                    .foregroundStyle(TriTheme.electricCyan)
                            }
                            if let dist = workout.plannedDistanceMeters, dist >= 50 {
                                if workout.discipline == .swimming {
                                    Text("• \(units == .imperial ? "\(Int((dist * 1.09361).rounded())) yd" : "\(Int(dist.rounded())) m")")
                                } else {
                                    Text(String(format: "• %.1f %@", units.formatDistance(meters: dist), units.distanceSymbol))
                                }
                            }
                            if !workout.targetIntensityLabel.isEmpty {
                                Text("• \(workout.targetIntensityLabel)")
                            }
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    }
                }

                if let intervalsText = workout.intervalSummary(unitSystem: units) {
                    HStack(spacing: 6) {
                        Image(systemName: "list.bullet.indent")
                            .font(.caption2)
                            .foregroundStyle(accent)
                        Text(intervalsText)
                            .font(.caption2.bold())
                            .foregroundStyle(.white.opacity(0.9))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
                }

                if !workout.notes.isEmpty {
                    Text(workout.notes)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                HStack(spacing: 8) {
                    if workout.discipline == .cycling {
                        Button {
                            dismiss()
                            store.launchScheduledCyclingWorkout(workout)
                        } label: {
                            Label("Load on KICKR", systemImage: "bolt.fill")
                                .font(.caption.bold())
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(TriTheme.electricCyan, in: Capsule())
                                .foregroundStyle(.black)
                        }
                        .buttonStyle(.plain)
                    } else if workout.supportsAppleFitnessWatchSync {
                        Button {
                            Task { await store.syncScheduledWorkoutToAppleFitness(workout) }
                        } label: {
                            Label(
                                workout.isSyncedToAppleFitness ? "On Apple Watch" : "Send to Watch",
                                systemImage: workout.isSyncedToAppleFitness ? "checkmark.circle.fill" : "applewatch.and.arrow.forward"
                            )
                            .font(.caption.bold())
                            .padding(.horizontal, 11)
                            .padding(.vertical, 6)
                            .background(
                                workout.isSyncedToAppleFitness ? TriTheme.runEmerald.opacity(0.22) : accent,
                                in: Capsule()
                            )
                            .foregroundStyle(workout.isSyncedToAppleFitness ? TriTheme.runEmerald : .black)
                        }
                        .buttonStyle(.plain)

                        #if os(iOS)
                        Button {
                            if let plan = store.appleFitnessSync.buildWorkoutPlan(for: workout, unitSystem: units) {
                                previewWorkoutPlan = plan
                                showWorkoutPreview = true
                            }
                        } label: {
                            Label("Preview", systemImage: "applewatch")
                                .font(.caption.bold())
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(Color.white.opacity(0.10), in: Capsule())
                                .foregroundStyle(.white)
                        }
                        .buttonStyle(.plain)
                        #endif
                    }

                    Spacer()

                    Button(role: .destructive) {
                        store.deleteScheduledWorkout(id: workout.id)
                    } label: {
                        Label("Remove", systemImage: "trash")
                            .font(.caption)
                            .foregroundStyle(.red.opacity(0.85))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

/// Manual future workout scheduling form (with KICKR ERG targets for Cycling & Apple Watch WorkoutKit sync for Running/Swimming).
public struct ScheduleWorkoutSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: TriFlowStore

    @State private var selectedDate: Date
    @State private var discipline: TrainingDiscipline = .cycling
    @State private var title: String = ""
    @State private var durationMinutes: Int = 45
    @State private var targetWatts: Int = 180
    @State private var includeTargetWatts: Bool = true
    @State private var isIndoorRunOrSwim: Bool = false
    @State private var includeDistance: Bool = false
    @State private var distanceInput: Double = 4.0
    @State private var syncToAppleWatch: Bool = true
    @State private var intensityLabel: String = "Z2 Endurance"
    @State private var notes: String = ""

    public init(initialDate: Date = Date()) {
        self._selectedDate = State(initialValue: initialDate)
    }

    private var units: UnitSystem { store.settings.unitSystem }

    public var body: some View {
        NavigationStack {
            Form {
                Section("When & Discipline") {
                    DatePicker("Date", selection: $selectedDate, displayedComponents: .date)
                    Picker("Discipline", selection: $discipline) {
                        ForEach(TrainingDiscipline.allCases) { d in
                            Label(d.displayName, systemImage: d.systemImage).tag(d)
                        }
                    }
                    .onChange(of: discipline) { _, newDisc in
                        if newDisc == .swimming {
                            isIndoorRunOrSwim = true
                            includeDistance = true
                            distanceInput = 1500
                        } else if newDisc == .running {
                            isIndoorRunOrSwim = false
                            distanceInput = 4.0
                        }
                    }
                }

                Section("Workout Plan") {
                    TextField("Workout Title (e.g., Sweet Spot 2×15m)", text: $title)
                    Stepper("Duration: \(durationMinutes) min", value: $durationMinutes, in: 10...300, step: 5)
                    TextField("Target Intensity (e.g., Z2 Easy, Tempo)", text: $intensityLabel)

                    if discipline == .cycling {
                        Toggle("Set KICKR ERG Target Watts", isOn: $includeTargetWatts)
                        if includeTargetWatts {
                            Stepper("ERG Target: \(targetWatts) W", value: $targetWatts, in: 60...500, step: 5)
                        }
                    } else if discipline == .running || discipline == .swimming {
                        Picker("Location", selection: $isIndoorRunOrSwim) {
                            if discipline == .swimming {
                                Text("Pool Swim (Indoor)").tag(true)
                                Text("Open Water (Outdoor)").tag(false)
                            } else {
                                Text("Outdoor Run").tag(false)
                                Text("Treadmill (Indoor)").tag(true)
                            }
                        }
                        Toggle("Set Target Distance", isOn: $includeDistance)
                        if includeDistance {
                            if discipline == .swimming {
                                Stepper(
                                    "Distance: \(Int(distanceInput)) \(units == .imperial ? "yd" : "m")",
                                    value: $distanceInput,
                                    in: 200...6000,
                                    step: 100
                                )
                            } else {
                                Stepper(
                                    String(format: "Distance: %.1f %@", distanceInput, units.distanceSymbol),
                                    value: $distanceInput,
                                    in: 0.5...30,
                                    step: 0.5
                                )
                            }
                        }
                        #if os(iOS)
                        Toggle("Send to Apple Watch Workout App", isOn: $syncToAppleWatch)
                        #endif
                    }

                    TextField("Notes / intervals / cues", text: $notes, axis: .vertical)
                        .lineLimit(2...4)
                }
            }
            .navigationTitle("Schedule Workout")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .onAppear {
                targetWatts = max(80, Int(Double(store.settings.ftpWatts) * 0.85))
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        let distMeters: Double? = {
                            guard includeDistance, distanceInput > 0 else { return nil }
                            if discipline == .swimming {
                                return units == .imperial ? distanceInput * 0.9144 : distanceInput
                            } else if discipline == .running {
                                return units == .imperial ? distanceInput * 1609.344 : distanceInput * 1000.0
                            }
                            return nil
                        }()
                        let workout = ScheduledWorkout(
                            dayKey: CalendarDayKey.key(for: selectedDate),
                            discipline: discipline,
                            title: title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                ? "\(discipline.displayName) Session"
                                : title.trimmingCharacters(in: .whitespacesAndNewlines),
                            plannedDurationMinutes: durationMinutes,
                            targetPowerWatts: (discipline == .cycling && includeTargetWatts) ? targetWatts : nil,
                            targetIntensityLabel: intensityLabel.trimmingCharacters(in: .whitespacesAndNewlines),
                            notes: notes.trimmingCharacters(in: .whitespacesAndNewlines),
                            sourceAI: "Manual",
                            isIndoor: (discipline == .running || discipline == .swimming) ? isIndoorRunOrSwim : nil,
                            plannedDistanceMeters: distMeters
                        )
                        store.addScheduledWorkout(workout)
                        #if os(iOS)
                        if workout.supportsAppleFitnessWatchSync && syncToAppleWatch {
                            Task {
                                await store.syncScheduledWorkoutToAppleFitness(workout)
                            }
                        } else {
                            store.showToast("Scheduled \(workout.title)")
                        }
                        #else
                        store.showToast("Scheduled \(workout.title)")
                        #endif
                        dismiss()
                    }
                    .bold()
                }
            }
        }
    }
}

/// Form for scheduling an upcoming target race (e.g., April 25, 2027) on the calendar with countdown & AI prompt integration.
public struct ScheduleRaceSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: TriFlowStore

    @State private var raceDate: Date
    @State private var name: String = ""
    @State private var category: RaceCategory = .olympicTri
    @State private var priority: String = "A"
    @State private var location: String = ""
    @State private var goalTime: String = ""
    @State private var notes: String = ""

    public init(initialDate: Date? = nil) {
        let fallback = Calendar.current.date(byAdding: .month, value: 3, to: Date()) ?? Date()
        self._raceDate = State(initialValue: initialDate ?? fallback)
    }

    public var body: some View {
        NavigationStack {
            Form {
                Section("Race Event") {
                    TextField("Race Name (e.g., Spring Olympic Triathlon)", text: $name)
                    DatePicker("Race Date", selection: $raceDate, displayedComponents: .date)
                    Picker("Distance / Category", selection: $category) {
                        ForEach(RaceCategory.allCases) { cat in
                            Text(cat.rawValue).tag(cat)
                        }
                    }
                    Picker("Priority", selection: $priority) {
                        Text("A Race (Peak Target)").tag("A")
                        Text("B Race (Tune-Up)").tag("B")
                        Text("C Race (Training)").tag("C")
                    }
                }

                Section("Goals & Details (Optional)") {
                    TextField("Location (e.g., New York, NY)", text: $location)
                    TextField("Goal Time (e.g., Sub 2:00:00)", text: $goalTime)
                    if let pace = category.targetPaceLabel(goalTime: goalTime, unitSystem: store.settings.unitSystem) {
                        HStack(spacing: 6) {
                            Image(systemName: "speedometer")
                                .foregroundStyle(.yellow)
                            Text("Target Pace: \(pace)")
                                .font(.caption.bold().monospacedDigit())
                                .foregroundStyle(.yellow)
                        }
                    }
                    TextField("Course notes, taper reminders, nutrition plan", text: $notes, axis: .vertical)
                        .lineLimit(2...4)
                }
            }
            .preferredColorScheme(.dark)
            .navigationTitle("Schedule Race")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save Race") {
                        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
                        let race = ScheduledRace(
                            dayKey: CalendarDayKey.key(for: raceDate),
                            name: trimmedName.isEmpty ? category.rawValue : trimmedName,
                            category: category,
                            priority: priority,
                            location: location.trimmingCharacters(in: .whitespacesAndNewlines),
                            goalTime: goalTime.trimmingCharacters(in: .whitespacesAndNewlines),
                            notes: notes.trimmingCharacters(in: .whitespacesAndNewlines)
                        )
                        store.addScheduledRace(race)
                        store.showToast("Scheduled \(race.name) (\(race.daysUntil()) days away)")
                        dismiss()
                    }
                    .bold()
                }
            }
        }
    }
}

/// Dedicated Race Planner opened whenever an athlete taps any scheduled race:
/// - Gold countdown hero with days/weeks remaining, current training phase, and auto-calculated target pace
/// - Full inline editing of race name, date, distance/category (5K, 10K, Half Marathon, Marathon, Triathlon, etc.), priority, location, goal time & notes
/// - Interactive Race Prep Checklist with custom item creation
/// - Quick actions to add another race or delete this race
public struct RacePlannerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: TriFlowStore

    private let originalRace: ScheduledRace

    @State private var name: String
    @State private var raceDate: Date
    @State private var category: RaceCategory
    @State private var priority: String
    @State private var location: String
    @State private var goalTime: String
    @State private var notes: String
    @State private var checklist: [RaceChecklistItem]
    @State private var newChecklistItem: String = ""
    @State private var showAddAnotherRace: Bool = false
    @State private var showDeleteConfirm: Bool = false

    public init(race: ScheduledRace) {
        self.originalRace = race
        self._name = State(initialValue: race.name)
        self._raceDate = State(initialValue: race.date)
        self._category = State(initialValue: race.category)
        self._priority = State(initialValue: race.priority)
        self._location = State(initialValue: race.location)
        self._goalTime = State(initialValue: race.goalTime)
        self._notes = State(initialValue: race.notes)
        self._checklist = State(initialValue: race.effectiveChecklist)
    }

    private var draftRace: ScheduledRace {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return ScheduledRace(
            id: originalRace.id,
            dayKey: CalendarDayKey.key(for: raceDate),
            name: trimmedName.isEmpty ? category.rawValue : trimmedName,
            category: category,
            priority: priority,
            location: location.trimmingCharacters(in: .whitespacesAndNewlines),
            goalTime: goalTime.trimmingCharacters(in: .whitespacesAndNewlines),
            notes: notes.trimmingCharacters(in: .whitespacesAndNewlines),
            checklist: checklist
        )
    }

    private var daysRemaining: Int {
        draftRace.daysUntil()
    }

    private var completedChecklistCount: Int {
        checklist.filter(\.isDone).count
    }

    private var computedTargetPace: String? {
        category.targetPaceLabel(goalTime: goalTime, unitSystem: store.settings.unitSystem)
    }

    public var body: some View {
        NavigationStack {
            Form {
                // Hero Countdown & Phase Card
                Section {
                    raceHeroCard
                        .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))
                        .listRowBackground(Color.clear)
                }

                // Editable Race Details
                Section("Race Details") {
                    TextField("Race Name", text: $name)
                    DatePicker("Race Date", selection: $raceDate, displayedComponents: .date)
                    Picker("Race Type", selection: $category) {
                        ForEach(RaceCategory.allCases) { cat in
                            Text(cat.rawValue).tag(cat)
                        }
                    }
                    Picker("Priority", selection: $priority) {
                        Text("A Race (Peak Target)").tag("A")
                        Text("B Race (Tune-Up)").tag("B")
                        Text("C Race (Training)").tag("C")
                    }
                    TextField("Location (e.g., Brooklyn, NY)", text: $location)
                    TextField("Goal Time (e.g., Sub 2:00:00)", text: $goalTime)

                    if let pace = computedTargetPace {
                        HStack(spacing: 8) {
                            Image(systemName: "speedometer")
                                .foregroundStyle(.yellow)
                            Text("Target Pace")
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text(pace)
                                .font(.subheadline.bold().monospacedDigit())
                                .foregroundStyle(.yellow)
                        }
                    }
                }

                // Strategy, Pacing & Nutrition Notes
                Section("Strategy, Pacing & Nutrition") {
                    TextField(
                        "Course profile, pacing splits, taper reminders, race-day fuel...",
                        text: $notes,
                        axis: .vertical
                    )
                    .lineLimit(3...6)
                }

                // Interactive Race Prep Checklist
                Section {
                    ForEach($checklist) { $item in
                        HStack(spacing: 12) {
                            Button {
                                withAnimation(.spring(response: 0.22)) {
                                    item.isDone.toggle()
                                }
                            } label: {
                                Image(systemName: item.isDone ? "checkmark.circle.fill" : "circle")
                                    .font(.title3)
                                    .foregroundStyle(item.isDone ? TriTheme.runEmerald : .secondary)
                            }
                            .buttonStyle(.plain)

                            Text(item.title)
                                .font(.subheadline)
                                .strikethrough(item.isDone)
                                .foregroundStyle(item.isDone ? .secondary : .primary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                                .onTapGesture {
                                    withAnimation(.spring(response: 0.22)) {
                                        item.isDone.toggle()
                                    }
                                }

                            Button {
                                withAnimation(.easeInOut(duration: 0.2)) {
                                    checklist.removeAll { $0.id == item.id }
                                }
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.caption)
                                    .foregroundStyle(.secondary.opacity(0.6))
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    HStack(spacing: 10) {
                        TextField("Add prep item...", text: $newChecklistItem)
                            .onSubmit { addChecklistItem() }
                        Button {
                            addChecklistItem()
                        } label: {
                            Image(systemName: "plus.circle.fill")
                                .font(.title3)
                                .foregroundStyle(.yellow)
                        }
                        .buttonStyle(.plain)
                        .disabled(newChecklistItem.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                } header: {
                    HStack {
                        Text("Race Prep Checklist")
                        Spacer()
                        Text("\(completedChecklistCount)/\(checklist.count)")
                            .font(.caption.bold().monospacedDigit())
                            .foregroundStyle(completedChecklistCount == checklist.count && !checklist.isEmpty ? TriTheme.runEmerald : .yellow)
                    }
                }

                // Manage Race Actions
                Section("Manage") {
                    Button {
                        showAddAnotherRace = true
                    } label: {
                        Label("Add Another Race", systemImage: "flag.checkered.2.crossed")
                            .foregroundStyle(TriTheme.electricCyan)
                    }

                    Button(role: .destructive) {
                        showDeleteConfirm = true
                    } label: {
                        Label("Delete Race", systemImage: "trash")
                    }
                }
            }
            .preferredColorScheme(.dark)
            .navigationTitle("Race Planner")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let updated = draftRace
                        store.updateScheduledRace(updated)
                        store.showToast("Updated \(updated.name)")
                        dismiss()
                    }
                    .bold()
                    .foregroundStyle(.yellow)
                }
            }
            .sheet(isPresented: $showAddAnotherRace) {
                ScheduleRaceSheet()
                    .environmentObject(store)
                    #if os(macOS)
                    .frame(minWidth: 440, minHeight: 520)
                    #endif
            }
            .confirmationDialog(
                "Delete \(draftRace.name)?",
                isPresented: $showDeleteConfirm,
                titleVisibility: .visible
            ) {
                Button("Delete Race", role: .destructive) {
                    store.deleteScheduledRace(id: originalRace.id)
                    store.showToast("Removed \(draftRace.name)")
                    dismiss()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This removes the race from your training calendar and countdown.")
            }
        }
    }

    private var raceHeroCard: some View {
        let days = daysRemaining
        let weeks = max(0, days / 7)
        let phase = draftRace.trainingPhaseLabel()
        let countdown = draftRace.formattedExpandedCountdown(format: store.settings.raceCountdownFormat)
        let heroValue: String = {
            if days < 0 { return "DONE" }
            if days == 0 { return "TODAY" }
            return countdown.primary
        }()
        let heroSubtitle: String = {
            if days < 0 { return "COMPLETED" }
            if days == 0 { return "RACE DAY!" }
            if store.settings.raceCountdownFormat == .monthsAndDays {
                return "\(days) DAYS • \(weeks) WKS"
            }
            return "DAYS • \(weeks) WKS"
        }()

        return TriGlassCard(accent: .yellow) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Label(
                        "PRIORITY \(priority) • \(category.shortLabel.uppercased())",
                        systemImage: category.systemImage
                    )
                    .font(.caption2.bold())
                    .tracking(0.8)
                    .foregroundStyle(.yellow)
                    .lineLimit(1)

                    Spacer(minLength: 6)

                    Text(phase.uppercased())
                        .font(.system(size: 10, weight: .bold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color.yellow.opacity(0.18), in: Capsule())
                        .foregroundStyle(.yellow)
                        .fixedSize(horizontal: true, vertical: false)
                }

                Text(draftRace.name)
                    .font(.title3.bold())
                    .foregroundStyle(.white)

                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(heroValue)
                            .font(.system(size: store.settings.raceCountdownFormat == .monthsAndDays && days > 0 ? 26 : 30, weight: .heavy, design: .rounded).monospacedDigit())
                            .foregroundStyle(.yellow)
                        Text(heroSubtitle)
                            .font(.system(size: 10, weight: .bold))
                            .tracking(0.8)
                            .foregroundStyle(.secondary)
                    }
                    .fixedSize(horizontal: true, vertical: false)

                    Spacer()

                    VStack(alignment: .trailing, spacing: 4) {
                        Text(raceDate.formatted(.dateTime.month(.abbreviated).day().year()))
                            .font(.caption.bold())
                            .foregroundStyle(.white)
                        if !draftRace.location.isEmpty {
                            Text(draftRace.location)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        if let pace = computedTargetPace {
                            Text("Target: \(pace)")
                                .font(.caption2.bold().monospacedDigit())
                                .padding(.horizontal, 8)
                                .padding(.vertical, 2)
                                .background(TriTheme.runEmerald.opacity(0.18), in: Capsule())
                                .foregroundStyle(TriTheme.runEmerald)
                        } else if !draftRace.goalTime.isEmpty {
                            Text("Goal: \(draftRace.goalTime)")
                                .font(.caption2.bold())
                                .foregroundStyle(TriTheme.electricCyan)
                        }
                    }
                }
            }
        }
    }

    private func addChecklistItem() {
        let trimmed = newChecklistItem.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        withAnimation(.spring(response: 0.25)) {
            checklist.append(RaceChecklistItem(title: trimmed, isDone: false))
        }
        newChecklistItem = ""
    }
}

/// Bridge allowing the athlete to plan workouts with ANY external AI of choice (Claude, ChatGPT, Gemini, etc.):
/// 1. Copy a pre-filled prompt with FTP, weekly split, upcoming races, and Vacation/Sick/Rest days.
/// 2. Paste the AI's JSON response (or import a .json file) to preview & add directly to the calendar.
public struct ExternalAIScheduleSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: TriFlowStore

    @State private var horizonDays: Int = 14
    @State private var goalNote: String = ""
    @State private var pastedJSON: String = ""
    @State private var parsedPreview: AIScheduleImportResult? = nil
    @State private var parseError: String? = nil
    @State private var copiedBanner: Bool = false
    @State private var showFileImporter: Bool = false
    @State private var autoSyncRunSwimToWatch: Bool = true
    @State private var isSyncingToWatch: Bool = false

    private var generatedPrompt: String {
        AIScheduleImporter.buildExternalAIPrompt(
            settings: store.settings,
            startDate: Date(),
            horizonDays: horizonDays,
            existingStatuses: Array(store.calendarDayStatuses.values),
            upcomingRaces: store.scheduledRaces,
            goalNote: goalNote
        )
    }

    private var unsyncedUpcomingRunSwim: [ScheduledWorkout] {
        let todayKey = CalendarDayKey.key(for: Date())
        return store.scheduledWorkouts.filter {
            $0.dayKey >= todayKey && !$0.isCompleted && $0.supportsAppleFitnessWatchSync && !$0.isSyncedToAppleFitness
        }
    }

    public var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    #if os(iOS)
                    if !unsyncedUpcomingRunSwim.isEmpty {
                        TriGlassCard(accent: TriTheme.runEmerald) {
                            HStack(spacing: 12) {
                                Image(systemName: "applewatch.and.arrow.forward")
                                    .font(.title3.bold())
                                    .foregroundStyle(.black)
                                    .frame(width: 40, height: 40)
                                    .background(TriTheme.runEmerald, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Apple Fitness / Watch Sync")
                                        .font(.subheadline.bold())
                                    Text("\(unsyncedUpcomingRunSwim.count) upcoming run/swim workout\(unsyncedUpcomingRunSwim.count == 1 ? "" : "s") ready to send to your Apple Watch Workout app.")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer(minLength: 4)
                                Button {
                                    isSyncingToWatch = true
                                    Task {
                                        defer { isSyncingToWatch = false }
                                        await store.syncRunAndSwimWorkoutsToAppleFitness(unsyncedUpcomingRunSwim)
                                    }
                                } label: {
                                    if isSyncingToWatch {
                                        ProgressView().tint(.black)
                                    } else {
                                        Text("Sync All")
                                            .font(.caption.bold())
                                    }
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .background(TriTheme.runEmerald, in: Capsule())
                                .foregroundStyle(.black)
                                .buttonStyle(.plain)
                                .disabled(isSyncingToWatch)
                            }
                        }
                    }
                    #endif

                    // Step 1: Copy personalized prompt for external AI
                    TriGlassCard(accent: TriTheme.electricCyan) {
                        VStack(alignment: .leading, spacing: 12) {
                            Label("1. Ask Your Favorite AI Coach", systemImage: "sparkles")
                                .font(.headline)
                                .foregroundStyle(TriTheme.electricCyan)

                            Text("Copies your FTP (\(store.settings.ftpWatts)W), weekly split, upcoming races, and marked off days into a ready-to-paste prompt for Claude, ChatGPT, or Gemini. Includes structured intervals for Apple Watch runs & pool swims.")
                                .font(.caption)
                                .foregroundStyle(.secondary)

                            Picker("Schedule Horizon", selection: $horizonDays) {
                                Text("7 Days").tag(7)
                                Text("14 Days").tag(14)
                                Text("28 Days").tag(28)
                            }
                            .pickerStyle(.segmented)

                            TextField("Optional goal (e.g. Olympic Tri prep, 5K speed block)", text: $goalNote)
                                .textFieldStyle(.roundedBorder)

                            Button {
                                copyToClipboard(generatedPrompt)
                                withAnimation { copiedBanner = true }
                                store.showToast("Copied AI Coach prompt to clipboard")
                            } label: {
                                Label(
                                    copiedBanner ? "Prompt Copied — Paste into Your AI!" : "Copy Prompt for Claude / ChatGPT / Gemini",
                                    systemImage: copiedBanner ? "checkmark.circle.fill" : "doc.on.doc.fill"
                                )
                                .font(.subheadline.bold())
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 11)
                                .background(copiedBanner ? TriTheme.runEmerald : TriTheme.electricCyan, in: RoundedRectangle(cornerRadius: 12))
                                .foregroundStyle(.black)
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    // Step 2: Paste or Import JSON response
                    TriGlassCard {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                Label("2. Paste AI Response", systemImage: "arrow.down.doc.fill")
                                    .font(.headline)
                                Spacer()
                                Button {
                                    if let clip = readFromClipboard(), !clip.isEmpty {
                                        pastedJSON = clip
                                        runParse()
                                    }
                                } label: {
                                    Label("Paste", systemImage: "doc.on.clipboard")
                                        .font(.caption.bold())
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                        .background(TriTheme.electricCyan.opacity(0.2), in: Capsule())
                                        .foregroundStyle(TriTheme.electricCyan)
                                }
                                .buttonStyle(.plain)

                                Button {
                                    showFileImporter = true
                                } label: {
                                    Image(systemName: "folder")
                                        .font(.caption.bold())
                                        .padding(6)
                                        .background(Color.white.opacity(0.1), in: Circle())
                                }
                                .buttonStyle(.plain)
                            }

                            TextEditor(text: $pastedJSON)
                                .font(.system(.caption, design: .monospaced))
                                .frame(minHeight: 120, maxHeight: 180)
                                .padding(6)
                                .background(Color.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 10))
                                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.white.opacity(0.12), lineWidth: 1))
                                .onChange(of: pastedJSON) { _, _ in
                                    if !pastedJSON.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                        runParse()
                                    } else {
                                        parsedPreview = nil
                                        parseError = nil
                                    }
                                }

                            if let parseError {
                                Text(parseError)
                                    .font(.caption)
                                    .foregroundStyle(.orange)
                            }

                            if let preview = parsedPreview {
                                let runSwimCount = preview.workouts.filter(\.supportsAppleFitnessWatchSync).count
                                VStack(alignment: .leading, spacing: 8) {
                                    Text("READY TO IMPORT (\(preview.workouts.count) WORKOUTS, \(preview.dayStatuses.count) OFF DAYS)")
                                        .font(.caption2.bold())
                                        .tracking(0.8)
                                        .foregroundStyle(TriTheme.runEmerald)

                                    ForEach(preview.workouts.prefix(6)) { w in
                                        HStack(spacing: 8) {
                                            Image(systemName: w.discipline.systemImage)
                                                .font(.caption)
                                                .foregroundStyle(TriTheme.color(for: w.discipline))
                                                .frame(width: 22)
                                            Text(w.dayKey)
                                                .font(.caption2.monospacedDigit())
                                                .foregroundStyle(.secondary)
                                            Text(w.title)
                                                .font(.caption.bold())
                                                .lineLimit(1)
                                            Spacer()
                                            if w.supportsAppleFitnessWatchSync {
                                                Image(systemName: "applewatch")
                                                    .font(.caption2)
                                                    .foregroundStyle(TriTheme.runEmerald)
                                            }
                                            Text("\(w.plannedDurationMinutes)m")
                                                .font(.caption2)
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                    if preview.workouts.count > 6 {
                                        Text("+ \(preview.workouts.count - 6) more workouts")
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }

                                    #if os(iOS)
                                    if runSwimCount > 0 {
                                        Toggle("Auto-send \(runSwimCount) Run/Swim workout\(runSwimCount == 1 ? "" : "s") to Apple Watch", isOn: $autoSyncRunSwimToWatch)
                                            .font(.caption.bold())
                                            .tint(TriTheme.runEmerald)
                                            .padding(.top, 2)
                                    }
                                    #endif

                                    Button {
                                        store.importAISchedule(preview)
                                        #if os(iOS)
                                        if autoSyncRunSwimToWatch && runSwimCount > 0 {
                                            let workoutsToSync = preview.workouts
                                            Task {
                                                await store.syncRunAndSwimWorkoutsToAppleFitness(workoutsToSync)
                                            }
                                        }
                                        #endif
                                        dismiss()
                                    } label: {
                                        Label("Add Schedule to Calendar", systemImage: "calendar.badge.plus")
                                            .font(.subheadline.bold())
                                            .frame(maxWidth: .infinity)
                                            .padding(.vertical, 12)
                                            .background(TriTheme.runEmerald, in: RoundedRectangle(cornerRadius: 12))
                                            .foregroundStyle(.black)
                                    }
                                    .buttonStyle(.plain)
                                    .padding(.top, 4)
                                }
                            }
                        }
                    }

                    // Direct MCP / REST API & Undo tip
                    TriGlassCard {
                        VStack(alignment: .leading, spacing: 4) {
                            Label("Direct MCP, REST API & 1-Tap Undo", systemImage: "point.3.connected.trianglepath.dotted")
                                .font(.caption.bold())
                                .foregroundStyle(.secondary)
                            Text("Enable TriFlow's built-in MCP & REST API server in Settings → AI Bridge so Claude, Cursor, or scripts can read your workouts and write plans directly — with 1-tap Undo in Settings.")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .padding(16)
            }
            .background(TriTheme.heroBackground)
            .preferredColorScheme(.dark)
            .navigationTitle("Import & Sync Plan")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .fileImporter(
                isPresented: $showFileImporter,
                allowedContentTypes: [.json, .plainText]
            ) { result in
                if case .success(let url) = result {
                    let accessed = url.startAccessingSecurityScopedResource()
                    defer { if accessed { url.stopAccessingSecurityScopedResource() } }
                    if let text = try? String(contentsOf: url, encoding: .utf8) {
                        pastedJSON = text
                        runParse()
                    }
                }
            }
        }
    }

    private func runParse() {
        do {
            parsedPreview = try AIScheduleImporter.parse(rawText: pastedJSON)
            parseError = nil
        } catch {
            parsedPreview = nil
            parseError = error.localizedDescription
        }
    }

    private func copyToClipboard(_ text: String) {
        #if os(iOS)
        UIPasteboard.general.string = text
        #elseif os(macOS)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        #endif
    }

    private func readFromClipboard() -> String? {
        #if os(iOS)
        return UIPasteboard.general.string
        #elseif os(macOS)
        return NSPasteboard.general.string(forType: .string)
        #else
        return nil
        #endif
    }
}

private func colorFromHex(_ hex: String) -> Color {
    var cleaned = hex.trimmingCharacters(in: .whitespacesAndNewlines)
    if cleaned.hasPrefix("#") { cleaned.removeFirst() }
    var rgb: UInt64 = 0
    Scanner(string: cleaned).scanHexInt64(&rgb)
    let r = Double((rgb >> 16) & 0xFF) / 255.0
    let g = Double((rgb >> 8) & 0xFF) / 255.0
    let b = Double(rgb & 0xFF) / 255.0
    return Color(red: r, green: g, blue: b)
}
