import SwiftUI
import WidgetKit
import TriCore

/// 2x2 (`systemSmall`) Home Screen widget combining Today's scheduled workouts / off-day status,
/// local weather forecast, upcoming Race Pulse countdown, and weekly Mon–Sun completion strip.
struct TodayPlanWidget: Widget {
    let kind: String = TriFlowWidgetConstants.todayPlanWidgetKind

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: TriFlowWidgetProvider()) { entry in
            TodayPlanWidgetView(entry: entry)
                .containerBackground(for: .widget) {
                    LinearGradient(
                        colors: [WidgetPalette.bgTop, WidgetPalette.bgBottom],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                }
        }
        .configurationDisplayName("Today's Plan & Race Pulse")
        .description("See today's workout, local weather, race countdown, and weekly progress in a 2×2 tile.")
        .supportedFamilies([.systemSmall])
    }
}

private struct TodayPlanWidgetView: View {
    let entry: TriFlowWidgetEntry

    private var snapshot: WidgetSnapshot { entry.snapshot }
    private var todayKey: String { CalendarDayKey.key(for: entry.date) }
    private var todayWorkouts: [WidgetPlannedSession] { snapshot.workouts(on: entry.date) }
    private var todayStatus: CalendarDayStatus? { snapshot.dayStatus(on: entry.date) }
    private var primaryTodayWorkout: WidgetPlannedSession? {
        todayWorkouts.first(where: { !$0.isCompleted }) ?? todayWorkouts.first
    }
    private var nextAfterToday: WidgetPlannedSession? {
        snapshot.nextUpcomingWorkout(from: entry.date, excludeToday: true)
    }

    private var tapURL: URL {
        if let workout = primaryTodayWorkout, workout.discipline == .cycling, !workout.isCompleted {
            return TriFlowWidgetConstants.deepLinkRideURL
        }
        return TriFlowWidgetConstants.deepLinkTodayURL
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            // Top bar: Date + Weather pill + Race countdown pill
            HStack(spacing: 4) {
                Text(entry.date.formatted(.dateTime.weekday(.abbreviated).day()).uppercased())
                    .font(.system(size: 10, weight: .black, design: .rounded))
                    .foregroundStyle(.white.opacity(0.85))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)

                if let weather = snapshot.todayWeather {
                    HStack(spacing: 2) {
                        Image(systemName: weather.conditionSymbol)
                            .symbolRenderingMode(.multicolor)
                            .font(.system(size: 9))
                        Text(weather.formattedTemperature(unitSystem: snapshot.unitSystem))
                            .font(.system(size: 9, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(.white.opacity(0.92))
                    }
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(Color.white.opacity(0.10), in: Capsule())
                    .lineLimit(1)
                }

                Spacer(minLength: 2)

                if let race = snapshot.nextRace {
                    let days = max(0, race.daysUntil(from: entry.date))
                    HStack(spacing: 2) {
                        Image(systemName: "flag.checkered")
                            .font(.system(size: 8, weight: .bold))
                        Text(days == 0 ? "GO" : "\(days)d")
                            .font(.system(size: 9, weight: .black, design: .rounded).monospacedDigit())
                    }
                    .foregroundStyle(.black)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(WidgetPalette.raceGold, in: Capsule())
                    .lineLimit(1)
                }
            }

            // Center hero: Today's scheduled workout, off-day marker, or open-day / race info
            centerContent
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)

            // Bottom multi-source strip: Weekly adherence + Race detail + Mon–Sun dots
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 4) {
                    if let race = snapshot.nextRace {
                        Text("\(race.priority) • \(race.name)")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(WidgetPalette.raceGold.opacity(0.92))
                            .lineLimit(1)
                    } else {
                        Text("Week")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(.white.opacity(0.60))
                    }
                    Spacer(minLength: 2)
                    Text("\(snapshot.weeklyTotalCompleted)/\(snapshot.weeklyTotalGoal)")
                        .font(.system(size: 9, weight: .black, design: .rounded).monospacedDigit())
                        .foregroundStyle(WidgetPalette.electricCyan)
                }

                // 7-day Mon–Sun dot strip
                HStack(spacing: 0) {
                    ForEach(snapshot.weekDays) { day in
                        let isToday = (day.dayKey == todayKey)
                        VStack(spacing: 2) {
                            Circle()
                                .fill(dotFill(for: day.status))
                                .overlay(
                                    Circle()
                                        .stroke(
                                            isToday ? Color.white : dotStroke(for: day.status),
                                            lineWidth: isToday ? 1.4 : 0.8
                                        )
                                )
                                .frame(width: 7, height: 7)
                            Text(day.weekdayInitial)
                                .font(.system(size: 7, weight: isToday ? .black : .semibold))
                                .foregroundStyle(isToday ? .white : .white.opacity(0.45))
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
            }
        }
        .widgetURL(tapURL)
    }

    @ViewBuilder
    private var centerContent: some View {
        if let workout = primaryTodayWorkout {
            let accent = WidgetPalette.color(for: workout.discipline)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 5) {
                    Image(systemName: workout.discipline.systemImage)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(accent)
                        .frame(width: 22, height: 22)
                        .background(accent.opacity(0.20), in: RoundedRectangle(cornerRadius: 6, style: .continuous))

                    VStack(alignment: .leading, spacing: 1) {
                        Text(workout.isCompleted ? "DONE TODAY" : workout.discipline.shortName.uppercased())
                            .font(.system(size: 8, weight: .black))
                            .foregroundStyle(workout.isCompleted ? WidgetPalette.runEmerald : accent)
                        Text("\(workout.durationMinutes)m • \(workout.isIndoor ? "Indoor" : "Outdoor")")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.68))
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }

                Text(workout.title)
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)

                if todayWorkouts.count > 1 {
                    Text("+\(todayWorkouts.count - 1) more today")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(WidgetPalette.electricCyan)
                }
            }
        } else if let status = todayStatus, (!status.reasons.isEmpty || !status.note.isEmpty) {
            let primaryReason = status.reasons.first
            let badgeColor = primaryReason.map { WidgetPalette.color(hex: $0.badgeHexColor) } ?? .orange
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 5) {
                    Image(systemName: primaryReason?.systemImage ?? "moon.zzz.fill")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(badgeColor)
                        .frame(width: 22, height: 22)
                        .background(badgeColor.opacity(0.20), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    Text("OFF DAY")
                        .font(.system(size: 9, weight: .black))
                        .foregroundStyle(badgeColor)
                }

                Text(status.reasons.isEmpty ? status.note : status.reasons.map(\.shortLabel).joined(separator: " + "))
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(1)

                if let next = nextAfterToday {
                    Text("Next: \(WidgetPalette.shortDayPrefix(for: next.dayKey, relativeTo: entry.date)) • \(next.title)")
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(.white.opacity(0.68))
                        .lineLimit(1)
                }
            }
        } else if let next = nextAfterToday {
            let accent = WidgetPalette.color(for: next.discipline)
            VStack(alignment: .leading, spacing: 4) {
                Text("OPEN TODAY • NEXT UP")
                    .font(.system(size: 8, weight: .black))
                    .foregroundStyle(WidgetPalette.electricCyan)

                HStack(spacing: 5) {
                    Image(systemName: next.discipline.systemImage)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(accent)
                    Text(next.title)
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .lineLimit(2)
                        .minimumScaleFactor(0.85)
                }

                Text("\(WidgetPalette.shortDayPrefix(for: next.dayKey, relativeTo: entry.date)) • \(next.durationMinutes)m \(next.isIndoor ? "Indoor" : "Outdoor")")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.65))
                    .lineLimit(1)
            }
        } else if let race = snapshot.nextRace {
            VStack(alignment: .leading, spacing: 3) {
                Text("\(race.phaseLabel(from: entry.date).uppercased()) PHASE")
                    .font(.system(size: 8, weight: .black))
                    .foregroundStyle(WidgetPalette.raceGold)
                Text(race.name)
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                if let pace = race.targetPaceLabel {
                    Text("Goal \(race.goalTime) • \(pace)")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.70))
                        .lineLimit(1)
                } else {
                    Text("Prep \(race.checklistDone)/\(race.checklistTotal) ready")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.70))
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 3) {
                Text("READY TO TRAIN")
                    .font(.system(size: 9, weight: .black))
                    .foregroundStyle(WidgetPalette.electricCyan)
                Text("Open TriFlow to plan today's workout or add a race.")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.white.opacity(0.72))
                    .lineLimit(3)
            }
        }
    }

    private func dotFill(for status: WidgetWeekDayDot.Status) -> Color {
        switch status {
        case .completed: return WidgetPalette.runEmerald
        case .offDay: return Color.orange.opacity(0.85)
        case .planned: return WidgetPalette.electricCyan.opacity(0.32)
        case .open: return Color.white.opacity(0.10)
        }
    }

    private func dotStroke(for status: WidgetWeekDayDot.Status) -> Color {
        switch status {
        case .completed: return WidgetPalette.runEmerald
        case .offDay: return Color.orange
        case .planned: return WidgetPalette.electricCyan.opacity(0.85)
        case .open: return Color.white.opacity(0.18)
        }
    }
}
