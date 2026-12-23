import Foundation
import TriCore

/// Deterministic launch-argument scene harness used strictly by automated Simulator visual-capture runs
/// (`xcrun simctl launch booted com.devonminor.triflow --visual-capture=<scene>`).
/// Never runs during normal user launches.
@MainActor
enum VisualCaptureHarness {
    static func applyIfRequested(to store: TriFlowStore) {
        guard let arg = ProcessInfo.processInfo.arguments.first(where: { $0.hasPrefix("--visual-capture=") }) else {
            return
        }
        let scene = String(arg.dropFirst("--visual-capture=".count))
        let now = Date()

        // Seed realistic athlete profile with Weight & FTP history + exact 196 W FTP
        var settings = AthleteSettings(
            hasCompletedOnboarding: scene != "onboarding",
            firstName: "Devon",
            lastName: "Minor",
            birthday: AthleteSettings.defaultBirthday(ageYears: 29),
            heightCm: 178.0,
            unitSystem: .imperial,
            language: .english,
            weightKg: 76.2,
            weightHistoryKg: [
                MetricHistoryPoint(date: now.addingTimeInterval(-86400 * 35), value: 78.4),
                MetricHistoryPoint(date: now.addingTimeInterval(-86400 * 24), value: 77.8),
                MetricHistoryPoint(date: now.addingTimeInterval(-86400 * 14), value: 77.1),
                MetricHistoryPoint(date: now.addingTimeInterval(-86400 * 5), value: 76.5),
                MetricHistoryPoint(date: now, value: 76.2)
            ],
            ftpWatts: 196,
            ftpHistoryWatts: [
                MetricHistoryPoint(date: now.addingTimeInterval(-86400 * 42), value: 182),
                MetricHistoryPoint(date: now.addingTimeInterval(-86400 * 28), value: 188),
                MetricHistoryPoint(date: now.addingTimeInterval(-86400 * 14), value: 192),
                MetricHistoryPoint(date: now, value: 196)
            ],
            maxHeartRate: 189,
            allowSimulatedTrainer: true
        )
        settings.weeklyTargets = WeeklyTrainingTargets(
            strengthSessionsPerWeek: 4,
            swimSessionsPerWeek: 3,
            runSessionsPerWeek: 3,
            bikeSessionsPerWeek: 2
        )
        store.settings = settings

        // Seed realistic multi-sport sessions including an intentional Apple Watch + Strava duplicate pair
        let rideStart = now.addingTimeInterval(-3600 * 6)
        store.manualSessions = [
            MultiSportSession(
                discipline: .cycling,
                title: "Prospect Park Threshold Intervals",
                startDate: rideStart,
                durationSeconds: 2700,
                distanceMeters: 22_400,
                activeCalories: 540,
                averagePowerWatts: 191,
                averageHeartRateBPM: 156,
                effortScore: 7,
                notes: "Held steady 196W on Zoo Hill repeats.",
                source: "Strava"
            ),
            MultiSportSession(
                discipline: .cycling,
                title: "Indoor Cycling",
                startDate: rideStart.addingTimeInterval(35), // Overlapping duplicate from Apple Watch
                durationSeconds: 2685,
                distanceMeters: 22_100,
                activeCalories: 530,
                averageHeartRateBPM: 158,
                effortScore: 7,
                source: "Apple Watch"
            ),
            MultiSportSession(
                discipline: .lifting,
                title: "Lower Body Strength & Core",
                startDate: now.addingTimeInterval(-86400 * 1.2),
                durationSeconds: 3000,
                activeCalories: 310,
                averageHeartRateBPM: 121,
                effortScore: 6,
                notes: "Squats 4x6, RDLs 3x8, single-leg step-ups.",
                source: "TriFlow"
            ),
            MultiSportSession(
                discipline: .swimming,
                title: "2000yd Endurance Pool Swim",
                startDate: now.addingTimeInterval(-86400 * 2.1),
                durationSeconds: 2400,
                distanceMeters: 1829,
                activeCalories: 460,
                averageHeartRateBPM: 141,
                effortScore: 6,
                notes: "4x400yd steady freestyle + 4x100yd pull buoy.",
                source: "Apple Watch"
            ),
            MultiSportSession(
                discipline: .running,
                title: "Prospect Park Tempo Run",
                startDate: now.addingTimeInterval(-86400 * 2.9),
                durationSeconds: 2280,
                distanceMeters: 8046,
                activeCalories: 520,
                averageHeartRateBPM: 159,
                effortScore: 7,
                notes: "Negative splits on final 2 miles.",
                source: "Apple Watch"
            )
        ]

        let cal = Calendar.current
        let yesterdayKey = CalendarDayKey.key(for: cal.date(byAdding: .day, value: -3, to: now) ?? now)
        let tomorrowKey = CalendarDayKey.key(for: cal.date(byAdding: .day, value: 1, to: now) ?? now)
        let plus3Key = CalendarDayKey.key(for: cal.date(byAdding: .day, value: 3, to: now) ?? now)
        let plus5Key = CalendarDayKey.key(for: cal.date(byAdding: .day, value: 5, to: now) ?? now)

        store.calendarDayStatuses = [
            yesterdayKey: CalendarDayStatus(dayKey: yesterdayKey, reasons: [.restDay], note: "Active recovery & stretching"),
            plus3Key: CalendarDayStatus(dayKey: plus3Key, reasons: [.vacation, .travelWork], note: "Out of town — no gym access")
        ]
        store.scheduledRaces = [
            ScheduledRace(
                dayKey: "2027-04-25",
                name: "Spring Target Race",
                category: .olympicTri,
                priority: "A",
                location: "Brooklyn, NY",
                goalTime: "2:25:00",
                notes: "A-priority target race!"
            )
        ]
        store.scheduledWorkouts = [
            ScheduledWorkout(
                dayKey: tomorrowKey,
                discipline: .running,
                title: "Threshold Cruise Intervals",
                plannedDurationMinutes: 45,
                targetIntensityLabel: "Z4 Threshold",
                notes: "Syncs directly to Apple Watch Workout app",
                sourceAI: "Claude",
                isIndoor: false,
                intervalBlocks: [
                    PlannedIntervalBlock(iterations: 1, steps: [
                        PlannedWorkoutStep(kind: .warmup, name: "Warm-up", goalType: .time, goalValue: 600, targetHRZone: 2)
                    ]),
                    PlannedIntervalBlock(iterations: 4, steps: [
                        PlannedWorkoutStep(kind: .work, name: "Tempo", goalType: .time, goalValue: 300, targetHRZone: 4),
                        PlannedWorkoutStep(kind: .recovery, name: "Jog", goalType: .time, goalValue: 120, targetHRZone: 2)
                    ]),
                    PlannedIntervalBlock(iterations: 1, steps: [
                        PlannedWorkoutStep(kind: .cooldown, name: "Cool-down", goalType: .time, goalValue: 420, targetHRZone: 1)
                    ])
                ]
            ),
            ScheduledWorkout(
                dayKey: tomorrowKey,
                discipline: .swimming,
                title: "Aerobic 100s Pool Set",
                plannedDurationMinutes: 40,
                targetIntensityLabel: "Z2–Z3 Pool",
                notes: "25 yd pool — syncs to Apple Watch",
                sourceAI: "Claude",
                isIndoor: true,
                plannedDistanceMeters: 1646,
                intervalBlocks: [
                    PlannedIntervalBlock(iterations: 1, steps: [
                        PlannedWorkoutStep(kind: .warmup, name: "Easy Free", goalType: .distance, goalValue: 365.76)
                    ]),
                    PlannedIntervalBlock(iterations: 10, steps: [
                        PlannedWorkoutStep(kind: .work, name: "Steady 100", goalType: .distance, goalValue: 91.44),
                        PlannedWorkoutStep(kind: .recovery, name: "Rest", goalType: .time, goalValue: 20)
                    ]),
                    PlannedIntervalBlock(iterations: 1, steps: [
                        PlannedWorkoutStep(kind: .cooldown, name: "Easy Pull", goalType: .distance, goalValue: 365.76)
                    ])
                ]
            ),
            ScheduledWorkout(
                dayKey: plus5Key,
                discipline: .cycling,
                title: "Sweet Spot 2×15m",
                plannedDurationMinutes: 50,
                targetPowerWatts: 176,
                targetIntensityLabel: "Z3–Z4 Sweet Spot",
                notes: "10m warmup, 2×15m @ 176W ERG, 5m spin",
                sourceAI: "Claude"
            )
        ]
        store.aiWriteHistory = [
            AIWriteRecord(
                source: "MCP • Claude",
                action: "schedule_workouts",
                summary: "Imported 3 workouts & 1 off-day from Claude",
                beforeSnapshot: CalendarStateSnapshot(
                    scheduledWorkouts: [],
                    calendarDayStatuses: [:],
                    scheduledRaces: store.scheduledRaces
                )
            )
        ]

        switch scene {
        case "onboarding":
            store.settings.hasCompletedOnboarding = false

        case "training":
            store.selectedTab = .dashboard

        case "spotify":
            store.selectedTab = .ride
            store.showSpotifySheet = true

        case "activity_detail":
            store.selectedTab = .dashboard
            if let runSession = store.manualSessions.first(where: { $0.discipline == .running }) {
                store.visualCaptureActivity = runSession
                store.visualCaptureTelemetry = makeSeededRunTelemetry()
            }

        case "day_planner":
            store.selectedTab = .dashboard
            store.visualCaptureDayKey = tomorrowKey

        case "ride_ready":
            store.selectedTab = .ride
            let prospect = RouteCourse.builtInCourses.first { $0.name.contains("Prospect Park") }
                ?? RouteCourse.builtInCourses.first!
            store.rideEngine.prepareRide(
                workout: StructuredWorkout.builtInLibrary.first,
                route: prospect,
                world: .liveMap3D
            )

        case "ride_virtual_climb":
            store.selectedTab = .ride
            let alpine = RouteCourse.builtInCourses.first { $0.name.contains("Col du TriFlow") }
                ?? RouteCourse.builtInCourses.first!
            store.rideEngine.manualERGTargetWatts = 215
            store.rideEngine.startRide(
                workout: nil,
                route: alpine,
                mode: .erg,
                world: .virtual3D
            )
            // Position rider directly onto a steep climb so uphill geometry & climb chevrons are prominent
            let climbDist = findSteepClimbDistance(in: alpine)
            let pt = alpine.point(atDistance: climbDist)
            store.rideEngine.telemetry.distanceMeters = climbDist
            store.rideEngine.telemetry.currentGradePercent = max(6.5, pt.gradePercent)
            store.rideEngine.telemetry.currentAltitudeMeters = pt.elevationMeters
            store.rideEngine.telemetry.instantPowerWatts = 215
            store.rideEngine.telemetry.threeSecondPowerWatts = 214
            store.rideEngine.telemetry.cadenceRPM = 86
            store.rideEngine.telemetry.speedMetersPerSecond = 6.2
            store.rideEngine.telemetry.chestHeartRateBPM = 161
            store.rideEngine.telemetry.watchHeartRateBPM = 159

        case "ride_live_park":
            store.selectedTab = .ride
            let prospect = RouteCourse.builtInCourses.first { $0.name.contains("Prospect Park") }
                ?? RouteCourse.builtInCourses.first!
            store.rideEngine.startRide(
                workout: nil,
                route: prospect,
                mode: .freeRide,
                world: .liveMap3D
            )
            store.rideEngine.telemetry.distanceMeters = 450
            store.rideEngine.telemetry.instantPowerWatts = 192
            store.rideEngine.telemetry.threeSecondPowerWatts = 191
            store.rideEngine.telemetry.cadenceRPM = 88
            store.rideEngine.telemetry.speedMetersPerSecond = 8.9
            store.rideEngine.telemetry.chestHeartRateBPM = 151
            store.rideEngine.telemetry.watchHeartRateBPM = 149

        case "ride_summary":
            store.selectedTab = .dashboard
            let samples = makeSampleSeries(count: 150, startDate: now.addingTimeInterval(-2700), ftp: 196)
            let stats = RideSummaryStats.compute(from: samples, ftpWatts: 196)
            store.pendingSummaryRide = RideRecord(
                title: "Sweet Spot Intervals • Col du TriFlow",
                startDate: now.addingTimeInterval(-2700),
                endDate: now,
                worldMode: .virtual3D,
                routeName: "Col du TriFlow (Virtual Alpine Climb)",
                workoutTitle: "2×15m Sweet Spot",
                stats: stats,
                effortScore: 7,
                notes: "Strong cadence up the 6% pitch!",
                samples: samples
            )

        case "settings":
            store.selectedTab = .settings

        default:
            break
        }
    }

    private static func makeSeededRunTelemetry() -> WorkoutTelemetryDetail {
        var hrPoints: [WorkoutSeriesPoint] = []
        var speedPoints: [WorkoutSeriesPoint] = []
        for i in 0..<80 {
            let mins = Double(i) * (38.0 / 79.0)
            let frac = Double(i) / 79.0
            let hr = 126.0 + frac * 46.0 + sin(Double(i) * 0.28) * 6.0
            let spd = 3.25 + frac * 0.55 + sin(Double(i) * 0.22) * 0.18
            hrPoints.append(WorkoutSeriesPoint(id: i, elapsedMinutes: mins, value: hr))
            speedPoints.append(WorkoutSeriesPoint(id: i, elapsedMinutes: mins, value: spd))
        }
        let prospect = RouteCourse.builtInCourses.first { $0.name.contains("Prospect Park") }
        let coords = (prospect?.points ?? []).map {
            WorkoutRouteCoordinate(latitude: $0.latitude, longitude: $0.longitude, altitudeMeters: $0.elevationMeters)
        }
        return WorkoutTelemetryDetail(
            heartRatePoints: hrPoints,
            powerPoints: [],
            speedPoints: speedPoints,
            routeCoordinates: coords
        )
    }

    private static func findSteepClimbDistance(in course: RouteCourse) -> Double {
        let total = max(500.0, course.totalDistanceMeters)
        var bestDist = min(1600.0, total * 0.3)
        var bestGrade = -10.0
        var d = 200.0
        while d < total - 350.0 {
            let g = course.point(atDistance: d).gradePercent
            if g > bestGrade {
                bestGrade = g
                bestDist = d
            }
            d += 120.0
        }
        return bestDist
    }

    private static func makeSampleSeries(count: Int, startDate: Date, ftp: Int) -> [RideSample] {
        var samples: [RideSample] = []
        var dist = 0.0
        var alt = 28.0
        for i in 0..<count {
            let frac = Double(i) / Double(max(1, count - 1))
            let target = (frac > 0.2 && frac < 0.8) ? Int(Double(ftp) * 0.94) : Int(Double(ftp) * 0.68)
            let power = target + Int(sin(Double(i) * 0.35) * 9.0)
            let speed = 8.4 + sin(Double(i) * 0.15) * 1.1
            dist += speed * 18.0
            let grade = 2.0 + sin(Double(i) * 0.12) * 3.8
            alt = max(12.0, alt + grade * 0.45)
            let chest = 132 + Int(frac * 28.0 + sin(Double(i) * 0.2) * 3.0)
            let watch = chest - 2 + (i % 3 == 0 ? 1 : 0)
            samples.append(
                RideSample(
                    elapsedSeconds: Double(i * 18),
                    timestamp: startDate.addingTimeInterval(Double(i * 18)),
                    powerWatts: power,
                    targetPowerWatts: target,
                    cadenceRPM: 86 + sin(Double(i) * 0.25) * 4.0,
                    speedMetersPerSecond: speed,
                    distanceMeters: dist,
                    altitudeMeters: alt,
                    gradePercent: grade,
                    chestHeartRateBPM: chest,
                    watchHeartRateBPM: watch
                )
            )
        }
        return samples
    }
}
