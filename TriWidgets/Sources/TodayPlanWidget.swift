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
        .contentMarginsDisabled()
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
        VStack(alignment: .leading, spacing: 5) {
            // Row 1 (2 items only): Date on left + crisp degree-only Weather pill on right
            HStack(spacing: 6) {
                Text(entry.date.formatted(.dateTime.weekday(.abbreviated).day()).uppercased())
                    .font(.system(size: 10.5, weight: .black, design: .rounded))
                    .foregroundStyle(.white.opacity(0.88))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)

                Spacer(minLength: 4)

                if let weather = snapshot.todayWeather {
                    HStack(spacing: 3) {
                        Image(systemName: weather.conditionSymbol)
                            .symbolRenderingMode(.multicolor)
                            .font(.system(size: 10))
                        Text(WidgetPalette.compactTemperature(weather, unitSystem: snapshot.unitSystem))
                            .font(.system(size: 10, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(.white.opacity(0.95))
                    }
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2.5)
                    .background(Color.white.opacity(0.11), in: Capsule())
                }
            }

            // Row 2: Center hero — Today's workout, Off-Day (with 2-line wrapping), or Next Up
            centerContent
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)

            // Row 3: Dedicated full-width Race Strip (pairs fixed-size countdown + race name cleanly)
            if let race = snapshot.nextRace {
                HStack(spacing: 4) {
                    HStack(spacing: 2.5) {
                        Image(systemName: "flag.checkered")
                            .font(.system(size: 8, weight: .bold))
                        Text(race.formattedCountdown(format: snapshot.raceCountdownFormat, from: entry.date))
                            .font(.system(size: 9.5, weight: .black, design: .rounded).monospacedDigit())
                    }
                    .foregroundStyle(WidgetPalette.raceGold)
                    .fixedSize(horizontal: true, vertical: false)

                    Text("•")
                        .font(.system(size: 8.5, weight: .bold))
                        .foregroundStyle(WidgetPalette.raceGold.opacity(0.60))

                    Text(race.name)
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.92))
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 6)
                .padding(.vertical, 3.5)
                .background(WidgetPalette.raceGold.opacity(0.14), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .stroke(WidgetPalette.raceGold.opacity(0.32), lineWidth: 0.75)
                )
            }

            // Row 4: Discipline-colored Mon–Sun week strip + compact weekly count
            HStack(alignment: .center, spacing: 4) {
                HStack(spacing: 0) {
                    ForEach(snapshot.weekDays) { day in
                        let isToday = (day.dayKey == todayKey)
                        VStack(spacing: 2) {
                            Circle()
                                .fill(dotFill(for: day))
                                .overlay(
                                    Circle()
                                        .stroke(
                                            isToday ? Color.white : dotStroke(for: day),
                                            lineWidth: isToday ? 1.5 : 1.0
                                        )
                                )
                                .frame(width: 7.5, height: 7.5)
                            Text(day.weekdayInitial)
                                .font(.system(size: 7, weight: isToday ? .black : .semibold))
                                .foregroundStyle(isToday ? .white : .white.opacity(0.48))
                        }
                        .frame(maxWidth: .infinity)
                    }
                }

                Text("\(snapshot.weeklyTotalCompleted)/\(snapshot.weeklyTotalGoal)")
                    .font(.system(size: 9, weight: .black, design: .rounded).monospacedDigit())
                    .foregroundStyle(WidgetPalette.electricCyan)
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.leading, 2)
            }
        }
        .padding(11)
        .widgetURL(tapURL)
    }

    @ViewBuilder
    private var centerContent: some View {
        if let workout = primaryTodayWorkout {
            let accent = WidgetPalette.color(for: workout.discipline)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Image(systemName: workout.discipline.systemImage)
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(accent)
                        .frame(width: 18, height: 18)
                        .background(accent.opacity(0.20), in: RoundedRectangle(cornerRadius: 5, style: .continuous))

                    Text(workout.isCompleted ? "DONE" : workout.discipline.shortName.uppercased())
                        .font(.system(size: 8.5, weight: .black))
                        .foregroundStyle(workout.isCompleted ? WidgetPalette.runEmerald : accent)
                        .fixedSize(horizontal: true, vertical: false)

                    Text("• \(workout.durationMinutes)m \(workout.isIndoor ? "In" : "Out")")
                        .font(.system(size: 8.5, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.68))
                        .lineLimit(1)

                    Spacer(minLength: 0)

                    if todayWorkouts.count > 1 {
                        Text("+\(todayWorkouts.count - 1)")
                            .font(.system(size: 8, weight: .black, design: .rounded))
                            .foregroundStyle(WidgetPalette.electricCyan)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                }

                Text(workout.title)
                    .font(.system(size: 12.5, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } else if let status = todayStatus, (!status.reasons.isEmpty || !status.note.isEmpty) {
            let primaryReason = status.reasons.first
            let badgeColor = primaryReason.map { WidgetPalette.color(hex: $0.badgeHexColor) } ?? .orange
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Image(systemName: primaryReason?.systemImage ?? "moon.zzz.fill")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(badgeColor)
                        .frame(width: 18, height: 18)
                        .background(badgeColor.opacity(0.20), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                    Text("OFF DAY")
                        .font(.system(size: 9, weight: .black))
                        .foregroundStyle(badgeColor)
                        .fixedSize(horizontal: true, vertical: false)
                }

                Text(status.reasons.isEmpty ? status.note : status.reasons.map(\.shortLabel).joined(separator: " + "))
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .minimumScaleFactor(0.82)
                    .fixedSize(horizontal: false, vertical: true)

                if let next = nextAfterToday {
                    Text("Next: \(WidgetPalette.shortDayPrefix(for: next.dayKey, relativeTo: entry.date)) • \(next.title)")
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(.white.opacity(0.68))
                        .lineLimit(1)
                }
            }
        } else if let next = nextAfterToday {
            let accent = WidgetPalette.color(for: next.discipline)
            VStack(alignment: .leading, spacing: 3) {
                Text("OPEN • NEXT UP")
                    .font(.system(size: 8.5, weight: .black))
                    .foregroundStyle(WidgetPalette.electricCyan)

                HStack(alignment: .top, spacing: 5) {
                    Image(systemName: next.discipline.systemImage)
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(accent)
                        .padding(.top, 2)
                    Text(next.title)
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .lineLimit(2)
                        .minimumScaleFactor(0.85)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Text("\(WidgetPalette.shortDayPrefix(for: next.dayKey, relativeTo: entry.date)) • \(next.durationMinutes)m \(next.isIndoor ? "In" : "Out")")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.66))
                    .lineLimit(1)
            }
        } else if let race = snapshot.nextRace {
            VStack(alignment: .leading, spacing: 3) {
                Text("\(race.phaseLabel(from: entry.date).uppercased()) PHASE")
                    .font(.system(size: 8.5, weight: .black))
                    .foregroundStyle(WidgetPalette.raceGold)
                Text(race.name)
                    .font(.system(size: 12.5, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                if let pace = race.targetPaceLabel {
                    Text("Goal \(race.goalTime) • \(pace)")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.70))
                        .lineLimit(1)
                } else {
                    Text("Prep \(race.checklistDone)/\(race.checklistTotal) ready")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.70))
                        .lineLimit(1)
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

    private func dotAccent(for day: WidgetWeekDayDot) -> Color {
        if let hex = day.accentHex, !hex.isEmpty {
            return WidgetPalette.color(hex: hex)
        }
        switch day.status {
        case .completed: return WidgetPalette.runEmerald
        case .offDay: return Color.orange
        case .planned: return WidgetPalette.electricCyan
        case .open: return Color.white.opacity(0.20)
        }
    }

    private func dotFill(for day: WidgetWeekDayDot) -> Color {
        let accent = dotAccent(for: day)
        switch day.status {
        case .completed: return accent
        case .offDay: return accent.opacity(0.85)
        case .planned: return accent.opacity(0.28)
        case .open: return Color.white.opacity(0.10)
        }
    }

    private func dotStroke(for day: WidgetWeekDayDot) -> Color {
        let accent = dotAccent(for: day)
        switch day.status {
        case .completed: return accent
        case .offDay: return accent
        case .planned: return accent.opacity(0.95)
        case .open: return Color.white.opacity(0.20)
        }
    }
}
