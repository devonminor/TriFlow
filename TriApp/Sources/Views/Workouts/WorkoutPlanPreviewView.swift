import SwiftUI
import TriCore

/// Proportional color-coded Z1–Z6 block profile bar visualizing every interval of a `StructuredWorkout`.
public struct WorkoutIntervalProfileBar: View {
    public let workout: StructuredWorkout
    public let ftpWatts: Int
    public let activeStepIndex: Int?
    public let height: CGFloat

    public init(
        workout: StructuredWorkout,
        ftpWatts: Int,
        activeStepIndex: Int? = nil,
        height: CGFloat = 46
    ) {
        self.workout = workout
        self.ftpWatts = max(50, ftpWatts)
        self.activeStepIndex = activeStepIndex
        self.height = height
    }

    private var totalSeconds: Double {
        max(1, workout.totalDurationSeconds)
    }

    public var body: some View {
        GeometryReader { geo in
            HStack(alignment: .bottom, spacing: 2) {
                ForEach(Array(workout.steps.enumerated()), id: \.element.id) { idx, step in
                    let widthFrac = max(0.018, step.durationSeconds / totalSeconds)
                    let blockWidth = max(4, (geo.size.width - CGFloat(max(0, workout.steps.count - 1)) * 2) * widthFrac)
                    let watts = step.targetWatts(atStepElapsed: step.durationSeconds * 0.5, ftpWatts: ftpWatts) ?? Int(Double(ftpWatts) * 0.6)
                    let ratio = min(1.35, max(0.28, Double(watts) / Double(ftpWatts)))
                    let barHeight = max(8, geo.size.height * CGFloat(ratio / 1.35))
                    let zone = PowerZone.zone(forWatts: watts, ftp: ftpWatts)
                    let isActive = (activeStepIndex == idx)

                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(Self.zoneColor(zone).opacity(activeStepIndex == nil || isActive ? 0.92 : 0.42))
                        .frame(width: blockWidth, height: barHeight)
                        .overlay(
                            RoundedRectangle(cornerRadius: 3, style: .continuous)
                                .stroke(isActive ? Color.white : Color.clear, lineWidth: 1.5)
                        )
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        }
        .frame(height: height)
    }

    public static func zoneColor(_ zone: PowerZone) -> Color {
        switch zone {
        case .recovery: return .gray
        case .endurance: return Color(red: 0.20, green: 0.56, blue: 1.0)
        case .tempo: return Color(red: 0.20, green: 0.84, blue: 0.52)
        case .threshold: return Color(red: 1.0, green: 0.80, blue: 0.15)
        case .vo2Max: return Color(red: 1.0, green: 0.48, blue: 0.20)
        case .anaerobic: return Color(red: 1.0, green: 0.24, blue: 0.48)
        }
    }
}

/// Clean pre-ride sheet displaying the full structured workout plan (visual profile + step-by-step watts/cadence)
/// so the athlete can inspect every interval before starting their Wahoo KICKR ERG session.
public struct WorkoutPlanPreviewSheet: View {
    @Environment(\.dismiss) private var dismiss

    public let workout: StructuredWorkout
    public let ftpWatts: Int
    public let onStartRide: () -> Void
    public let onLoadInCockpit: (() -> Void)?

    public init(
        workout: StructuredWorkout,
        ftpWatts: Int,
        onStartRide: @escaping () -> Void,
        onLoadInCockpit: (() -> Void)? = nil
    ) {
        self.workout = workout
        self.ftpWatts = max(50, ftpWatts)
        self.onStartRide = onStartRide
        self.onLoadInCockpit = onLoadInCockpit
    }

    public var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    // Visual Profile & Summary
                    TriGlassCard(accent: TriTheme.electricCyan) {
                        VStack(alignment: .leading, spacing: 14) {
                            Text(workout.title)
                                .font(.title3.bold())
                            if !workout.description.isEmpty {
                                Text(workout.description)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }

                            WorkoutIntervalProfileBar(
                                workout: workout,
                                ftpWatts: ftpWatts,
                                height: 82
                            )
                            .padding(.top, 4)

                            HStack(spacing: 10) {
                                statBadge(
                                    icon: "clock.fill",
                                    value: "\(Int((workout.totalDurationSeconds / 60).rounded())) min",
                                    color: TriTheme.electricCyan
                                )
                                statBadge(
                                    icon: "flame.fill",
                                    value: String(format: "%.0f TSS", workout.estimatedTSS(ftpWatts: ftpWatts)),
                                    color: TriTheme.coralOrange
                                )
                                statBadge(
                                    icon: "bolt.fill",
                                    value: "FTP \(ftpWatts)W",
                                    color: TriTheme.runEmerald
                                )
                            }
                        }
                    }

                    // Step-by-Step Interval Plan
                    VStack(alignment: .leading, spacing: 10) {
                        Text("STRUCTURED INTERVAL PLAN (\(workout.steps.count) STEPS)")
                            .font(.caption.bold())
                            .tracking(1.1)
                            .foregroundStyle(.secondary)

                        ForEach(Array(workout.steps.enumerated()), id: \.element.id) { index, step in
                            stepRow(index: index + 1, step: step)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
                .frame(maxWidth: .infinity)
            }
            .background(TriTheme.heroBackground)
            .preferredColorScheme(.dark)
            .navigationTitle("Workout Plan")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
            .safeAreaInset(edge: .bottom) {
                HStack(spacing: 12) {
                    if let onLoadInCockpit {
                        Button {
                            onLoadInCockpit()
                            dismiss()
                        } label: {
                            Text("Load Preview")
                                .font(.subheadline.bold())
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 13)
                                .background(Color.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                .foregroundStyle(.white)
                        }
                        .buttonStyle(.plain)
                    }

                    Button {
                        onStartRide()
                        dismiss()
                    } label: {
                        Label("Start ERG Ride", systemImage: "play.fill")
                            .font(.subheadline.bold())
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 13)
                            .background(TriTheme.brandGradient, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .foregroundStyle(.white)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(.ultraThinMaterial)
            }
        }
    }

    private func statBadge(icon: String, value: String, color: Color) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.caption2)
            Text(value)
                .font(.caption.bold().monospacedDigit())
                .lineLimit(1)
        }
        .foregroundStyle(color)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(color.opacity(0.14), in: Capsule())
    }

    private func stepRow(index: Int, step: WorkoutStep) -> some View {
        let startW = step.targetWatts(atStepElapsed: 0, ftpWatts: ftpWatts)
        let endW = step.targetWatts(atStepElapsed: step.durationSeconds, ftpWatts: ftpWatts)
        let midW = step.targetWatts(atStepElapsed: step.durationSeconds * 0.5, ftpWatts: ftpWatts) ?? Int(Double(ftpWatts) * 0.6)
        let zone = PowerZone.zone(forWatts: midW, ftp: ftpWatts)
        let zColor = WorkoutIntervalProfileBar.zoneColor(zone)

        let wattsLabel: String
        if let s = startW, let e = endW {
            wattsLabel = (abs(s - e) >= 5) ? "\(s)–\(e) W" : "\(s) W"
        } else {
            wattsLabel = "Free Ride"
        }

        return HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(zColor)
                .frame(width: 5, height: 38)

            VStack(alignment: .leading, spacing: 3) {
                Text("\(index). \(step.name)")
                    .font(.subheadline.bold())
                    .lineLimit(1)
                HStack(spacing: 8) {
                    Text(formatDuration(step.durationSeconds))
                    Text("•")
                    Text(zone.shortCode)
                        .foregroundStyle(zColor)
                    if let cad = step.targetCadenceRPM {
                        Text("•")
                        Text("\(cad) rpm")
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }

            Spacer(minLength: 8)

            Text(wattsLabel)
                .font(.subheadline.bold().monospacedDigit())
                .foregroundStyle(zColor)
                .lineLimit(1)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(TriTheme.cardSurface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(TriTheme.cardBorder, lineWidth: 1))
    }

    private func formatDuration(_ sec: TimeInterval) -> String {
        let total = Int(sec.rounded())
        let m = total / 60
        let s = total % 60
        return s == 0 ? "\(m) min" : "\(m)m \(s)s"
    }
}
