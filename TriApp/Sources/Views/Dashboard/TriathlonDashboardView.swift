import SwiftUI
import SwiftData
import Charts
import MapKit
import TriCore

private struct CalendarDaySelection: Identifiable {
    let id: String
}

/// Option D Calendar-First Command Center for Training:
/// leads with the upcoming Race Countdown Hero (or quick Add Race bar), interactive Month Calendar,
/// zero-guilt off-day / next-up agenda banner, 2-tap Log Activity & Start Ride actions,
/// filterable Recent Activity feed, and a collapsed-by-default Weekly Breakdown drawer.
public struct TriathlonDashboardView: View {
    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject private var store: TriFlowStore
    @Query(sort: \SavedRideEntity.startDate, order: .reverse) private var savedRides: [SavedRideEntity]

    private enum ActivityFeedMode: String, CaseIterable, Identifiable {
        case recent = "Recent Activities"
        case upcoming = "Upcoming Activities"
        var id: String { rawValue }
    }

    @State private var activityFeedMode: ActivityFeedMode = .recent
    @State private var selectedDisciplineFilter: TrainingDiscipline? = nil
    @State private var showAddRaceSheet = false
    @State private var showQuickScheduleSheet = false
    @State private var selectedRaceForPlanner: ScheduledRace? = nil
    @State private var showWeeklyBreakdown = false
    @State private var selectedActivity: MultiSportSession? = nil
    @State private var selectedDayKey: CalendarDaySelection? = nil
    @State private var showAIScheduleSheet = false
    @State private var isRefreshingHealth = false

    public init() {}

    private var units: UnitSystem { store.settings.unitSystem }

    private var allSessions: [MultiSportSession] {
        var combined: [MultiSportSession] = store.healthWorkouts + store.stravaWorkouts + store.manualSessions
        let existingIDs = Set(combined.map(\.id))

        for ride in savedRides {
            if let hkIDStr = ride.healthKitWorkoutUUIDString,
               let hkID = UUID(uuidString: hkIDStr),
               existingIDs.contains(hkID) {
                continue
            }
            if existingIDs.contains(ride.id) { continue }
            let estimatedKcal = (Double(ride.averagePowerWatts) * ride.durationSeconds) / 1000.0
            combined.append(
                MultiSportSession(
                    id: ride.id,
                    discipline: .cycling,
                    title: ride.title,
                    startDate: ride.startDate,
                    durationSeconds: ride.durationSeconds,
                    distanceMeters: ride.distanceMeters,
                    activeCalories: estimatedKcal > 1 ? estimatedKcal : nil,
                    averagePowerWatts: ride.averagePowerWatts,
                    effortScore: ride.effortScore,
                    source: "TriFlow",
                    isIndoor: true
                )
            )
        }
        // Automatically collapse & merge duplicate workouts logged by both Apple Watch & Strava
        return MultiSportSession.deduplicated(combined)
    }

    private var currentWeekInterval: (start: Date, endExclusive: Date, startKey: String, endKeyInclusive: String) {
        var mondayCal = Calendar.current
        mondayCal.firstWeekday = 2
        let startOfToday = mondayCal.startOfDay(for: Date())
        let weekday = mondayCal.component(.weekday, from: startOfToday)
        let daysFromMonday = (weekday + 5) % 7
        let weekStart = mondayCal.date(byAdding: .day, value: -daysFromMonday, to: startOfToday) ?? startOfToday
        let weekEndExclusive = mondayCal.date(byAdding: .day, value: 7, to: weekStart) ?? startOfToday
        let weekEndInclusive = mondayCal.date(byAdding: .day, value: 6, to: weekStart) ?? startOfToday
        return (
            weekStart,
            weekEndExclusive,
            CalendarDayKey.key(for: weekStart, calendar: mondayCal),
            CalendarDayKey.key(for: weekEndInclusive, calendar: mondayCal)
        )
    }

    private var thisWeekSessions: [MultiSportSession] {
        let interval = currentWeekInterval
        return allSessions.filter { $0.startDate >= interval.start && $0.startDate < interval.endExclusive }
    }

    private var thisWeekScheduledWorkouts: [ScheduledWorkout] {
        let interval = currentWeekInterval
        return store.scheduledWorkouts.filter { $0.dayKey >= interval.startKey && $0.dayKey <= interval.endKeyInclusive }
    }

    private var totalWeeklyMinutes: Int {
        Int((thisWeekSessions.reduce(0.0) { $0 + $1.durationSeconds } / 60.0).rounded())
    }

    private func countThisWeek(for discipline: TrainingDiscipline) -> Int {
        let logged = thisWeekSessions.filter { $0.discipline == discipline }.count
        let checkedOff = thisWeekScheduledWorkouts.filter { $0.discipline == discipline && $0.isCompleted }.count
        return max(logged, checkedOff)
    }

    private func scheduledCountThisWeek(for discipline: TrainingDiscipline) -> Int {
        thisWeekScheduledWorkouts.filter { $0.discipline == discipline }.count
    }

    private var thisWeekTotalCompleted: Int {
        let disciplines = Set(thisWeekSessions.map(\.discipline)).union(thisWeekScheduledWorkouts.map(\.discipline))
        return disciplines.reduce(0) { $0 + countThisWeek(for: $1) }
    }

    private func minutesThisWeek(for discipline: TrainingDiscipline) -> Int {
        let secs = thisWeekSessions
            .filter { $0.discipline == discipline }
            .reduce(0.0) { $0 + $1.durationSeconds }
        return Int((secs / 60.0).rounded())
    }

    private var todayKey: String {
        CalendarDayKey.key(for: Date())
    }

    private var upcomingOffDays: [CalendarDayStatus] {
        let endKey = CalendarDayKey.key(for: Calendar.current.date(byAdding: .day, value: 14, to: Date()) ?? Date())
        return store.calendarDayStatuses.values
            .filter { $0.dayKey >= todayKey && $0.dayKey <= endKey }
            .sorted { $0.dayKey < $1.dayKey }
    }

    private var nextScheduledWorkout: ScheduledWorkout? {
        store.scheduledWorkouts
            .filter { !$0.isCompleted && $0.dayKey >= todayKey }
            .sorted { $0.dayKey < $1.dayKey }
            .first
    }

    public var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                raceAndAthleteHeader
                TrainingCalendarCard(
                    completedSessions: allSessions,
                    onSelectCompletedSession: { selectedActivity = $0 },
                    onSelectDayKey: { selectedDayKey = CalendarDaySelection(id: $0) },
                    onOpenAISchedule: { showAIScheduleSheet = true },
                    showPrimaryRaceInStrip: false
                )
                calendarAgendaBanner
                recentActivitySection
                collapsibleWeeklyBreakdown
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity)
        }
        .background(TriTheme.heroBackground)
        .preferredColorScheme(.dark)
        .navigationTitle("Training")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    Task { await refreshAppleHealth() }
                } label: {
                    if isRefreshingHealth {
                        ProgressView()
                    } else {
                        Label("Sync Workouts", systemImage: "arrow.triangle.2.circlepath")
                    }
                }
            }
        }
        .sheet(isPresented: $showAddRaceSheet) {
            ScheduleRaceSheet()
                .environmentObject(store)
                #if os(macOS)
                .frame(minWidth: 440, minHeight: 520)
                #endif
        }
        .sheet(isPresented: $showQuickScheduleSheet) {
            ScheduleWorkoutSheet()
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
        .sheet(item: $selectedDayKey) { selection in
            let daySessions = allSessions.filter { CalendarDayKey.key(for: $0.startDate) == selection.id }
            CalendarDayDetailSheet(
                dayKey: selection.id,
                completedSessions: daySessions,
                onSelectCompletedSession: { selectedActivity = $0 },
                onOpenAISchedule: { showAIScheduleSheet = true }
            )
            .environmentObject(store)
            #if os(macOS)
            .frame(minWidth: 460, minHeight: 560)
            #endif
        }
        .sheet(isPresented: $showAIScheduleSheet) {
            ExternalAIScheduleSheet()
                .environmentObject(store)
                #if os(macOS)
                .frame(minWidth: 480, minHeight: 620)
                #endif
        }
        .sheet(item: $selectedActivity) { session in
            if let matchingRide = savedRides.first(where: { $0.id == session.id }),
               let record = matchingRide.decodeRecord() {
                RideSummarySheet(ride: record)
                    .environmentObject(store)
            } else {
                MultiSportActivityDetailSheet(session: session)
                    .environmentObject(store)
            }
        }
        .onAppear {
            syncSavedRidesForWidgets()
            if let capActivity = store.visualCaptureActivity {
                selectedActivity = capActivity
            } else if let capDay = store.visualCaptureDayKey {
                selectedDayKey = CalendarDaySelection(id: capDay)
            } else if let deepDay = store.deepLinkDayKey {
                selectedDayKey = CalendarDaySelection(id: deepDay)
                store.deepLinkDayKey = nil
            }
        }
        .onChange(of: savedRides.count) { _, _ in
            syncSavedRidesForWidgets()
        }
        .onChange(of: store.deepLinkDayKey) { _, newDay in
            if let newDay {
                selectedDayKey = CalendarDaySelection(id: newDay)
                store.deepLinkDayKey = nil
            }
        }
        .task {
            await refreshAppleHealth()
        }
    }

    private func syncSavedRidesForWidgets() {
        let converted: [MultiSportSession] = savedRides.map { ride in
            let estimatedKcal = (Double(ride.averagePowerWatts) * ride.durationSeconds) / 1000.0
            return MultiSportSession(
                id: ride.id,
                discipline: .cycling,
                title: ride.title,
                startDate: ride.startDate,
                durationSeconds: ride.durationSeconds,
                distanceMeters: ride.distanceMeters,
                activeCalories: estimatedKcal > 1 ? estimatedKcal : nil,
                averagePowerWatts: ride.averagePowerWatts,
                effortScore: ride.effortScore,
                source: "TriFlow",
                isIndoor: true
            )
        }
        store.latestSavedRideSessions = converted
    }

    // MARK: - Option D Top Bar: Race Countdown & Compact Athlete Strip

    @ViewBuilder
    private var raceAndAthleteHeader: some View {
        if let nextRace = store.upcomingRaces.first {
            let countdown = nextRace.formattedExpandedCountdown(format: store.settings.raceCountdownFormat)
            Button {
                selectedRaceForPlanner = nextRace
            } label: {
                TriGlassCard(accent: .yellow) {
                    HStack(spacing: 14) {
                        Image(systemName: nextRace.category.systemImage)
                            .font(.title3.bold())
                            .foregroundStyle(.black)
                            .frame(width: 44, height: 44)
                            .background(Color.yellow, in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                        VStack(alignment: .leading, spacing: 3) {
                            Text("\(nextRace.priority)-RACE • \(nextRace.date.formatted(.dateTime.month(.abbreviated).day().year()).uppercased())")
                                .font(.system(size: 10, weight: .black))
                                .tracking(0.8)
                                .foregroundStyle(.yellow)
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                            Text(nextRace.name)
                                .font(.headline.bold())
                                .foregroundStyle(.white)
                                .lineLimit(1)
                            HStack(spacing: 8) {
                                Text("\(store.settings.ftpWatts)W FTP")
                                Text("•")
                                Text("\(Int(units.formatWeight(kilograms: store.settings.weightKg).rounded())) \(units.weightSymbol)")
                            }
                            .font(.caption2.bold())
                            .foregroundStyle(.secondary)
                        }

                        Spacer(minLength: 4)

                        VStack(alignment: .trailing, spacing: 0) {
                            Text(countdown.primary)
                                .font(.system(size: store.settings.raceCountdownFormat == .monthsAndDays ? 20 : 26, weight: .heavy, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(.yellow)
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                            Text(countdown.subtitle)
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .buttonStyle(.plain)
        } else {
            HStack(spacing: 8) {
                statPill(icon: "bolt.fill", text: "\(store.settings.ftpWatts)W FTP", color: TriTheme.electricCyan)
                statPill(icon: "scalemass.fill", text: "\(Int(units.formatWeight(kilograms: store.settings.weightKg).rounded())) \(units.weightSymbol)", color: .white.opacity(0.85))
                Spacer()
                Button {
                    showAddRaceSheet = true
                } label: {
                    Label("Add Race", systemImage: "flag.checkered")
                        .font(.caption.bold())
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background(Color.yellow.opacity(0.20), in: Capsule())
                        .foregroundStyle(.yellow)
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - Upcoming Status / Planned Workout Banner (Zero-Guilt Context)

    @ViewBuilder
    private var calendarAgendaBanner: some View {
        if let upcomingOff = upcomingOffDays.first, upcomingOff.dayKey == todayKey || nextScheduledWorkout == nil || upcomingOff.dayKey < (nextScheduledWorkout?.dayKey ?? "9999") {
            let color = upcomingOff.primaryReason.map { bannerColorFromHex($0.badgeHexColor) } ?? TriTheme.electricCyan
            Button {
                selectedDayKey = CalendarDaySelection(id: upcomingOff.dayKey)
            } label: {
                TriGlassCard(accent: color) {
                    HStack(spacing: 12) {
                        Image(systemName: upcomingOff.primaryReason?.systemImage ?? "calendar")
                            .font(.headline)
                            .foregroundStyle(color)
                            .frame(width: 36, height: 36)
                            .background(color.opacity(0.18), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(upcomingOff.date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()).uppercased()) • PLANNED OFF")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(color)
                            Text(upcomingOff.summaryLabel)
                                .font(.subheadline.bold())
                                .foregroundStyle(.white)
                                .lineLimit(1)
                            if !upcomingOff.note.isEmpty {
                                Text(upcomingOff.note)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                        Spacer(minLength: 4)
                        Image(systemName: "chevron.right")
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }
                }
            }
            .buttonStyle(.plain)
        } else if let nextWorkout = nextScheduledWorkout {
            let color = TriTheme.color(for: nextWorkout.discipline)
            TriGlassCard(accent: color) {
                HStack(spacing: 12) {
                    Image(systemName: nextWorkout.discipline.systemImage)
                        .font(.headline)
                        .foregroundStyle(.black)
                        .frame(width: 38, height: 38)
                        .background(color, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("UP NEXT • \(nextWorkout.date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()).uppercased())")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(color)
                        Text(nextWorkout.title)
                            .font(.subheadline.bold())
                            .lineLimit(1)
                        Text(nextWorkout.intervalSummary(unitSystem: units)
                             ?? "\(nextWorkout.plannedDurationMinutes) min\(nextWorkout.targetPowerWatts.map { " • \($0)W ERG" } ?? "") • \(nextWorkout.sourceAI)")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 4)
                    if nextWorkout.discipline == .cycling {
                        Button("KICKR") {
                            store.launchScheduledCyclingWorkout(nextWorkout)
                        }
                        .font(.caption.bold())
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(color, in: Capsule())
                        .foregroundStyle(.black)
                        .buttonStyle(.plain)
                    } else if nextWorkout.supportsAppleFitnessWatchSync {
                        Button {
                            Task { await store.syncScheduledWorkoutToAppleFitness(nextWorkout) }
                        } label: {
                            Label(
                                nextWorkout.isSyncedToAppleFitness ? "On Watch" : "Watch",
                                systemImage: nextWorkout.isSyncedToAppleFitness ? "checkmark.circle.fill" : "applewatch.and.arrow.forward"
                            )
                            .font(.caption.bold())
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(
                                nextWorkout.isSyncedToAppleFitness ? TriTheme.runEmerald.opacity(0.22) : color,
                                in: Capsule()
                            )
                            .foregroundStyle(nextWorkout.isSyncedToAppleFitness ? TriTheme.runEmerald : .black)
                        }
                        .buttonStyle(.plain)
                    } else {
                        Button("View") {
                            selectedDayKey = CalendarDaySelection(id: nextWorkout.dayKey)
                        }
                        .font(.caption.bold())
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(color.opacity(0.22), in: Capsule())
                        .foregroundStyle(color)
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    // MARK: - Collapsible Weekly Breakdown (Hidden by Default — Zero Travel-Week Guilt)

    private var collapsibleWeeklyBreakdown: some View {
        let hrs = totalWeeklyMinutes / 60
        let remMins = totalWeeklyMinutes % 60
        let timeLabel = hrs > 0 ? "\(hrs)h \(remMins)m" : "\(remMins)m"

        return TriGlassCard {
            VStack(alignment: .leading, spacing: 14) {
                Button {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                        showWeeklyBreakdown.toggle()
                    }
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("THIS WEEK'S BREAKDOWN")
                                .font(.caption2.bold())
                                .tracking(1.1)
                                .foregroundStyle(.secondary)
                            Text("\(thisWeekTotalCompleted)/\(thisWeekScheduledWorkouts.count) scheduled • \(timeLabel) logged")
                                .font(.subheadline.bold())
                                .foregroundStyle(.white)
                        }
                        Spacer()
                        Image(systemName: showWeeklyBreakdown ? "chevron.up" : "chevron.down")
                            .font(.caption.bold())
                            .foregroundStyle(.secondary)
                    }
                }
                .buttonStyle(.plain)

                if showWeeklyBreakdown {
                    disciplinesGrid
                    if !store.settings.weeklyTargets.enabledSupportDisciplines.isEmpty {
                        recoverySupportSection
                    }
                }
            }
        }
    }

    private func bannerColorFromHex(_ hex: String) -> Color {
        var cleaned = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.hasPrefix("#") { cleaned.removeFirst() }
        var rgb: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&rgb)
        return Color(
            red: Double((rgb >> 16) & 0xFF) / 255.0,
            green: Double((rgb >> 8) & 0xFF) / 255.0,
            blue: Double(rgb & 0xFF) / 255.0
        )
    }

    private func statPill(icon: String, text: String, color: Color) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon).font(.caption2)
            Text(text).font(.caption2.bold()).lineLimit(1)
        }
        .foregroundStyle(color)
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(Color.white.opacity(0.08), in: Capsule())
    }

    // MARK: - 4-Discipline Triathlon Grid (Shown Inside Collapsible Drawer)

    private var disciplinesGrid: some View {
        let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("CORE TRIATHLON")
                    .font(.caption2.bold())
                    .tracking(1.1)
                    .foregroundStyle(.secondary)
                Spacer()
                if selectedDisciplineFilter != nil {
                    Button("Show All") { selectedDisciplineFilter = nil }
                        .font(.caption.bold())
                        .foregroundStyle(TriTheme.electricCyan)
                }
            }

            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(TrainingDiscipline.coreTriathlon) { discipline in
                    disciplineCard(discipline)
                }
            }
        }
    }

    // MARK: - Recovery & Support Disciplines (Toggleable in Settings)

    private var recoverySupportSection: some View {
        let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]
        let active = store.settings.weeklyTargets.enabledSupportDisciplines

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("RECOVERY & SUPPORT")
                    .font(.caption.bold())
                    .tracking(1.2)
                    .foregroundStyle(.secondary)
                Spacer()
                Text("Customize in Settings")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }

            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(active) { discipline in
                    supportDisciplineCard(discipline)
                }
            }
        }
    }

    private func supportDisciplineCard(_ discipline: TrainingDiscipline) -> some View {
        let done = countThisWeek(for: discipline)
        let scheduled = scheduledCountThisWeek(for: discipline)
        let mins = minutesThisWeek(for: discipline)
        let color = TriTheme.color(for: discipline)
        let isSelected = selectedDisciplineFilter == discipline

        return TriGlassCard(accent: isSelected ? color : nil) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: discipline.systemImage)
                        .font(.subheadline.bold())
                        .foregroundStyle(color)
                        .frame(width: 30, height: 30)
                        .background(color.opacity(0.18), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    Spacer(minLength: 4)
                    if scheduled > 0 {
                        Text("\(done)/\(scheduled)")
                            .font(.system(size: 16, weight: .heavy, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(done >= scheduled ? TriTheme.runEmerald : .white)
                    } else {
                        Text("\(done)/0")
                            .font(.system(size: 16, weight: .heavy, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(done > 0 ? color : .secondary)
                    }
                }

                Text(discipline.displayName)
                    .font(.caption.bold())
                    .lineLimit(1)

                HStack {
                    Text("\(mins) min")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    Text("Health")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.tertiary)
                }
            }
        }
        .onTapGesture {
            withAnimation(.spring(response: 0.25)) {
                selectedDisciplineFilter = (selectedDisciplineFilter == discipline) ? nil : discipline
            }
        }
    }

    private func disciplineCard(_ discipline: TrainingDiscipline) -> some View {
        let done = countThisWeek(for: discipline)
        let scheduled = scheduledCountThisWeek(for: discipline)
        let progress: Double = scheduled > 0 ? min(1.0, Double(done) / Double(scheduled)) : (done > 0 ? 1.0 : 0.0)
        let mins = minutesThisWeek(for: discipline)
        let color = TriTheme.color(for: discipline)
        let isSelected = selectedDisciplineFilter == discipline

        return TriGlassCard(accent: isSelected ? color : nil) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Image(systemName: discipline.systemImage)
                        .font(.headline)
                        .foregroundStyle(color)
                        .frame(width: 36, height: 36)
                        .background(color.opacity(0.18), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    Spacer()
                    Text("\(done)/\(scheduled)")
                        .font(.system(size: 19, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(scheduled > 0 && done >= scheduled ? TriTheme.runEmerald : .white)
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text(discipline.displayName)
                        .font(.subheadline.bold())
                        .lineLimit(1)

                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.white.opacity(0.10))
                            Capsule()
                                .fill(color)
                                .frame(width: geo.size.width * progress)
                        }
                    }
                    .frame(height: 6)
                }

                HStack {
                    Text("\(mins) min")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    if discipline == .cycling {
                        Button("Ride") { store.selectedTab = .ride }
                            .font(.caption.bold())
                            .padding(.horizontal, 12)
                            .padding(.vertical, 5)
                            .background(color, in: Capsule())
                            .foregroundStyle(.black)
                            .buttonStyle(.plain)
                    } else if discipline == .running || discipline == .swimming {
                        Label("Watch", systemImage: "applewatch")
                            .font(.caption2.bold())
                            .foregroundStyle(.secondary)
                    } else {
                        Text("Apple Health")
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }
                }
            }
        }
        .onTapGesture {
            withAnimation(.spring(response: 0.25)) {
                selectedDisciplineFilter = (selectedDisciplineFilter == discipline) ? nil : discipline
            }
        }
    }

    // MARK: - Recent / Upcoming Multi-Sport Activity Feed (Dropdown Switcher)

    private var upcomingWorkoutsList: [ScheduledWorkout] {
        let todayKey = CalendarDayKey.key(for: Date())
        return store.scheduledWorkouts
            .filter { $0.dayKey >= todayKey && !$0.isCompleted }
            .sorted { $0.dayKey < $1.dayKey }
    }

    private var availableFilterDisciplines: [TrainingDiscipline] {
        switch activityFeedMode {
        case .recent:
            let present = Set(allSessions.map(\.discipline))
            return TrainingDiscipline.allCases.filter { present.contains($0) }
        case .upcoming:
            let present = Set(upcomingWorkoutsList.map(\.discipline))
            return TrainingDiscipline.allCases.filter { present.contains($0) }
        }
    }

    private var recentActivitySection: some View {
        let filteredRecent = selectedDisciplineFilter == nil
            ? allSessions
            : allSessions.filter { $0.discipline == selectedDisciplineFilter }
        let filteredUpcoming = selectedDisciplineFilter == nil
            ? upcomingWorkoutsList
            : upcomingWorkoutsList.filter { $0.discipline == selectedDisciplineFilter }
        let filterOptions = availableFilterDisciplines

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Menu {
                    ForEach(ActivityFeedMode.allCases) { mode in
                        Button {
                            withAnimation(.spring(response: 0.25)) {
                                activityFeedMode = mode
                                selectedDisciplineFilter = nil
                            }
                        } label: {
                            if activityFeedMode == mode {
                                Label(mode.rawValue, systemImage: "checkmark")
                            } else {
                                Text(mode.rawValue)
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 5) {
                        Text(feedHeaderTitle)
                            .font(.caption.bold())
                            .tracking(1.1)
                            .foregroundStyle(.white)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(TriTheme.electricCyan)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color.white.opacity(0.08), in: Capsule())
                    .overlay(Capsule().stroke(Color.white.opacity(0.14), lineWidth: 1))
                }
                .buttonStyle(.plain)

                Spacer()

                if activityFeedMode == .recent {
                    NavigationLink("All Activity") {
                        AllActivityView(initialSessions: allSessions)
                    }
                    .font(.caption.bold())
                    .foregroundStyle(TriTheme.electricCyan)
                } else {
                    Button {
                        showQuickScheduleSheet = true
                    } label: {
                        Label("Schedule", systemImage: "plus")
                            .font(.caption.bold())
                            .foregroundStyle(TriTheme.electricCyan)
                    }
                    .buttonStyle(.plain)
                }
            }

            if filterOptions.count > 1 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        disciplineFilterChip(title: "All", icon: nil, color: TriTheme.electricCyan, isSelected: selectedDisciplineFilter == nil) {
                            withAnimation(.spring(response: 0.25)) {
                                selectedDisciplineFilter = nil
                            }
                        }
                        ForEach(filterOptions) { discipline in
                            disciplineFilterChip(
                                title: discipline.displayName,
                                icon: discipline.systemImage,
                                color: TriTheme.color(for: discipline),
                                isSelected: selectedDisciplineFilter == discipline
                            ) {
                                withAnimation(.spring(response: 0.25)) {
                                    selectedDisciplineFilter = (selectedDisciplineFilter == discipline) ? nil : discipline
                                }
                            }
                        }
                    }
                    .padding(.vertical, 1)
                }
            }

            if activityFeedMode == .recent {
                if filteredRecent.isEmpty {
                    TriGlassCard {
                        VStack(spacing: 8) {
                            Image(systemName: "figure.mixed.cardio")
                                .font(.title2)
                                .foregroundStyle(TriTheme.electricCyan)
                            Text("No sessions logged yet")
                                .font(.subheadline.bold())
                            Text("Start a ride on your Wahoo KICKR CORE II or sync workouts automatically from Apple Watch.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                    }
                } else {
                    VStack(spacing: 12) {
                        ForEach(filteredRecent.prefix(10)) { session in
                            activityRow(session)
                        }
                    }
                }
            } else {
                if filteredUpcoming.isEmpty {
                    TriGlassCard {
                        VStack(spacing: 10) {
                            Image(systemName: "calendar.badge.plus")
                                .font(.title2)
                                .foregroundStyle(TriTheme.electricCyan)
                            Text("No upcoming workouts scheduled")
                                .font(.subheadline.bold())
                            Text("Schedule a workout manually or ask Claude / Antigravity via Remote MCP to build your upcoming week.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                            HStack(spacing: 10) {
                                Button {
                                    showQuickScheduleSheet = true
                                } label: {
                                    Label("Add Workout", systemImage: "plus")
                                        .font(.caption.bold())
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 7)
                                        .background(TriTheme.electricCyan, in: Capsule())
                                        .foregroundStyle(.black)
                                }
                                .buttonStyle(.plain)

                                Button {
                                    showAIScheduleSheet = true
                                } label: {
                                    Label("AI Plan", systemImage: "sparkles")
                                        .font(.caption.bold())
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 7)
                                        .background(Color.white.opacity(0.12), in: Capsule())
                                        .foregroundStyle(.white)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                    }
                } else {
                    VStack(spacing: 12) {
                        ForEach(filteredUpcoming.prefix(10)) { workout in
                            upcomingWorkoutRow(workout)
                        }
                    }
                }
            }
        }
    }

    private var feedHeaderTitle: String {
        switch activityFeedMode {
        case .recent:
            return selectedDisciplineFilter.map { "RECENT \($0.displayName.uppercased())" } ?? "RECENT ACTIVITIES"
        case .upcoming:
            return selectedDisciplineFilter.map { "UPCOMING \($0.displayName.uppercased())" } ?? "UPCOMING ACTIVITIES"
        }
    }

    private func upcomingDateBadge(for dayKey: String) -> String {
        let todayKey = CalendarDayKey.key(for: Date())
        if dayKey == todayKey { return "Today" }
        if let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: Date()),
           dayKey == CalendarDayKey.key(for: tomorrow) {
            return "Tomorrow"
        }
        if let date = CalendarDayKey.date(from: dayKey) {
            return date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
        }
        return dayKey
    }

    private func upcomingWorkoutRow(_ workout: ScheduledWorkout) -> some View {
        let color = TriTheme.color(for: workout.discipline)

        return Button {
            selectedDayKey = CalendarDaySelection(id: workout.dayKey)
        } label: {
            TriGlassCard {
                HStack(spacing: 12) {
                    Image(systemName: workout.discipline.systemImage)
                        .font(.headline)
                        .foregroundStyle(color)
                        .frame(width: 40, height: 40)
                        .background(color.opacity(0.18), in: RoundedRectangle(cornerRadius: 11, style: .continuous))

                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(workout.title)
                                .font(.subheadline.bold())
                                .foregroundStyle(.white)
                                .lineLimit(1)
                            if workout.isSyncedToAppleFitness {
                                Image(systemName: "applewatch.radiowaves.left.and.right")
                                    .font(.caption2)
                                    .foregroundStyle(TriTheme.runEmerald)
                            }
                        }

                        HStack(spacing: 6) {
                            Text(upcomingDateBadge(for: workout.dayKey))
                                .fontWeight(.semibold)
                                .foregroundStyle(color)
                            Text("• \(workout.plannedDurationMinutes) min")
                            if let watts = workout.targetPowerWatts {
                                Text("• \(watts)W")
                                    .foregroundStyle(TriTheme.electricCyan)
                            } else if let dist = workout.plannedDistanceMeters, dist >= 50 {
                                if workout.discipline == .swimming {
                                    Text("• \(units == .imperial ? "\(Int((dist * 1.09361).rounded())) yd" : "\(Int(dist.rounded())) m")")
                                } else {
                                    Text(String(format: "• %.1f %@", units.formatDistance(meters: dist), units.distanceSymbol))
                                }
                            } else if !workout.targetIntensityLabel.isEmpty {
                                Text("• \(workout.targetIntensityLabel)")
                            }
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    }

                    Spacer(minLength: 4)

                    if workout.discipline == .cycling {
                        Button {
                            store.launchScheduledCyclingWorkout(workout)
                        } label: {
                            Label("Ride", systemImage: "bolt.fill")
                                .font(.caption2.bold())
                                .padding(.horizontal, 9)
                                .padding(.vertical, 5)
                                .background(color, in: Capsule())
                                .foregroundStyle(.black)
                        }
                        .buttonStyle(.plain)
                    } else {
                        VStack(alignment: .trailing, spacing: 4) {
                            Text(workout.sourceAI)
                                .font(.system(size: 10, weight: .bold))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(Color.white.opacity(0.08), in: Capsule())
                                .foregroundStyle(.secondary)
                            Image(systemName: "chevron.right")
                                .font(.caption2.bold())
                                .foregroundStyle(.tertiary)
                        }
                    }
                }
            }
        }
        .buttonStyle(.plain)
    }

    private func disciplineFilterChip(
        title: String,
        icon: String?,
        color: Color,
        isSelected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let icon {
                    Image(systemName: icon)
                        .font(.system(size: 11, weight: .bold))
                }
                Text(title)
                    .font(.caption2.bold())
                    .lineLimit(1)
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .background(
                isSelected ? color : Color.white.opacity(0.08),
                in: Capsule()
            )
            .foregroundStyle(isSelected ? .black : .white.opacity(0.85))
        }
        .buttonStyle(.plain)
    }

    private func activityRow(_ session: MultiSportSession) -> some View {
        let color = TriTheme.color(for: session.discipline)

        return TriGlassCard {
            HStack(spacing: 12) {
                Image(systemName: session.discipline.systemImage)
                    .font(.headline)
                    .foregroundStyle(color)
                    .frame(width: 38, height: 38)
                    .background(color.opacity(0.18), in: RoundedRectangle(cornerRadius: 11, style: .continuous))

                VStack(alignment: .leading, spacing: 5) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(session.title)
                            .font(.subheadline.bold())
                            .lineLimit(1)
                        Spacer(minLength: 4)
                        Text(session.startDate, style: .date)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }

                    HStack(spacing: 8) {
                        if let envLabel = session.environmentLabel, let envIcon = session.environmentSymbol {
                            Label(envLabel, systemImage: envIcon)
                                .font(.system(size: 10, weight: .bold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.white.opacity(0.08), in: Capsule())
                                .foregroundStyle(session.isIndoor == true ? .secondary : TriTheme.electricCyan)
                        }
                        Text("\(Int((session.durationSeconds / 60.0).rounded())) min")
                        if let dist = session.distanceMeters, dist > 10 {
                            if session.discipline == .swimming {
                                Text(units == .imperial ? "\(Int((dist * 1.09361).rounded())) yd" : "\(Int(dist.rounded())) m")
                            } else {
                                Text(String(format: "%.1f %@", units.formatDistance(meters: dist), units.distanceSymbol))
                            }
                        }
                        if let watts = session.averagePowerWatts {
                            Text("\(watts)W")
                        }
                        if let weather = session.weather {
                            Label(weather.formattedTemperature(unitSystem: units), systemImage: weather.conditionSymbol)
                                .font(.caption2.bold())
                                .foregroundStyle(.white.opacity(0.85))
                        }
                        Spacer(minLength: 0)
                        if let effort = session.effortScore {
                            Text("Effort \(effort)/10")
                                .font(.caption2.bold())
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(TriTheme.coralOrange.opacity(0.18), in: Capsule())
                                .foregroundStyle(TriTheme.coralOrange)
                        }
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                }

                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            selectedActivity = session
        }
    }

    private func refreshAppleHealth() async {
        isRefreshingHealth = true
        defer { isRefreshingHealth = false }
        if store.healthKitService.isAvailableOnThisDevice {
            if let workouts = try? await store.healthKitService.fetchRecentMultiSportWorkouts(days: 45, limit: 100) {
                store.healthWorkouts = workouts
            }
            await store.syncWeightHistoryFromAppleHealth(silent: true)
        }
        if store.stravaService.isConnected && store.settings.autoImportStrava {
            _ = await store.importWorkoutsFromStrava(days: 60, silent: true)
        }
    }
}

/// Detailed activity breakdown sheet when tapping any multi-sport session on the Training tab or Calendar.
/// Loads Apple Health time-series telemetry (Heart Rate, Z1–Z5 HR Zones, Power, Speed/Pace) and GPS Route Map (`HKWorkoutRoute`).
private struct MultiSportActivityDetailSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: TriFlowStore

    let session: MultiSportSession

    @State private var telemetry = WorkoutTelemetryDetail()
    @State private var isLoadingTelemetry = true
    @State private var selectedChartTab: ActivityGraphTab = .heartRate
    @State private var resolvedWeather: WorkoutWeatherInfo? = nil

    private enum ActivityGraphTab: String, CaseIterable, Identifiable {
        case heartRate = "HR"
        case hrZones = "HR Zones"
        case power = "Power"
        case speed = "Pace/Spd"

        var id: String { rawValue }
    }

    private var units: UnitSystem { store.settings.unitSystem }
    private var accent: Color { TriTheme.color(for: session.discipline) }

    private var endDate: Date {
        session.startDate.addingTimeInterval(session.durationSeconds)
    }

    private var availableTabs: [ActivityGraphTab] {
        var tabs: [ActivityGraphTab] = []
        if telemetry.heartRatePoints.count >= 2 {
            tabs.append(.heartRate)
            tabs.append(.hrZones)
        }
        if telemetry.powerPoints.count >= 2 {
            tabs.append(.power)
        }
        if telemetry.speedPoints.count >= 2 {
            tabs.append(.speed)
        }
        return tabs
    }

    private var hrZoneBuckets: [HeartRateZoneBucket] {
        let samples = telemetry.heartRatePoints.map { ($0.elapsedMinutes * 60.0, $0.value) }
        return HeartRateZoneBucket.compute(from: samples, maxHR: store.settings.maxHeartRate)
    }

    private var routeMapCoordinates: [CLLocationCoordinate2D] {
        telemetry.routeCoordinates.map { CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude) }
    }

    private var routeCameraRegion: MKCoordinateRegion? {
        let coords = routeMapCoordinates
        guard coords.count >= 2 else { return nil }
        let lats = coords.map(\.latitude)
        let lons = coords.map(\.longitude)
        guard let minLat = lats.min(), let maxLat = lats.max(),
              let minLon = lons.min(), let maxLon = lons.max() else { return nil }
        let center = CLLocationCoordinate2D(latitude: (minLat + maxLat) / 2.0, longitude: (minLon + maxLon) / 2.0)
        let span = MKCoordinateSpan(
            latitudeDelta: max(0.004, (maxLat - minLat) * 1.45),
            longitudeDelta: max(0.004, (maxLon - minLon) * 1.45)
        )
        return MKCoordinateRegion(center: center, span: span)
    }

    private var formattedDuration: String {
        let total = Int(session.durationSeconds.rounded())
        let h = total / 3600
        let m = (total % 3600) / 60
        let s = total % 60
        if h > 0 {
            return String(format: "%dh %02dm", h, m)
        }
        return String(format: "%dm %02ds", m, s)
    }

    private var formattedDistance: String? {
        guard let dist = session.distanceMeters, dist > 10 else { return nil }
        if session.discipline == .swimming {
            return units == .imperial
                ? "\(Int((dist * 1.09361).rounded())) yd"
                : "\(Int(dist.rounded())) m"
        }
        return String(format: "%.2f %@", units.formatDistance(meters: dist), units.distanceSymbol)
    }

    private var paceOrSpeedInfo: (label: String, value: String)? {
        guard let dist = session.distanceMeters, dist > 50, session.durationSeconds > 10 else { return nil }
        switch session.discipline {
        case .cycling:
            let speedMps = dist / session.durationSeconds
            let disp = units.formatSpeed(metersPerSecond: speedMps)
            return ("AVG SPEED", String(format: "%.1f %@", disp, units.speedSymbol))
        case .running, .walking, .hiking:
            let unitDist = units.formatDistance(meters: dist)
            guard unitDist > 0.01 else { return nil }
            let secPerUnit = session.durationSeconds / unitDist
            let mins = Int(secPerUnit) / 60
            let secs = Int(secPerUnit) % 60
            return ("AVG PACE", String(format: "%d:%02d /%@", mins, secs, units.distanceSymbol))
        case .swimming:
            let hundredUnits = units == .imperial ? (dist * 1.09361) / 100.0 : dist / 100.0
            guard hundredUnits > 0.1 else { return nil }
            let secPer100 = session.durationSeconds / hundredUnits
            let mins = Int(secPer100) / 60
            let secs = Int(secPer100) % 60
            return ("SWIM PACE", String(format: "%d:%02d /100%@", mins, secs, units == .imperial ? "yd" : "m"))
        case .lifting, .physicalTherapy, .mobility, .pilates, .yoga, .coreStability:
            return nil
        }
    }

    private var calorieSourceExplanation: String {
        if session.source.contains("TriFlow") && session.discipline == .cycling {
            return "Active calories calculated from power-meter mechanical work (1 kJ ≈ 1 kcal) and written to Apple Health."
        } else if session.source.contains("TriFlow") {
            return "Active calories estimated from \(session.discipline.displayName) METs × body weight × exertion level and synced to Apple Health."
        } else {
            return "Active calories imported directly from \(session.source) via Apple Health."
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    // Hero Banner
                    TriGlassCard(accent: accent) {
                        HStack(spacing: 14) {
                            Image(systemName: session.discipline.systemImage)
                                .font(.title2.bold())
                                .foregroundStyle(.white)
                                .frame(width: 54, height: 54)
                                .background(accent, in: RoundedRectangle(cornerRadius: 15, style: .continuous))

                            VStack(alignment: .leading, spacing: 5) {
                                HStack(spacing: 6) {
                                    Text(session.discipline.displayName.uppercased())
                                        .font(.caption2.bold())
                                        .tracking(1.1)
                                        .foregroundStyle(accent)
                                    if let envLabel = session.environmentLabel, let envIcon = session.environmentSymbol {
                                        Label(envLabel, systemImage: envIcon)
                                            .font(.system(size: 10, weight: .bold))
                                            .padding(.horizontal, 7)
                                            .padding(.vertical, 2)
                                            .background(Color.white.opacity(0.10), in: Capsule())
                                            .foregroundStyle(session.isIndoor == true ? .white.opacity(0.85) : TriTheme.electricCyan)
                                    }
                                }
                                Text(session.title)
                                    .font(.title3.bold())
                                    .fixedSize(horizontal: false, vertical: true)
                                Text("\(session.startDate.formatted(date: .abbreviated, time: .shortened)) – \(endDate.formatted(date: .omitted, time: .shortened))")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 0)
                        }
                    }

                    // Outdoor Weather & Environment Card
                    if let weather = resolvedWeather ?? session.weather {
                        TriGlassCard(accent: TriTheme.electricCyan) {
                            HStack(spacing: 12) {
                                Image(systemName: weather.conditionSymbol)
                                    .font(.title2)
                                    .symbolRenderingMode(.multicolor)
                                    .frame(width: 42, height: 42)
                                    .background(TriTheme.electricCyan.opacity(0.14), in: RoundedRectangle(cornerRadius: 11, style: .continuous))

                                VStack(alignment: .leading, spacing: 3) {
                                    HStack(spacing: 6) {
                                        Text(weather.sourceLabel.uppercased())
                                            .font(.system(size: 9, weight: .bold))
                                            .tracking(0.8)
                                            .foregroundStyle(TriTheme.electricCyan)
                                        if let envLabel = session.environmentLabel {
                                            Text("• \(envLabel)")
                                                .font(.system(size: 9, weight: .bold))
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                    HStack(spacing: 8) {
                                        Text(weather.formattedTemperature(unitSystem: units))
                                            .font(.headline.bold().monospacedDigit())
                                            .foregroundStyle(.white)
                                        Text(weather.conditionText)
                                            .font(.subheadline)
                                            .foregroundStyle(.white.opacity(0.85))
                                    }
                                    HStack(spacing: 10) {
                                        if let hum = weather.humidityPercent {
                                            Label("\(hum)% humidity", systemImage: "humidity.fill")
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
                        }
                    }

                    // Key Metrics Grid
                    let cols = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]
                    LazyVGrid(columns: cols, spacing: 12) {
                        detailTile(label: "DURATION", value: formattedDuration, accent: accent)

                        if let distStr = formattedDistance {
                            detailTile(label: "DISTANCE", value: distStr, accent: TriTheme.runEmerald)
                        }
                        if let pace = paceOrSpeedInfo {
                            detailTile(label: pace.label, value: pace.value, accent: TriTheme.electricCyan)
                        }
                        if let watts = session.averagePowerWatts {
                            detailTile(label: "AVG POWER", value: "\(watts) W", accent: TriTheme.electricCyan)
                        }
                        if let hr = session.averageHeartRateBPM {
                            detailTile(label: "AVG HEART RATE", value: "\(hr) bpm", accent: TriTheme.healthPink)
                        }
                        if let kcal = session.activeCalories, kcal > 0 {
                            detailTile(label: "ACTIVE CALORIES", value: "\(Int(kcal.rounded())) kcal", accent: TriTheme.coralOrange)
                        }
                        if let effort = session.effortScore {
                            detailTile(label: "EXERTION LEVEL", value: "\(effort) / 10", accent: TriTheme.coralOrange)
                        }
                    }

                    // GPS Route Map Card (when workout contains GPS coordinates)
                    if let region = routeCameraRegion, telemetry.hasRouteMap {
                        routeMapCard(region: region)
                    }

                    // Time-Series Graphs & Z1–Z5 Heart Rate Zones
                    if isLoadingTelemetry {
                        TriGlassCard {
                            HStack(spacing: 10) {
                                ProgressView()
                                Text("Loading workout telemetry & GPS route from Apple Health...")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    } else if !availableTabs.isEmpty {
                        telemetryGraphsCard
                    }

                    // Effort Scale Bar
                    if let effort = session.effortScore {
                        TriGlassCard {
                            VStack(alignment: .leading, spacing: 10) {
                                HStack {
                                    Label("Apple Fitness Effort", systemImage: "flame.fill")
                                        .font(.subheadline.bold())
                                        .foregroundStyle(TriTheme.coralOrange)
                                    Spacer()
                                    Text("\(effort) / 10")
                                        .font(.subheadline.bold().monospacedDigit())
                                }
                                HStack(spacing: 4) {
                                    ForEach(1...10, id: \.self) { level in
                                        RoundedRectangle(cornerRadius: 4)
                                            .fill(level <= effort ? TriTheme.coralOrange : Color.white.opacity(0.1))
                                            .frame(height: 10)
                                    }
                                }
                            }
                        }
                    }

                    // Source, Calorie Calculation & Deduplication Metadata
                    TriGlassCard {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Label("Recorded Source", systemImage: "antenna.radiowaves.left.and.right")
                                    .font(.caption.bold())
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Text(session.source)
                                    .font(.caption.bold())
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 4)
                                    .background(Color.white.opacity(0.1), in: Capsule())
                            }
                            Text(calorieSourceExplanation)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                            if session.source.contains("+") {
                                Text("Automatically deduplicated and merged overlapping workout entries so your weekly totals stay accurate.")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }

                    // Notes
                    if !session.notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        TriGlassCard {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("NOTES")
                                    .font(.caption2.bold())
                                    .tracking(1.1)
                                    .foregroundStyle(.secondary)
                                Text(session.notes)
                                    .font(.subheadline)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 16)
                .frame(maxWidth: .infinity)
            }
            .background(TriTheme.heroBackground)
            .preferredColorScheme(.dark)
            .navigationTitle("Activity Details")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .bold()
                }
            }
            .task {
                isLoadingTelemetry = true
                if let seeded = store.visualCaptureTelemetry {
                    telemetry = seeded
                } else if session.source == "Strava", let stravaID = session.stravaActivityID, store.stravaService.isConnected {
                    telemetry = await store.stravaService.fetchActivityTelemetryDetail(activityID: stravaID)
                } else {
                    var hkTelemetry = await store.healthKitService.fetchWorkoutTelemetryDetail(for: session)
                    if let stravaID = session.stravaActivityID, store.stravaService.isConnected {
                        let needsFallback = hkTelemetry.heartRatePoints.isEmpty
                            && hkTelemetry.powerPoints.isEmpty
                            && hkTelemetry.speedPoints.isEmpty
                            && hkTelemetry.routeCoordinates.isEmpty
                        if needsFallback {
                            hkTelemetry = await store.stravaService.fetchActivityTelemetryDetail(activityID: stravaID)
                        } else if hkTelemetry.routeCoordinates.isEmpty || hkTelemetry.powerPoints.isEmpty {
                            let stravaTelemetry = await store.stravaService.fetchActivityTelemetryDetail(activityID: stravaID)
                            if hkTelemetry.routeCoordinates.isEmpty { hkTelemetry.routeCoordinates = stravaTelemetry.routeCoordinates }
                            if hkTelemetry.powerPoints.isEmpty { hkTelemetry.powerPoints = stravaTelemetry.powerPoints }
                            if hkTelemetry.heartRatePoints.isEmpty { hkTelemetry.heartRatePoints = stravaTelemetry.heartRatePoints }
                            if hkTelemetry.speedPoints.isEmpty { hkTelemetry.speedPoints = stravaTelemetry.speedPoints }
                        }
                    }
                    telemetry = hkTelemetry
                }
                if let firstTab = availableTabs.first {
                    selectedChartTab = firstTab
                }
                isLoadingTelemetry = false

                if let existing = session.weather {
                    resolvedWeather = existing
                } else {
                    let coord = routeMapCoordinates.first
                    resolvedWeather = await WorkoutWeatherService.shared.weatherForPastWorkout(
                        date: session.startDate,
                        coordinate: coord
                    )
                }
            }
        }
    }

    // MARK: - GPS Route Map Card

    private func routeMapCard(region: MKCoordinateRegion) -> some View {
        let coords = routeMapCoordinates
        return TriGlassCard(accent: TriTheme.electricCyan) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("GPS Route Map", systemImage: "map.fill")
                        .font(.subheadline.bold())
                        .foregroundStyle(TriTheme.electricCyan)
                    Spacer()
                    if let distStr = formattedDistance {
                        Text(distStr)
                            .font(.caption.bold())
                            .foregroundStyle(.secondary)
                    }
                }

                Map(initialPosition: .region(region), interactionModes: [.pan, .zoom]) {
                    MapPolyline(coordinates: coords)
                        .stroke(TriTheme.electricCyan, lineWidth: 4)
                    if let start = coords.first {
                        Annotation("Start", coordinate: start) {
                            Circle()
                                .fill(TriTheme.runEmerald)
                                .frame(width: 11, height: 11)
                                .overlay(Circle().stroke(.white, lineWidth: 2))
                        }
                    }
                    if let finish = coords.last {
                        Annotation("Finish", coordinate: finish) {
                            Circle()
                                .fill(TriTheme.coralOrange)
                                .frame(width: 11, height: 11)
                                .overlay(Circle().stroke(.white, lineWidth: 2))
                        }
                    }
                }
                .mapStyle(.standard(elevation: .realistic, pointsOfInterest: .excludingAll))
                .frame(height: 190)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
        }
    }

    // MARK: - Time-Series Telemetry & Heart Rate Zones Card

    private var telemetryGraphsCard: some View {
        TriGlassCard(accent: accent) {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Label("Telemetry & Zones", systemImage: "chart.xyaxis.line")
                        .font(.headline)
                    Spacer()
                    Text("Max HR \(store.settings.maxHeartRate)")
                        .font(.caption2.bold())
                        .foregroundStyle(.secondary)
                }

                Picker("Telemetry Graph", selection: $selectedChartTab) {
                    ForEach(availableTabs) { tab in
                        Text(tab.rawValue).tag(tab)
                    }
                }
                .pickerStyle(.segmented)

                switch selectedChartTab {
                case .heartRate:
                    seriesLineChart(
                        points: telemetry.heartRatePoints,
                        seriesName: "Heart Rate",
                        unitLabel: "bpm",
                        color: TriTheme.healthPink
                    )
                case .hrZones:
                    hrZonesChart
                case .power:
                    seriesLineChart(
                        points: telemetry.powerPoints,
                        seriesName: "Power",
                        unitLabel: "W",
                        color: TriTheme.electricCyan
                    )
                case .speed:
                    speedOrPaceChart
                }
            }
        }
    }

    private func seriesLineChart(
        points: [WorkoutSeriesPoint],
        seriesName: String,
        unitLabel: String,
        color: Color
    ) -> some View {
        let vals = points.map(\.value)
        let minVal = vals.min() ?? 0
        let avgVal = vals.isEmpty ? 0 : vals.reduce(0, +) / Double(vals.count)
        let maxVal = vals.max() ?? 0
        let minX = points.first?.elapsedMinutes ?? 0
        let maxX = max(minX + 0.1, points.last?.elapsedMinutes ?? 1.0)

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 14) {
                miniStat(label: "MIN", value: "\(Int(minVal.rounded())) \(unitLabel)", color: .secondary)
                miniStat(label: "AVG", value: "\(Int(avgVal.rounded())) \(unitLabel)", color: color)
                miniStat(label: "MAX", value: "\(Int(maxVal.rounded())) \(unitLabel)", color: .white)
                Spacer()
            }

            Chart(points) { pt in
                AreaMark(
                    x: .value("Minutes", pt.elapsedMinutes),
                    y: .value(seriesName, pt.value)
                )
                .foregroundStyle(LinearGradient(colors: [color.opacity(0.36), .clear], startPoint: .top, endPoint: .bottom))

                LineMark(
                    x: .value("Minutes", pt.elapsedMinutes),
                    y: .value(seriesName, pt.value),
                    series: .value("Metric", seriesName)
                )
                .foregroundStyle(color)
                .lineStyle(StrokeStyle(lineWidth: 2))
            }
            .chartXScale(domain: minX...maxX)
            .chartXAxisLabel("Minutes")
            .frame(height: 205)
        }
    }

    private var speedOrPaceChart: some View {
        let displayPoints: [WorkoutSeriesPoint] = telemetry.speedPoints.map { pt in
            let dispSpeed = units.formatSpeed(metersPerSecond: pt.value)
            return WorkoutSeriesPoint(id: pt.id, elapsedMinutes: pt.elapsedMinutes, value: dispSpeed)
        }
        let vals = displayPoints.map(\.value)
        let avgVal = vals.isEmpty ? 0 : vals.reduce(0, +) / Double(vals.count)
        let maxVal = vals.max() ?? 0
        let minX = displayPoints.first?.elapsedMinutes ?? 0
        let maxX = max(minX + 0.1, displayPoints.last?.elapsedMinutes ?? 1.0)

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 14) {
                miniStat(label: "AVG", value: String(format: "%.1f %@", avgVal, units.speedSymbol), color: TriTheme.runEmerald)
                miniStat(label: "PEAK", value: String(format: "%.1f %@", maxVal, units.speedSymbol), color: .white)
                Spacer()
            }

            Chart(displayPoints) { pt in
                AreaMark(
                    x: .value("Minutes", pt.elapsedMinutes),
                    y: .value("Speed", pt.value)
                )
                .foregroundStyle(LinearGradient(colors: [TriTheme.runEmerald.opacity(0.36), .clear], startPoint: .top, endPoint: .bottom))

                LineMark(
                    x: .value("Minutes", pt.elapsedMinutes),
                    y: .value("Speed", pt.value),
                    series: .value("Metric", "Speed")
                )
                .foregroundStyle(TriTheme.runEmerald)
                .lineStyle(StrokeStyle(lineWidth: 2))
            }
            .chartXScale(domain: minX...maxX)
            .chartXAxisLabel("Minutes")
            .frame(height: 205)
        }
    }

    private var hrZonesChart: some View {
        VStack(alignment: .leading, spacing: 10) {
            Chart(hrZoneBuckets) { bucket in
                BarMark(
                    x: .value("Percent", bucket.fraction * 100.0),
                    y: .value("Zone", bucket.zone.shortCode)
                )
                .foregroundStyle(hrZoneColor(bucket.zone))
                .cornerRadius(6)
                .annotation(position: .trailing) {
                    Text("\(Int((bucket.fraction * 100).rounded()))% (\(formatShortDuration(bucket.seconds)))")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            .chartXScale(domain: 0...100)
            .chartXAxis(.hidden)
            .frame(height: 165)

            VStack(spacing: 5) {
                ForEach(hrZoneBuckets) { bucket in
                    HStack(spacing: 8) {
                        Circle()
                            .fill(hrZoneColor(bucket.zone))
                            .frame(width: 7, height: 7)
                        Text(bucket.zone.title)
                            .font(.caption2.bold())
                        Text(bucket.zone.bpmRange(maxHR: store.settings.maxHeartRate))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text("\(formatShortDuration(bucket.seconds)) • \(Int((bucket.fraction * 100).rounded()))%")
                            .font(.caption2.bold().monospacedDigit())
                    }
                }
            }
            .padding(.top, 2)
        }
    }

    private func miniStat(label: String, value: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label)
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(.secondary)
            Text(value)
                .font(.caption.bold().monospacedDigit())
                .foregroundStyle(color)
        }
    }

    private func hrZoneColor(_ zone: HeartRateZone) -> Color {
        switch zone {
        case .z1Recovery: return .gray
        case .z2Aerobic: return .blue
        case .z3Tempo: return TriTheme.runEmerald
        case .z4Threshold: return .orange
        case .z5Max: return TriTheme.healthPink
        }
    }

    private func formatShortDuration(_ sec: Double) -> String {
        let total = Int(sec.rounded())
        let m = total / 60
        let s = total % 60
        return m > 0 ? String(format: "%dm %02ds", m, s) : "\(s)s"
    }

    private func detailTile(label: String, value: String, accent: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(.system(size: 10, weight: .bold))
                .tracking(0.6)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Text(value)
                .font(.system(size: 20, weight: .heavy, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(accent)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(TriTheme.cardSurface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(TriTheme.cardBorder, lineWidth: 1))
    }
}

// MARK: - All Activity Scrollable Multi-Sport History View

public struct AllActivityView: View {
    @EnvironmentObject private var store: TriFlowStore
    @Query(sort: \SavedRideEntity.startDate, order: .reverse) private var savedRides: [SavedRideEntity]

    let initialSessions: [MultiSportSession]

    @State private var loadedHealthWorkouts: [MultiSportSession] = []
    @State private var selectedRange: ActivityTimeRange = .ninetyDays
    @State private var selectedDiscipline: TrainingDiscipline? = nil
    @State private var searchText: String = ""
    @State private var isLoading: Bool = false
    @State private var selectedActivity: MultiSportSession? = nil

    private enum ActivityTimeRange: String, CaseIterable, Identifiable {
        case thirtyDays = "30D"
        case ninetyDays = "90D"
        case oneYear = "1Y"
        case allTime = "All"

        var id: String { rawValue }

        var days: Int {
            switch self {
            case .thirtyDays: return 30
            case .ninetyDays: return 90
            case .oneYear: return 365
            case .allTime: return 3650
            }
        }

        var limit: Int? {
            switch self {
            case .thirtyDays: return 150
            case .ninetyDays: return 400
            case .oneYear: return 1000
            case .allTime: return nil
            }
        }
    }

    public init(initialSessions: [MultiSportSession] = []) {
        self.initialSessions = initialSessions
    }

    private var units: UnitSystem { store.settings.unitSystem }

    private var combinedSessions: [MultiSportSession] {
        var combined: [MultiSportSession] = loadedHealthWorkouts.isEmpty ? initialSessions : loadedHealthWorkouts
        combined += store.manualSessions
        let existingIDs = Set(combined.map(\.id))

        for ride in savedRides {
            if let hkIDStr = ride.healthKitWorkoutUUIDString,
               let hkID = UUID(uuidString: hkIDStr),
               existingIDs.contains(hkID) {
                continue
            }
            if existingIDs.contains(ride.id) { continue }
            let estimatedKcal = (Double(ride.averagePowerWatts) * ride.durationSeconds) / 1000.0
            combined.append(
                MultiSportSession(
                    id: ride.id,
                    discipline: .cycling,
                    title: ride.title,
                    startDate: ride.startDate,
                    durationSeconds: ride.durationSeconds,
                    distanceMeters: ride.distanceMeters,
                    activeCalories: estimatedKcal > 1 ? estimatedKcal : nil,
                    averagePowerWatts: ride.averagePowerWatts,
                    effortScore: ride.effortScore,
                    source: "TriFlow"
                )
            )
        }
        return MultiSportSession.deduplicated(combined)
    }

    private var availableDisciplines: [TrainingDiscipline] {
        let present = Set(combinedSessions.map(\.discipline))
        return TrainingDiscipline.allCases.filter { present.contains($0) }
    }

    private var filteredSessions: [MultiSportSession] {
        let cutoff = Calendar.current.date(byAdding: .day, value: -selectedRange.days, to: Date()) ?? .distantPast
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return combinedSessions.filter { s in
            if selectedRange != .allTime && s.startDate < cutoff { return false }
            if let disc = selectedDiscipline, s.discipline != disc { return false }
            if !q.isEmpty {
                let hay = "\(s.title) \(s.discipline.displayName) \(s.source)".lowercased()
                if !hay.contains(q) { return false }
            }
            return true
        }
    }

    private struct MonthGroup: Identifiable {
        let id: String
        let title: String
        let sessions: [MultiSportSession]
        let totalMinutes: Int
    }

    private var groupedByMonth: [MonthGroup] {
        let cal = Calendar.current
        var order: [String] = []
        var buckets: [String: (title: String, items: [MultiSportSession])] = [:]

        for s in filteredSessions {
            let comps = cal.dateComponents([.year, .month], from: s.startDate)
            let key = String(format: "%04d-%02d", comps.year ?? 2026, comps.month ?? 1)
            if buckets[key] == nil {
                order.append(key)
                let label = s.startDate.formatted(.dateTime.month(.wide).year())
                buckets[key] = (label, [])
            }
            buckets[key]?.items.append(s)
        }

        return order.compactMap { key in
            guard let entry = buckets[key] else { return nil }
            let mins = Int((entry.items.reduce(0.0) { $0 + $1.durationSeconds } / 60.0).rounded())
            return MonthGroup(id: key, title: entry.title, sessions: entry.items, totalMinutes: mins)
        }
    }

    public var body: some View {
        ScrollView(showsIndicators: false) {
            LazyVStack(alignment: .leading, spacing: 14) {
                // Timeframe selector
                Picker("Range", selection: $selectedRange) {
                    ForEach(ActivityTimeRange.allCases) { r in
                        Text(r.rawValue).tag(r)
                    }
                }
                .pickerStyle(.segmented)
                .onChange(of: selectedRange) { _, _ in
                    Task { await loadHistory() }
                }

                // Discipline filter pills
                if availableDisciplines.count > 1 {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            filterChip(title: "All (\(filteredSessions.count))", icon: nil, color: TriTheme.electricCyan, isSelected: selectedDiscipline == nil) {
                                withAnimation(.spring(response: 0.25)) { selectedDiscipline = nil }
                            }
                            ForEach(availableDisciplines) { disc in
                                filterChip(
                                    title: disc.displayName,
                                    icon: disc.systemImage,
                                    color: TriTheme.color(for: disc),
                                    isSelected: selectedDiscipline == disc
                                ) {
                                    withAnimation(.spring(response: 0.25)) {
                                        selectedDiscipline = (selectedDiscipline == disc) ? nil : disc
                                    }
                                }
                            }
                        }
                        .padding(.vertical, 1)
                    }
                }

                if isLoading && filteredSessions.isEmpty {
                    HStack {
                        Spacer()
                        ProgressView("Loading activities from Apple Health...")
                        Spacer()
                    }
                    .padding(.vertical, 36)
                } else if groupedByMonth.isEmpty {
                    TriGlassCard {
                        VStack(spacing: 8) {
                            Image(systemName: "figure.mixed.cardio")
                                .font(.title2)
                                .foregroundStyle(TriTheme.electricCyan)
                            Text("No Matching Activities")
                                .font(.subheadline.bold())
                            Text("Try widening the timeframe above or clearing the search/discipline filter.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                    }
                } else {
                    ForEach(groupedByMonth) { group in
                        let hrs = group.totalMinutes / 60
                        let rem = group.totalMinutes % 60
                        let durLabel = hrs > 0 ? "\(hrs)h \(rem)m" : "\(rem)m"

                        HStack {
                            Text(group.title.uppercased())
                                .font(.caption.bold())
                                .tracking(1.1)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text("\(group.sessions.count) session\(group.sessions.count == 1 ? "" : "s") • \(durLabel)")
                                .font(.caption2.bold())
                                .foregroundStyle(.tertiary)
                        }
                        .padding(.top, 6)

                        ForEach(group.sessions) { session in
                            activityCard(session)
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .background(TriTheme.heroBackground)
        .preferredColorScheme(.dark)
        .navigationTitle("All Activity")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .searchable(text: $searchText, prompt: "Search workouts, sports, or source")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    Task { await loadHistory() }
                } label: {
                    if isLoading {
                        ProgressView()
                    } else {
                        Image(systemName: "arrow.triangle.2.circlepath")
                    }
                }
                .disabled(isLoading)
            }
        }
        .sheet(item: $selectedActivity) { session in
            if let matchingRide = savedRides.first(where: { $0.id == session.id }),
               let record = matchingRide.decodeRecord() {
                RideSummarySheet(ride: record)
                    .environmentObject(store)
            } else {
                MultiSportActivityDetailSheet(session: session)
                    .environmentObject(store)
            }
        }
        .task {
            await loadHistory()
        }
    }

    private func loadHistory() async {
        guard store.healthKitService.isAvailableOnThisDevice else { return }
        isLoading = true
        defer { isLoading = false }
        if let workouts = try? await store.healthKitService.fetchRecentMultiSportWorkouts(
            days: selectedRange.days,
            limit: selectedRange.limit
        ) {
            loadedHealthWorkouts = workouts
        }
    }

    private func filterChip(title: String, icon: String?, color: Color, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let icon {
                    Image(systemName: icon)
                        .font(.system(size: 11, weight: .bold))
                }
                Text(title)
                    .font(.caption2.bold())
                    .lineLimit(1)
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .background(isSelected ? color : Color.white.opacity(0.08), in: Capsule())
            .foregroundStyle(isSelected ? .black : .white.opacity(0.85))
        }
        .buttonStyle(.plain)
    }

    private func activityCard(_ session: MultiSportSession) -> some View {
        let color = TriTheme.color(for: session.discipline)
        return TriGlassCard {
            HStack(spacing: 12) {
                Image(systemName: session.discipline.systemImage)
                    .font(.headline)
                    .foregroundStyle(color)
                    .frame(width: 38, height: 38)
                    .background(color.opacity(0.18), in: RoundedRectangle(cornerRadius: 11, style: .continuous))

                VStack(alignment: .leading, spacing: 5) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(session.title)
                            .font(.subheadline.bold())
                            .lineLimit(1)
                        Spacer(minLength: 4)
                        Text(session.startDate.formatted(.dateTime.month(.abbreviated).day().year()))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }

                    HStack(spacing: 10) {
                        Text("\(Int((session.durationSeconds / 60.0).rounded())) min")
                        if let dist = session.distanceMeters, dist > 10 {
                            if session.discipline == .swimming {
                                Text(units == .imperial ? "\(Int((dist * 1.09361).rounded())) yd" : "\(Int(dist.rounded())) m")
                            } else {
                                Text(String(format: "%.1f %@", units.formatDistance(meters: dist), units.distanceSymbol))
                            }
                        }
                        if let watts = session.averagePowerWatts {
                            Text("\(watts)W")
                        }
                        if let hr = session.averageHeartRateBPM {
                            Text("\(hr) bpm")
                        }
                        Spacer(minLength: 0)
                        if let effort = session.effortScore {
                            Text("Effort \(effort)/10")
                                .font(.caption2.bold())
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(TriTheme.coralOrange.opacity(0.18), in: Capsule())
                                .foregroundStyle(TriTheme.coralOrange)
                        }
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                }

                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            selectedActivity = session
        }
    }
}
