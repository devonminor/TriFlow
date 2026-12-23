import SwiftUI
import UniformTypeIdentifiers
import TriCore
#if os(iOS)
import UIKit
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
                            let days = race.daysUntil()
                            Button {
                                onSelectDayKey(race.dayKey)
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
                                        Text("\(max(0, days))")
                                            .font(.system(size: 16, weight: .heavy, design: .rounded))
                                            .monospacedDigit()
                                            .foregroundStyle(.yellow)
                                        Text(days == 1 ? "DAY" : "DAYS")
                                            .font(.system(size: 8, weight: .bold))
                                            .foregroundStyle(.secondary)
                                    }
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

                    // Scheduled Races on this date
                    if !dayRaces.isEmpty {
                        ForEach(dayRaces) { race in
                            let days = race.daysUntil()
                            TriGlassCard(accent: .yellow) {
                                VStack(alignment: .leading, spacing: 8) {
                                    HStack {
                                        Label("PRIORITY \(race.priority) RACE • \(race.category.shortLabel.uppercased())", systemImage: race.category.systemImage)
                                            .font(.caption2.bold())
                                            .foregroundStyle(.yellow)
                                        Spacer()
                                        Text(days >= 0 ? "\(days)d away" : "Completed")
                                            .font(.caption2.bold().monospacedDigit())
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 3)
                                            .background(Color.yellow.opacity(0.18), in: Capsule())
                                            .foregroundStyle(.yellow)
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
                                    HStack {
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
        }
    }

    private func scheduledWorkoutCard(_ workout: ScheduledWorkout) -> some View {
        let accent = TriTheme.color(for: workout.discipline)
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
                            if !workout.targetIntensityLabel.isEmpty {
                                Text("• \(workout.targetIntensityLabel)")
                            }
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    }
                }

                if !workout.notes.isEmpty {
                    Text(workout.notes)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                HStack(spacing: 10) {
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

/// Manual future workout scheduling form.
public struct ScheduleWorkoutSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: TriFlowStore

    @State private var selectedDate: Date
    @State private var discipline: TrainingDiscipline = .cycling
    @State private var title: String = ""
    @State private var durationMinutes: Int = 45
    @State private var targetWatts: Int = 180
    @State private var includeTargetWatts: Bool = true
    @State private var intensityLabel: String = "Z2 Endurance"
    @State private var notes: String = ""

    public init(initialDate: Date = Date()) {
        self._selectedDate = State(initialValue: initialDate)
    }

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
                            sourceAI: "Manual"
                        )
                        store.addScheduledWorkout(workout)
                        store.showToast("Scheduled \(workout.title)")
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
                    TextField("Goal Time (e.g., Sub 2:30:00)", text: $goalTime)
                    TextField("Course notes, taper reminders, nutrition plan", text: $notes, axis: .vertical)
                        .lineLimit(2...4)
                }
            }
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

    public var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    // Step 1: Copy personalized prompt for external AI
                    TriGlassCard(accent: TriTheme.electricCyan) {
                        VStack(alignment: .leading, spacing: 12) {
                            Label("1. Ask Your Favorite AI Coach", systemImage: "sparkles")
                                .font(.headline)
                                .foregroundStyle(TriTheme.electricCyan)

                            Text("Copies your FTP (\(store.settings.ftpWatts)W), weekly triathlon split, and any marked Vacation/Sick/Rest days into a ready-to-paste prompt for Claude, ChatGPT, or Gemini.")
                                .font(.caption)
                                .foregroundStyle(.secondary)

                            Picker("Schedule Horizon", selection: $horizonDays) {
                                Text("7 Days").tag(7)
                                Text("14 Days").tag(14)
                                Text("28 Days").tag(28)
                            }
                            .pickerStyle(.segmented)

                            TextField("Optional goal (e.g. Olympic Tri in 8 weeks, light legs Thu)", text: $goalNote)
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

                                    Button {
                                        store.importAISchedule(preview)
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

                    // Deep-link tip for external AI automations / Shortcuts
                    TriGlassCard {
                        VStack(alignment: .leading, spacing: 4) {
                            Label("Direct Deep-Link Support", systemImage: "link")
                                .font(.caption.bold())
                                .foregroundStyle(.secondary)
                            Text("External AI agents or Apple Shortcuts can also schedule directly into TriFlow using `triflow://schedule?data=<base64url-json>`.")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .padding(16)
            }
            .background(TriTheme.heroBackground)
            .preferredColorScheme(.dark)
            .navigationTitle("External AI Schedule")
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
