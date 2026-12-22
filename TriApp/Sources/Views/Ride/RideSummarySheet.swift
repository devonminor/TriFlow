import SwiftUI
import SwiftData
import TriCore

/// Post-ride summary sheet featuring:
/// - Apple Fitness Exertion Level (1–10) selector (synced via iOS 18 `HKQuantityType(.workoutEffortScore)`)
/// - Polar H10 Chest Strap vs Apple Watch Optical HR accuracy comparison
/// - One-tap Save, Apple Health / Fitness sync, Strava FIT upload, and local `.fit` export
public struct RideSummarySheet: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: TriFlowStore

    @State private var ride: RideRecord
    @State private var isSyncingHealth = false
    @State private var isSyncingStrava = false
    @State private var statusBanner: String?

    public init(ride: RideRecord) {
        self._ride = State(initialValue: ride)
    }

    private var units: UnitSystem { store.settings.unitSystem }

    public var body: some View {
        NavigationStack {
            Form {
                Section("Ride Title & Notes") {
                    TextField("Ride Title", text: $ride.title)
                    TextField("How did your legs feel?", text: $ride.notes, axis: .vertical)
                        .lineLimit(2...4)
                }

                Section("Performance Summary") {
                    LabeledContent("Duration", value: formatDuration(ride.stats.durationSeconds))
                    LabeledContent("Distance", value: String(format: "%.2f %@", units.formatDistance(meters: ride.stats.distanceMeters), units.distanceSymbol))
                    LabeledContent("Elevation Gain", value: String(format: "%.0f %@", units.formatElevation(meters: ride.stats.elevationGainMeters), units.elevationSymbol))
                    LabeledContent("Avg / Normalized Power", value: "\(ride.stats.averagePowerWatts) W / \(ride.stats.normalizedPowerWatts) W")
                    LabeledContent("Intensity Factor / TSS", value: String(format: "%.2f IF • %.0f TSS", ride.stats.intensityFactor, ride.stats.trainingStressScore))
                    LabeledContent("Work / Energy", value: String(format: "%.0f kJ (≈ kcal)", ride.stats.workKilojoules))
                }

                Section("Apple Fitness Exertion Level (1–10)") {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("Effort Rating: \(ride.effortScore) / 10")
                                .font(.headline)
                            Spacer()
                            Text(effortDescriptor(ride.effortScore))
                                .font(.subheadline.bold())
                                .foregroundStyle(effortColor(ride.effortScore))
                        }
                        Slider(
                            value: Binding(
                                get: { Double(ride.effortScore) },
                                set: { ride.effortScore = Int($0.rounded()) }
                            ),
                            in: 1...10,
                            step: 1
                        )
                        .tint(effortColor(ride.effortScore))
                        Text("Pre-suggested from your Intensity Factor (\(String(format: "%.2f", ride.stats.intensityFactor))). Synced directly to Apple Fitness via HealthKit `workoutEffortScore`.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                if ride.stats.averageChestHeartRateBPM != nil || ride.stats.averageWatchHeartRateBPM != nil {
                    Section("Heart Rate Comparison (Chest Strap vs Apple Watch)") {
                        if let chest = ride.stats.averageChestHeartRateBPM {
                            LabeledContent("Polar H10 (Chest Avg / Max)", value: "\(chest) / \(ride.stats.maxChestHeartRateBPM ?? chest) bpm")
                        }
                        if let watch = ride.stats.averageWatchHeartRateBPM {
                            LabeledContent("Apple Watch (Wrist Avg)", value: "\(watch) bpm")
                        }
                        if let diff = ride.stats.meanWatchVsChestHRDifference {
                            LabeledContent("Mean Abs Difference", value: String(format: "±%.1f bpm", diff))
                        }
                    }
                }

                Section("Sync Destinations") {
                    Button {
                        Task { await saveAndSync(syncHealth: true, syncStrava: false) }
                    } label: {
                        HStack {
                            Label(
                                ride.syncedToHealthKit ? "Synced to Apple Health & Fitness" : "Save & Sync to Apple Health (with Effort \(ride.effortScore)/10)",
                                systemImage: ride.syncedToHealthKit ? "checkmark.circle.fill" : "heart.text.square.fill"
                            )
                            Spacer()
                            if isSyncingHealth { ProgressView() }
                        }
                    }
                    .disabled(isSyncingHealth || ride.syncedToHealthKit)

                    Button {
                        Task { await saveAndSync(syncHealth: false, syncStrava: true) }
                    } label: {
                        HStack {
                            Label(
                                ride.syncedToStrava ? "Uploaded to Strava" : "Upload FIT to Strava",
                                systemImage: ride.syncedToStrava ? "checkmark.circle.fill" : "arrow.up.circle.fill"
                            )
                            Spacer()
                            if isSyncingStrava { ProgressView() }
                        }
                    }
                    .disabled(isSyncingStrava || ride.syncedToStrava)

                    if let statusBanner {
                        Text(statusBanner)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("Ride Summary")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Discard", role: .destructive) {
                        store.pendingSummaryRide = nil
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save & Done") {
                        Task {
                            await saveAndSync(
                                syncHealth: store.settings.autoSyncHealthKit && !ride.syncedToHealthKit,
                                syncStrava: store.settings.autoSyncStrava && !ride.syncedToStrava && store.stravaService.isConnected
                            )
                            store.pendingSummaryRide = nil
                            dismiss()
                        }
                    }
                }
            }
        }
    }

    private func saveAndSync(syncHealth: Bool, syncStrava: Bool) async {
        if syncHealth {
            isSyncingHealth = true
            do {
                let uuid = try await store.healthKitService.syncRide(ride)
                ride.syncedToHealthKit = true
                ride.healthKitWorkoutUUID = uuid
                statusBanner = "Saved to Apple Health & Fitness with Effort \(ride.effortScore)/10."
            } catch {
                statusBanner = error.localizedDescription
            }
            isSyncingHealth = false
        }

        if syncStrava {
            isSyncingStrava = true
            do {
                let aid = try await store.stravaService.uploadRide(ride)
                ride.syncedToStrava = true
                ride.stravaActivityID = aid
                statusBanner = store.stravaService.lastStatusMessage ?? "Uploaded FIT ride to Strava!"
            } catch {
                statusBanner = error.localizedDescription
            }
            isSyncingStrava = false
        }

        let entity = SavedRideEntity(record: ride)
        modelContext.insert(entity)
        try? modelContext.save()
    }

    private func effortDescriptor(_ score: Int) -> String {
        switch score {
        case 1...3: return "Easy"
        case 4...6: return "Moderate"
        case 7...8: return "Hard"
        default: return "All Out"
        }
    }

    private func effortColor(_ score: Int) -> Color {
        switch score {
        case 1...3: return .green
        case 4...6: return .blue
        case 7...8: return .orange
        default: return .red
        }
    }

    private func formatDuration(_ sec: TimeInterval) -> String {
        let s = Int(sec)
        return String(format: "%d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60)
    }
}
