import SwiftUI
import TriCore

/// Visual structured cycling workout builder supporting Warmup, Steady, Ramp,
/// Repeat Intervals (On/Off sets), Free Ride, and Cooldown blocks with live zone profile preview.
public struct WorkoutBuilderSheet: View {
    @Environment(\.dismiss) private var dismiss

    public let ftpWatts: Int
    public let onSave: (StructuredWorkout, Bool) -> Void

    @State private var title: String = "Custom Triathlon Intervals"
    @State private var notes: String = "Built in TriFlow Workout Studio."
    @State private var steps: [WorkoutStep] = [
        WorkoutStep(kind: .warmup, name: "Warm-up", durationSeconds: 600, startPowerFractionFTP: 0.45, endPowerFractionFTP: 0.68, targetCadenceRPM: 85),
        WorkoutStep(kind: .intervalOn, name: "Threshold Effort", durationSeconds: 300, startPowerFractionFTP: 0.95, targetCadenceRPM: 90, textCues: [
            .init(timeOffsetSeconds: 5, message: "Hold smooth cadence and steady breathing.")
        ]),
        WorkoutStep(kind: .intervalOff, name: "Recovery Spin", durationSeconds: 180, startPowerFractionFTP: 0.55, targetCadenceRPM: 85),
        WorkoutStep(kind: .cooldown, name: "Cool-down", durationSeconds: 300, startPowerFractionFTP: 0.62, endPowerFractionFTP: 0.42)
    ]

    @State private var showRepeatSheet = false
    @State private var repeatSets: Int = 4
    @State private var repeatOnMinutes: Int = 4
    @State private var repeatOnFTPPercent: Double = 95
    @State private var repeatOffMinutes: Int = 2
    @State private var repeatOffFTPPercent: Double = 55
    @State private var editingStepID: UUID?

    public init(ftpWatts: Int, onSave: @escaping (StructuredWorkout, Bool) -> Void) {
        self.ftpWatts = max(60, ftpWatts)
        self.onSave = onSave
    }

    private var draftWorkout: StructuredWorkout {
        StructuredWorkout(
            title: title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Custom Workout" : title.trimmingCharacters(in: .whitespacesAndNewlines),
            author: "Custom Builder",
            description: notes.trimmingCharacters(in: .whitespacesAndNewlines),
            tags: ["Custom", "ERG"],
            steps: steps
        )
    }

    public var body: some View {
        NavigationStack {
            List {
                Section("Workout Overview") {
                    TextField("Workout Title", text: $title)
                        .font(.headline)
                    TextField("Description / Goal", text: $notes)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)

                    VStack(alignment: .leading, spacing: 8) {
                        WorkoutIntervalProfileBar(
                            workout: draftWorkout,
                            ftpWatts: ftpWatts,
                            height: 58
                        )
                        HStack(spacing: 16) {
                            Label("\(Int((draftWorkout.totalDurationSeconds / 60.0).rounded())) min", systemImage: "clock.fill")
                            Label(String(format: "%.0f TSS", draftWorkout.estimatedTSS(ftpWatts: ftpWatts)), systemImage: "flame.fill")
                            Label("\(steps.count) blocks", systemImage: "square.stack.3d.up.fill")
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                }

                Section("Add Interval Block") {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            addBlockPill("Warmup", icon: "sunrise.fill", color: .cyan) {
                                steps.append(WorkoutStep(kind: .warmup, name: "Warm-up", durationSeconds: 480, startPowerFractionFTP: 0.45, endPowerFractionFTP: 0.70, targetCadenceRPM: 85))
                            }
                            addBlockPill("Steady", icon: "equal.circle.fill", color: .green) {
                                steps.append(WorkoutStep(kind: .steady, name: "Steady Block", durationSeconds: 600, startPowerFractionFTP: 0.78, targetCadenceRPM: 88))
                            }
                            addBlockPill("Ramp", icon: "chart.line.uptrend.xyaxis", color: .orange) {
                                steps.append(WorkoutStep(kind: .ramp, name: "Build Ramp", durationSeconds: 300, startPowerFractionFTP: 0.70, endPowerFractionFTP: 1.05, targetCadenceRPM: 90))
                            }
                            addBlockPill("Repeats", icon: "repeat", color: .pink) {
                                showRepeatSheet = true
                            }
                            addBlockPill("Free Ride", icon: "bicycle", color: .teal) {
                                steps.append(WorkoutStep(kind: .freeRide, name: "Free Ride", durationSeconds: 300))
                            }
                            addBlockPill("Cooldown", icon: "moon.fill", color: .blue) {
                                steps.append(WorkoutStep(kind: .cooldown, name: "Cool-down", durationSeconds: 300, startPowerFractionFTP: 0.62, endPowerFractionFTP: 0.42))
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }

                Section("Interval Sequence (\(steps.count))") {
                    ForEach($steps) { $step in
                        stepEditorRow(step: $step)
                    }
                    .onDelete { offsets in
                        steps.remove(atOffsets: offsets)
                    }
                    .onMove { source, destination in
                        steps.move(fromOffsets: source, toOffset: destination)
                    }
                }
            }
            .navigationTitle("Workout Builder")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItemGroup(placement: .confirmationAction) {
                    Button("Save") {
                        onSave(draftWorkout, false)
                        dismiss()
                    }
                    .disabled(steps.isEmpty)

                    Button("Ride Now") {
                        onSave(draftWorkout, true)
                        dismiss()
                    }
                    .fontWeight(.bold)
                    .disabled(steps.isEmpty)
                }
            }
            .sheet(isPresented: $showRepeatSheet) {
                NavigationStack {
                    Form {
                        Section("Repeat Set Builder") {
                            Stepper("Sets: \(repeatSets)×", value: $repeatSets, in: 2...12)
                            Stepper("Work: \(repeatOnMinutes) min", value: $repeatOnMinutes, in: 1...30)
                            VStack(alignment: .leading) {
                                Text("Work Intensity: \(Int(repeatOnFTPPercent))% FTP (\(Int((repeatOnFTPPercent / 100.0 * Double(ftpWatts)).rounded())) W)")
                                Slider(value: $repeatOnFTPPercent, in: 60...150, step: 2)
                            }
                            Stepper("Recovery: \(repeatOffMinutes) min", value: $repeatOffMinutes, in: 1...15)
                            VStack(alignment: .leading) {
                                Text("Recovery Intensity: \(Int(repeatOffFTPPercent))% FTP (\(Int((repeatOffFTPPercent / 100.0 * Double(ftpWatts)).rounded())) W)")
                                Slider(value: $repeatOffFTPPercent, in: 40...75, step: 2)
                            }
                        }
                    }
                    .navigationTitle("Add Repeat Intervals")
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Cancel") { showRepeatSheet = false }
                        }
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Add \(repeatSets)× Set") {
                                for idx in 1...repeatSets {
                                    steps.append(
                                        WorkoutStep(
                                            kind: .intervalOn,
                                            name: "Work \(idx)/\(repeatSets)",
                                            durationSeconds: TimeInterval(repeatOnMinutes * 60),
                                            startPowerFractionFTP: repeatOnFTPPercent / 100.0,
                                            targetCadenceRPM: 90
                                        )
                                    )
                                    steps.append(
                                        WorkoutStep(
                                            kind: .intervalOff,
                                            name: "Recovery \(idx)/\(repeatSets)",
                                            durationSeconds: TimeInterval(repeatOffMinutes * 60),
                                            startPowerFractionFTP: repeatOffFTPPercent / 100.0,
                                            targetCadenceRPM: 85
                                        )
                                    )
                                }
                                showRepeatSheet = false
                            }
                            .fontWeight(.bold)
                        }
                    }
                }
                .presentationDetents([.medium])
            }
        }
    }

    private func addBlockPill(_ label: String, icon: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(label, systemImage: icon)
                .font(.caption.weight(.bold))
                .padding(.horizontal, 11)
                .padding(.vertical, 7)
                .background(color.opacity(0.18), in: Capsule())
                .foregroundStyle(color)
                .overlay(Capsule().stroke(color.opacity(0.45), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func stepEditorRow(step: Binding<WorkoutStep>) -> some View {
        let isExpanded = editingStepID == step.wrappedValue.id
        let startPct = Int(((step.wrappedValue.startPowerFractionFTP ?? 0.65) * 100).rounded())
        let endPct = Int(((step.wrappedValue.endPowerFractionFTP ?? step.wrappedValue.startPowerFractionFTP ?? 0.65) * 100).rounded())
        let startW = Int((Double(startPct) / 100.0 * Double(ftpWatts)).rounded())
        let endW = Int((Double(endPct) / 100.0 * Double(ftpWatts)).rounded())
        let minutes = max(1, Int((step.wrappedValue.durationSeconds / 60.0).rounded()))

        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Circle()
                    .fill(stepColor(step.wrappedValue))
                    .frame(width: 10, height: 10)
                VStack(alignment: .leading, spacing: 2) {
                    Text(step.wrappedValue.name)
                        .font(.subheadline.bold())
                    if step.wrappedValue.kind == .freeRide {
                        Text("\(minutes) min • Free Ride (Virtual Gears)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else if startPct != endPct {
                        Text("\(minutes) min • \(startPct)%→\(endPct)% FTP (\(startW)→\(endW)W)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        Text("\(minutes) min • \(startPct)% FTP (\(startW)W)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                    .font(.caption.bold())
                    .foregroundStyle(.secondary)
            }
            .contentShape(Rectangle())
            .onTapGesture {
                withAnimation(.easeInOut(duration: 0.2)) {
                    editingStepID = isExpanded ? nil : step.wrappedValue.id
                }
            }

            if isExpanded {
                VStack(alignment: .leading, spacing: 10) {
                    TextField("Step Name", text: step.name)
                        .textFieldStyle(.roundedBorder)

                    Stepper(
                        "Duration: \(minutes) min",
                        value: Binding(
                            get: { minutes },
                            set: { step.wrappedValue.durationSeconds = TimeInterval(max(1, min(120, $0)) * 60) }
                        ),
                        in: 1...120
                    )

                    if step.wrappedValue.kind != .freeRide {
                        let isRamp = step.wrappedValue.kind == .warmup || step.wrappedValue.kind == .cooldown || step.wrappedValue.kind == .ramp
                        VStack(alignment: .leading, spacing: 2) {
                            Text(isRamp ? "Start Power: \(startPct)% FTP (\(startW)W)" : "Target Power: \(startPct)% FTP (\(startW)W)")
                                .font(.caption)
                            Slider(
                                value: Binding(
                                    get: { Double(startPct) },
                                    set: { newVal in
                                        step.wrappedValue.startPowerFractionFTP = newVal / 100.0
                                        if !isRamp {
                                            step.wrappedValue.endPowerFractionFTP = newVal / 100.0
                                        }
                                    }
                                ),
                                in: 35...150,
                                step: 2
                            )
                        }

                        if isRamp {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("End Power: \(endPct)% FTP (\(endW)W)")
                                    .font(.caption)
                                Slider(
                                    value: Binding(
                                        get: { Double(endPct) },
                                        set: { step.wrappedValue.endPowerFractionFTP = $0 / 100.0 }
                                    ),
                                    in: 35...150,
                                    step: 2
                                )
                            }
                        }
                    }

                    TextField(
                        "Coach prompt (optional, shown on screen)",
                        text: Binding(
                            get: { step.wrappedValue.textCues.first?.message ?? "" },
                            set: { msg in
                                let trimmed = msg.trimmingCharacters(in: .whitespacesAndNewlines)
                                step.wrappedValue.textCues = trimmed.isEmpty ? [] : [.init(timeOffsetSeconds: 5, message: trimmed)]
                            }
                        )
                    )
                    .textFieldStyle(.roundedBorder)
                    .font(.caption)
                }
                .padding(.top, 4)
            }
        }
        .padding(.vertical, 4)
    }

    private func stepColor(_ step: WorkoutStep) -> Color {
        if step.kind == .freeRide { return .teal }
        let watts = step.targetWatts(atStepElapsed: step.durationSeconds / 2, ftpWatts: ftpWatts) ?? Int(Double(ftpWatts) * 0.65)
        let zone = PowerZone.zone(forWatts: watts, ftp: ftpWatts)
        return TriTheme.zoneColor(zone)
    }
}
