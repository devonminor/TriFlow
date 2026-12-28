import SwiftUI
import WidgetKit
import TriCore

/// 2x2 (`systemSmall`) Home Screen widget combining Core 4 weekly discipline rings (Bike, Run, Swim, Lift),
/// support-discipline credit / race pulse, and a `"NEXT"` upcoming scheduled workout footer.
struct WeeklyTriRingsWidget: Widget {
    let kind: String = TriFlowWidgetConstants.weeklyTriRingsWidgetKind

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: TriFlowWidgetProvider()) { entry in
            WeeklyTriRingsWidgetView(entry: entry)
                .containerBackground(for: .widget) {
                    LinearGradient(
                        colors: [WidgetPalette.bgTop, WidgetPalette.bgBottom],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                }
        }
        .configurationDisplayName("Weekly Tri-Rings & Next Up")
        .description("Track Bike, Run, Swim & Strength weekly targets alongside your next workout in a 2×2 tile.")
        .supportedFamilies([.systemSmall])
        .contentMarginsDisabled()
    }
}

private struct WeeklyTriRingsWidgetView: View {
    let entry: TriFlowWidgetEntry

    private var snapshot: WidgetSnapshot { entry.snapshot }
    private var nextWorkout: WidgetPlannedSession? {
        snapshot.nextUpcomingWorkout(from: entry.date, excludeToday: false)
    }

    private var displayDisciplines: [WidgetDisciplineProgress] {
        if !snapshot.coreDisciplines.isEmpty {
            return Array(snapshot.coreDisciplines.prefix(4))
        }
        return [
            WidgetDisciplineProgress(discipline: .cycling, completed: 0, target: 2),
            WidgetDisciplineProgress(discipline: .running, completed: 0, target: 3),
            WidgetDisciplineProgress(discipline: .swimming, completed: 0, target: 3),
            WidgetDisciplineProgress(discipline: .lifting, completed: 0, target: 4)
        ]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            // Top Header: Weekly Total + Support/Race Badge
            HStack(alignment: .center, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 2.5) {
                    Text("\(snapshot.weeklyTotalCompleted)")
                        .font(.system(size: 16, weight: .black, design: .rounded).monospacedDigit())
                        .foregroundStyle(.white)
                    Text("/\(snapshot.weeklyTotalGoal) WK")
                        .font(.system(size: 9, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.62))
                }
                .fixedSize(horizontal: true, vertical: false)

                Spacer(minLength: 2)

                if snapshot.supportSessionsCompleted > 0 {
                    Text("+\(snapshot.supportSessionsCompleted) SUP")
                        .font(.system(size: 8.5, weight: .black, design: .rounded))
                        .foregroundStyle(Color(red: 0.08, green: 0.72, blue: 0.65))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2.5)
                        .background(Color(red: 0.08, green: 0.72, blue: 0.65).opacity(0.20), in: Capsule())
                        .fixedSize(horizontal: true, vertical: false)
                } else if let race = snapshot.nextRace {
                    HStack(spacing: 2.5) {
                        Image(systemName: "flag.checkered")
                            .font(.system(size: 7.5, weight: .bold))
                        Text(race.formattedCountdown(format: snapshot.raceCountdownFormat, from: entry.date))
                            .font(.system(size: 8.5, weight: .black, design: .rounded).monospacedDigit())
                    }
                    .foregroundStyle(.black)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2.5)
                    .background(WidgetPalette.raceGold, in: Capsule())
                    .fixedSize(horizontal: true, vertical: false)
                }
            }

            // 2x2 Quad of Core Discipline Progress Rings
            let columns = [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)]
            LazyVGrid(columns: columns, spacing: 6) {
                ForEach(displayDisciplines) { item in
                    disciplineRingTile(item)
                }
            }
            .frame(maxHeight: .infinity)

            // Bottom Footer: Next Upcoming Workout (or Race fallback)
            Divider().overlay(Color.white.opacity(0.12))

            if let next = nextWorkout {
                let accent = WidgetPalette.color(for: next.discipline)
                HStack(spacing: 4) {
                    Image(systemName: next.discipline.systemImage)
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(accent)
                    Text("\(WidgetPalette.shortDayPrefix(for: next.dayKey, relativeTo: entry.date)) • \(next.title)")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.88))
                        .lineLimit(1)
                }
            } else if let race = snapshot.nextRace {
                HStack(spacing: 4) {
                    Image(systemName: "flag.checkered")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(WidgetPalette.raceGold)
                    Text(race.formattedCountdown(format: snapshot.raceCountdownFormat, from: entry.date))
                        .font(.system(size: 9.5, weight: .black, design: .rounded).monospacedDigit())
                        .foregroundStyle(WidgetPalette.raceGold)
                        .fixedSize(horizontal: true, vertical: false)
                    Text("• \(race.name)")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.88))
                        .lineLimit(1)
                }
            } else {
                Text("All targets tracked in TriFlow")
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(.white.opacity(0.55))
                    .lineLimit(1)
            }
        }
        .padding(11)
        .widgetURL(TriFlowWidgetConstants.deepLinkTrainingURL)
    }

    private func disciplineRingTile(_ item: WidgetDisciplineProgress) -> some View {
        let accent = WidgetPalette.color(for: item.discipline)
        return HStack(spacing: 5) {
            ZStack {
                Circle()
                    .stroke(accent.opacity(0.22), lineWidth: 3.5)
                Circle()
                    .trim(from: 0, to: CGFloat(item.progressFraction))
                    .stroke(accent, style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Image(systemName: item.discipline.systemImage)
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(accent)
            }
            .frame(width: 26, height: 26)

            VStack(alignment: .leading, spacing: 0.5) {
                Text("\(item.completed)/\(item.target)")
                    .font(.system(size: 11, weight: .black, design: .rounded).monospacedDigit())
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text(item.discipline.shortName)
                    .font(.system(size: 8, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.62))
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 5)
        .padding(.vertical, 5)
        .background(WidgetPalette.cardFill, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .stroke(item.progressFraction >= 1.0 ? accent.opacity(0.55) : WidgetPalette.cardStroke, lineWidth: 0.8)
        )
    }
}
