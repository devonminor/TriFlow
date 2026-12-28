import Foundation

/// Shared constants between the TriFlow app and the `TriFlowWidgets` WidgetKit extension.
public enum TriFlowWidgetConstants {
    public static let appGroupID = "group.com.devonminor.triflow"
    public static let snapshotFilename = "widget_snapshot.json"
    public static let todayPlanWidgetKind = "TriFlowTodayPlanWidget"
    public static let weeklyTriRingsWidgetKind = "TriFlowWeeklyTriRingsWidget"

    public static let deepLinkTodayURL = URL(string: "triflow://widget/today")!
    public static let deepLinkTrainingURL = URL(string: "triflow://widget/training")!
    public static let deepLinkRideURL = URL(string: "triflow://widget/ride")!
}

/// Compact race details displayed in Home Screen widgets (dynamically recomputes countdown across midnight).
public struct WidgetRacePulse: Codable, Equatable, Sendable {
    public var id: UUID
    public var name: String
    public var dayKey: String
    public var priority: String
    public var category: RaceCategory
    public var goalTime: String
    public var targetPaceLabel: String?
    public var checklistDone: Int
    public var checklistTotal: Int

    public init(
        id: UUID,
        name: String,
        dayKey: String,
        priority: String,
        category: RaceCategory,
        goalTime: String,
        targetPaceLabel: String?,
        checklistDone: Int,
        checklistTotal: Int
    ) {
        self.id = id
        self.name = name
        self.dayKey = dayKey
        self.priority = priority
        self.category = category
        self.goalTime = goalTime
        self.targetPaceLabel = targetPaceLabel
        self.checklistDone = checklistDone
        self.checklistTotal = checklistTotal
    }

    public var date: Date {
        CalendarDayKey.date(from: dayKey) ?? Date()
    }

    public func daysUntil(from referenceDate: Date = Date(), calendar: Calendar = .current) -> Int {
        let startRef = calendar.startOfDay(for: referenceDate)
        let startRace = calendar.startOfDay(for: date)
        return calendar.dateComponents([.day], from: startRef, to: startRace).day ?? 0
    }

    public func formattedCountdown(
        format: RaceCountdownFormat,
        from referenceDate: Date = Date(),
        calendar: Calendar = .current
    ) -> String {
        format.formattedCompact(from: referenceDate, to: date, calendar: calendar)
    }

    public func phaseLabel(from referenceDate: Date = Date(), calendar: Calendar = .current) -> String {
        let days = daysUntil(from: referenceDate, calendar: calendar)
        if days < 0 { return "Done" }
        if days == 0 { return "Race Day!" }
        if days <= 7 { return "Race Week" }
        if days <= 21 { return "Taper" }
        if days <= 49 { return "Peak" }
        if days <= 98 { return "Build" }
        return "Base"
    }
}

/// Compact representation of a scheduled session for widget display.
public struct WidgetPlannedSession: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var dayKey: String
    public var discipline: TrainingDiscipline
    public var title: String
    public var durationMinutes: Int
    public var isIndoor: Bool
    public var isCompleted: Bool

    public init(
        id: UUID,
        dayKey: String,
        discipline: TrainingDiscipline,
        title: String,
        durationMinutes: Int,
        isIndoor: Bool,
        isCompleted: Bool
    ) {
        self.id = id
        self.dayKey = dayKey
        self.discipline = discipline
        self.title = title
        self.durationMinutes = durationMinutes
        self.isIndoor = isIndoor
        self.isCompleted = isCompleted
    }
}

/// Per-discipline weekly completion vs. weekly target.
public struct WidgetDisciplineProgress: Codable, Equatable, Identifiable, Sendable {
    public var discipline: TrainingDiscipline
    public var completed: Int
    public var target: Int

    public var id: String { discipline.rawValue }

    public var progressFraction: Double {
        guard target > 0 else { return completed > 0 ? 1.0 : 0.0 }
        return min(1.0, Double(completed) / Double(target))
    }

    public init(discipline: TrainingDiscipline, completed: Int, target: Int) {
        self.discipline = discipline
        self.completed = max(0, completed)
        self.target = max(0, target)
    }
}

/// Single day status in the Mon–Sun weekly dot strip.
public struct WidgetWeekDayDot: Codable, Equatable, Identifiable, Sendable {
    public enum Status: String, Codable, Equatable, Sendable {
        case completed
        case offDay
        case planned
        case open
    }

    /// Individual workout slice within a day's dot (used to render halves, thirds, quarters, etc.).
    public struct Slice: Codable, Equatable, Sendable {
        public var accentHex: String
        public var isCompleted: Bool

        public init(accentHex: String, isCompleted: Bool) {
            self.accentHex = accentHex
            self.isCompleted = isCompleted
        }
    }

    public var dayKey: String
    public var weekdayInitial: String
    public var status: Status
    /// Discipline or off-day accent color hex so each Mon–Sun dot reflects the actual sport scheduled/completed.
    public var accentHex: String?
    /// Per-workout slices for the day (when 2+ workouts exist, renders as colored halves/thirds/quarters where only completed slices are shaded).
    public var slices: [Slice]

    public var id: String { dayKey }

    public init(
        dayKey: String,
        weekdayInitial: String,
        status: Status,
        accentHex: String? = nil,
        slices: [Slice] = []
    ) {
        self.dayKey = dayKey
        self.weekdayInitial = weekdayInitial
        self.status = status
        self.accentHex = accentHex
        self.slices = slices
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.dayKey = try c.decode(String.self, forKey: .dayKey)
        self.weekdayInitial = try c.decode(String.self, forKey: .weekdayInitial)
        self.status = try c.decode(Status.self, forKey: .status)
        self.accentHex = try c.decodeIfPresent(String.self, forKey: .accentHex)
        self.slices = try c.decodeIfPresent([Slice].self, forKey: .slices) ?? []
    }
}

/// Shared Codable snapshot written to the App Group container (`group.com.devonminor.triflow`)
/// and consumed by TriFlow's 2x2 Home Screen widgets.
public struct WidgetSnapshot: Codable, Equatable, Sendable {
    public var generatedAt: Date
    public var unitSystem: UnitSystem
    public var raceCountdownFormat: RaceCountdownFormat
    public var todayWeather: WorkoutWeatherInfo?
    public var nextRace: WidgetRacePulse?
    public var scheduledWorkouts: [WidgetPlannedSession]
    public var dayStatuses: [CalendarDayStatus]
    public var coreDisciplines: [WidgetDisciplineProgress]
    public var supportSessionsCompleted: Int
    public var weeklyTotalCompleted: Int
    public var weeklyTotalGoal: Int
    public var weekDays: [WidgetWeekDayDot]

    public init(
        generatedAt: Date = Date(),
        unitSystem: UnitSystem = .imperial,
        raceCountdownFormat: RaceCountdownFormat = .days,
        todayWeather: WorkoutWeatherInfo? = nil,
        nextRace: WidgetRacePulse? = nil,
        scheduledWorkouts: [WidgetPlannedSession] = [],
        dayStatuses: [CalendarDayStatus] = [],
        coreDisciplines: [WidgetDisciplineProgress] = [],
        supportSessionsCompleted: Int = 0,
        weeklyTotalCompleted: Int = 0,
        weeklyTotalGoal: Int = 0,
        weekDays: [WidgetWeekDayDot] = []
    ) {
        self.generatedAt = generatedAt
        self.unitSystem = unitSystem
        self.raceCountdownFormat = raceCountdownFormat
        self.todayWeather = todayWeather
        self.nextRace = nextRace
        self.scheduledWorkouts = scheduledWorkouts
        self.dayStatuses = dayStatuses
        self.coreDisciplines = coreDisciplines
        self.supportSessionsCompleted = supportSessionsCompleted
        self.weeklyTotalCompleted = max(0, weeklyTotalCompleted)
        self.weeklyTotalGoal = max(0, weeklyTotalGoal)
        self.weekDays = weekDays
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.generatedAt = try c.decodeIfPresent(Date.self, forKey: .generatedAt) ?? Date()
        self.unitSystem = try c.decodeIfPresent(UnitSystem.self, forKey: .unitSystem) ?? .imperial
        self.raceCountdownFormat = try c.decodeIfPresent(RaceCountdownFormat.self, forKey: .raceCountdownFormat) ?? .days
        self.todayWeather = try c.decodeIfPresent(WorkoutWeatherInfo.self, forKey: .todayWeather)
        self.nextRace = try c.decodeIfPresent(WidgetRacePulse.self, forKey: .nextRace)
        self.scheduledWorkouts = try c.decodeIfPresent([WidgetPlannedSession].self, forKey: .scheduledWorkouts) ?? []
        self.dayStatuses = try c.decodeIfPresent([CalendarDayStatus].self, forKey: .dayStatuses) ?? []
        self.coreDisciplines = try c.decodeIfPresent([WidgetDisciplineProgress].self, forKey: .coreDisciplines) ?? []
        self.supportSessionsCompleted = try c.decodeIfPresent(Int.self, forKey: .supportSessionsCompleted) ?? 0
        self.weeklyTotalCompleted = max(0, try c.decodeIfPresent(Int.self, forKey: .weeklyTotalCompleted) ?? 0)
        self.weeklyTotalGoal = max(0, try c.decodeIfPresent(Int.self, forKey: .weeklyTotalGoal) ?? 0)
        self.weekDays = try c.decodeIfPresent([WidgetWeekDayDot].self, forKey: .weekDays) ?? []
    }

    public var weeklyCompletionFraction: Double {
        guard weeklyTotalGoal > 0 else { return weeklyTotalCompleted > 0 ? 1.0 : 0.0 }
        return min(1.0, Double(weeklyTotalCompleted) / Double(weeklyTotalGoal))
    }

    public func workouts(on referenceDate: Date, calendar: Calendar = .current) -> [WidgetPlannedSession] {
        let key = CalendarDayKey.key(for: referenceDate, calendar: calendar)
        return scheduledWorkouts.filter { $0.dayKey == key }
    }

    public func dayStatus(on referenceDate: Date, calendar: Calendar = .current) -> CalendarDayStatus? {
        let key = CalendarDayKey.key(for: referenceDate, calendar: calendar)
        return dayStatuses.first { $0.dayKey == key }
    }

    /// Returns the next incomplete scheduled workout on or after `referenceDate`.
    /// When `excludeToday` is true, returns the first upcoming workout strictly after `referenceDate`.
    public func nextUpcomingWorkout(
        from referenceDate: Date = Date(),
        excludeToday: Bool = false,
        calendar: Calendar = .current
    ) -> WidgetPlannedSession? {
        let todayKey = CalendarDayKey.key(for: referenceDate, calendar: calendar)
        return scheduledWorkouts
            .filter { !$0.isCompleted && (excludeToday ? $0.dayKey > todayKey : $0.dayKey >= todayKey) }
            .sorted { a, b in
                if a.dayKey != b.dayKey { return a.dayKey < b.dayKey }
                return a.title < b.title
            }
            .first
    }

    /// Builds a fresh multi-source `WidgetSnapshot` from live TriFlow app state.
    public static func build(
        settings: AthleteSettings,
        completedSessions: [MultiSportSession],
        scheduledWorkouts: [ScheduledWorkout],
        dayStatuses: [String: CalendarDayStatus],
        scheduledRaces: [ScheduledRace],
        todayWeather: WorkoutWeatherInfo?,
        referenceDate: Date = Date(),
        calendar: Calendar = .current
    ) -> WidgetSnapshot {
        var mondayCal = calendar
        mondayCal.firstWeekday = 2 // Monday-first training week

        let startOfToday = mondayCal.startOfDay(for: referenceDate)
        let todayKey = CalendarDayKey.key(for: startOfToday, calendar: mondayCal)

        // Compute Monday...Sunday interval for the current training week
        let weekday = mondayCal.component(.weekday, from: startOfToday)
        let daysFromMonday = (weekday + 5) % 7 // Mon=0 ... Sun=6
        let weekStart = mondayCal.date(byAdding: .day, value: -daysFromMonday, to: startOfToday) ?? startOfToday
        let weekEndExclusive = mondayCal.date(byAdding: .day, value: 7, to: weekStart) ?? startOfToday
        let weekEndInclusive = mondayCal.date(byAdding: .day, value: 6, to: weekStart) ?? startOfToday
        let weekStartKey = CalendarDayKey.key(for: weekStart, calendar: mondayCal)
        let weekEndKey = CalendarDayKey.key(for: weekEndInclusive, calendar: mondayCal)

        // Deduplicated completed sessions and scheduled workouts in current Mon–Sun week
        let thisWeekCompleted = completedSessions.filter { session in
            session.startDate >= weekStart && session.startDate < weekEndExclusive
        }
        let thisWeekScheduled = scheduledWorkouts.filter { workout in
            workout.dayKey >= weekStartKey && workout.dayKey <= weekEndKey
        }

        // Core 4 progress (Bike, Run, Swim, Strength): completed / scheduled this week
        let canonicalCoreOrder: [TrainingDiscipline] = [.cycling, .running, .swimming, .lifting]
        let coreProgress: [WidgetDisciplineProgress] = canonicalCoreOrder.map { disc in
            let logged = thisWeekCompleted.filter { $0.discipline == disc }.count
            let checkedOff = thisWeekScheduled.filter { $0.discipline == disc && $0.isCompleted }.count
            let done = max(logged, checkedOff)
            let scheduledCount = thisWeekScheduled.filter { $0.discipline == disc }.count
            return WidgetDisciplineProgress(discipline: disc, completed: done, target: scheduledCount)
        }

        let enabledSupport = Set(settings.weeklyTargets.enabledSupportDisciplines)
        let supportDisciplinesThisWeek = Set(
            thisWeekCompleted.filter { !$0.discipline.isCoreTriathlon }.map(\.discipline)
        ).union(
            thisWeekScheduled.filter { !$0.discipline.isCoreTriathlon }.map(\.discipline)
        )
        let supportDone = supportDisciplinesThisWeek
            .filter { disc in
                enabledSupport.contains(disc) || thisWeekScheduled.contains(where: { $0.discipline == disc })
            }
            .reduce(0) { acc, disc in
                let logged = thisWeekCompleted.filter { $0.discipline == disc }.count
                let checkedOff = thisWeekScheduled.filter { $0.discipline == disc && $0.isCompleted }.count
                return acc + max(logged, checkedOff)
            }

        let allDisciplinesThisWeek = Set(thisWeekCompleted.map(\.discipline)).union(thisWeekScheduled.map(\.discipline))
        let totalCompleted = allDisciplinesThisWeek.reduce(0) { acc, disc in
            let logged = thisWeekCompleted.filter { $0.discipline == disc }.count
            let checkedOff = thisWeekScheduled.filter { $0.discipline == disc && $0.isCompleted }.count
            return acc + max(logged, checkedOff)
        }
        let totalScheduled = thisWeekScheduled.count

        // 7-day Mon–Sun dot strip with per-workout slices colored by each discipline (or off-day reason)
        var completedByDay: [String: [MultiSportSession]] = [:]
        for session in thisWeekCompleted.sorted(by: { $0.startDate < $1.startDate }) {
            let key = CalendarDayKey.key(for: session.startDate, calendar: mondayCal)
            completedByDay[key, default: []].append(session)
        }
        var scheduledByDay: [String: [ScheduledWorkout]] = [:]
        for workout in thisWeekScheduled {
            scheduledByDay[workout.dayKey, default: []].append(workout)
        }
        for key in scheduledByDay.keys {
            scheduledByDay[key]?.sort { a, b in
                if a.discipline.rawValue != b.discipline.rawValue {
                    return a.discipline.rawValue < b.discipline.rawValue
                }
                return a.title < b.title
            }
        }

        let initials = ["M", "T", "W", "T", "F", "S", "S"]
        let weekDots: [WidgetWeekDayDot] = (0..<7).map { offset in
            let d = mondayCal.date(byAdding: .day, value: offset, to: weekStart) ?? weekStart
            let key = CalendarDayKey.key(for: d, calendar: mondayCal)

            var remainingCompleted = completedByDay[key] ?? []
            let dayScheduled = scheduledByDay[key] ?? []
            var slices: [WidgetWeekDayDot.Slice] = []

            for workout in dayScheduled {
                if workout.isCompleted {
                    if let matchIdx = remainingCompleted.firstIndex(where: { $0.discipline == workout.discipline }) {
                        remainingCompleted.remove(at: matchIdx)
                    }
                    slices.append(WidgetWeekDayDot.Slice(accentHex: workout.discipline.accentHex, isCompleted: true))
                } else if let matchIdx = remainingCompleted.firstIndex(where: { $0.discipline == workout.discipline }) {
                    remainingCompleted.remove(at: matchIdx)
                    slices.append(WidgetWeekDayDot.Slice(accentHex: workout.discipline.accentHex, isCompleted: true))
                } else {
                    slices.append(WidgetWeekDayDot.Slice(accentHex: workout.discipline.accentHex, isCompleted: false))
                }
            }
            for extraSession in remainingCompleted {
                slices.append(WidgetWeekDayDot.Slice(accentHex: extraSession.discipline.accentHex, isCompleted: true))
            }

            let offDayStatus = dayStatuses[key].flatMap { st -> CalendarDayStatus? in
                (!st.reasons.isEmpty || !st.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) ? st : nil
            }
            let hasAnyCompleted = slices.contains(where: \.isCompleted)

            let status: WidgetWeekDayDot.Status
            let accentHex: String?
            let finalSlices: [WidgetWeekDayDot.Slice]

            if !hasAnyCompleted, let st = offDayStatus {
                status = .offDay
                accentHex = st.reasons.first?.badgeHexColor ?? "#F97316"
                finalSlices = []
            } else if !slices.isEmpty {
                status = hasAnyCompleted ? .completed : .planned
                accentHex = slices.first(where: \.isCompleted)?.accentHex ?? slices.first?.accentHex
                finalSlices = slices
            } else {
                status = .open
                accentHex = nil
                finalSlices = []
            }

            return WidgetWeekDayDot(
                dayKey: key,
                weekdayInitial: initials[offset],
                status: status,
                accentHex: accentHex,
                slices: finalSlices
            )
        }

        // Next upcoming race (including race day)
        let upcomingRace = scheduledRaces
            .filter { $0.dayKey >= todayKey }
            .sorted { $0.dayKey < $1.dayKey }
            .first

        let racePulse: WidgetRacePulse? = upcomingRace.map { race in
            let items = race.effectiveChecklist
            let doneCount = items.filter { $0.isDone }.count
            return WidgetRacePulse(
                id: race.id,
                name: race.name,
                dayKey: race.dayKey,
                priority: race.priority,
                category: race.category,
                goalTime: race.goalTime,
                targetPaceLabel: race.category.targetPaceLabel(goalTime: race.goalTime, unitSystem: settings.unitSystem),
                checklistDone: doneCount,
                checklistTotal: items.count
            )
        }

        // Window of scheduled workouts (today through +21 days) so midnight rollover works automatically
        let horizonDate = mondayCal.date(byAdding: .day, value: 21, to: startOfToday) ?? startOfToday
        let horizonKey = CalendarDayKey.key(for: horizonDate, calendar: mondayCal)
        let upcomingSessions: [WidgetPlannedSession] = scheduledWorkouts
            .filter { $0.dayKey >= todayKey && $0.dayKey <= horizonKey }
            .sorted { a, b in
                if a.dayKey != b.dayKey { return a.dayKey < b.dayKey }
                return a.title < b.title
            }
            .prefix(24)
            .map { w in
                WidgetPlannedSession(
                    id: w.id,
                    dayKey: w.dayKey,
                    discipline: w.discipline,
                    title: w.title,
                    durationMinutes: w.plannedDurationMinutes,
                    isIndoor: w.effectiveIsIndoor,
                    isCompleted: w.isCompleted
                )
            }

        let relevantStatuses: [CalendarDayStatus] = dayStatuses.values
            .filter { $0.dayKey >= todayKey && $0.dayKey <= horizonKey }
            .sorted { $0.dayKey < $1.dayKey }

        return WidgetSnapshot(
            generatedAt: referenceDate,
            unitSystem: settings.unitSystem,
            raceCountdownFormat: settings.raceCountdownFormat,
            todayWeather: todayWeather,
            nextRace: racePulse,
            scheduledWorkouts: upcomingSessions,
            dayStatuses: relevantStatuses,
            coreDisciplines: coreProgress,
            supportSessionsCompleted: supportDone,
            weeklyTotalCompleted: totalCompleted,
            weeklyTotalGoal: totalScheduled,
            weekDays: weekDots
        )
    }

    /// Rich preview snapshot for iOS Widget Gallery and SwiftUI Previews.
    public static func previewSample(referenceDate: Date = Date()) -> WidgetSnapshot {
        let cal = Calendar.current
        let todayKey = CalendarDayKey.key(for: referenceDate, calendar: cal)
        let tomorrowDate = cal.date(byAdding: .day, value: 1, to: referenceDate) ?? referenceDate
        let tomorrowKey = CalendarDayKey.key(for: tomorrowDate, calendar: cal)
        let raceDate = cal.date(byAdding: .day, value: 118, to: referenceDate) ?? referenceDate
        let raceKey = CalendarDayKey.key(for: raceDate, calendar: cal)

        let initials = ["M", "T", "W", "T", "F", "S", "S"]
        let statuses: [WidgetWeekDayDot.Status] = [.completed, .completed, .completed, .planned, .planned, .open, .open]
        let sampleSlices: [[WidgetWeekDayDot.Slice]] = [
            [WidgetWeekDayDot.Slice(accentHex: TrainingDiscipline.cycling.accentHex, isCompleted: true)],
            [
                WidgetWeekDayDot.Slice(accentHex: TrainingDiscipline.running.accentHex, isCompleted: true),
                WidgetWeekDayDot.Slice(accentHex: TrainingDiscipline.lifting.accentHex, isCompleted: true)
            ],
            [
                WidgetWeekDayDot.Slice(accentHex: TrainingDiscipline.swimming.accentHex, isCompleted: true),
                WidgetWeekDayDot.Slice(accentHex: TrainingDiscipline.cycling.accentHex, isCompleted: false),
                WidgetWeekDayDot.Slice(accentHex: TrainingDiscipline.running.accentHex, isCompleted: false)
            ],
            [
                WidgetWeekDayDot.Slice(accentHex: TrainingDiscipline.lifting.accentHex, isCompleted: false),
                WidgetWeekDayDot.Slice(accentHex: TrainingDiscipline.running.accentHex, isCompleted: false)
            ],
            [WidgetWeekDayDot.Slice(accentHex: TrainingDiscipline.cycling.accentHex, isCompleted: false)],
            [],
            []
        ]
        let dots = (0..<7).map { idx -> WidgetWeekDayDot in
            let d = cal.date(byAdding: .day, value: idx - 2, to: referenceDate) ?? referenceDate
            let slices = sampleSlices[idx]
            return WidgetWeekDayDot(
                dayKey: CalendarDayKey.key(for: d, calendar: cal),
                weekdayInitial: initials[idx],
                status: statuses[idx],
                accentHex: slices.first?.accentHex,
                slices: slices
            )
        }

        return WidgetSnapshot(
            generatedAt: referenceDate,
            unitSystem: .imperial,
            todayWeather: WorkoutWeatherInfo(
                temperatureCelsius: 11.0,
                tempHighCelsius: 13.0,
                tempLowCelsius: 7.0,
                windSpeedKph: 14.0,
                precipitationChancePercent: 10,
                conditionText: "Mostly Clear",
                conditionSymbol: "sun.max.fill",
                sourceLabel: "Outdoor Forecast"
            ),
            nextRace: WidgetRacePulse(
                id: UUID(),
                name: "NYCRuns Half Marathon",
                dayKey: raceKey,
                priority: "A",
                category: .halfMarathon,
                goalTime: "Sub 2:00",
                targetPaceLabel: "9:09 /mi",
                checklistDone: 4,
                checklistTotal: 7
            ),
            scheduledWorkouts: [
                WidgetPlannedSession(
                    id: UUID(),
                    dayKey: todayKey,
                    discipline: .cycling,
                    title: "Sweet Spot 3x12",
                    durationMinutes: 60,
                    isIndoor: true,
                    isCompleted: false
                ),
                WidgetPlannedSession(
                    id: UUID(),
                    dayKey: tomorrowKey,
                    discipline: .running,
                    title: "Tempo Run 5 mi",
                    durationMinutes: 45,
                    isIndoor: false,
                    isCompleted: false
                )
            ],
            dayStatuses: [],
            coreDisciplines: [
                WidgetDisciplineProgress(discipline: .cycling, completed: 1, target: 2),
                WidgetDisciplineProgress(discipline: .running, completed: 2, target: 3),
                WidgetDisciplineProgress(discipline: .swimming, completed: 1, target: 3),
                WidgetDisciplineProgress(discipline: .lifting, completed: 3, target: 4)
            ],
            supportSessionsCompleted: 2,
            weeklyTotalCompleted: 9,
            weeklyTotalGoal: 12,
            weekDays: dots
        )
    }
}
