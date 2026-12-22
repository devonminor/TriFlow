import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import TriCore

/// Ride history log showing saved rides, Apple Fitness Effort ratings, Watch-vs-Chest HR stats,
/// Mac -> iPhone pending HealthKit relay sync, Strava upload triggers, and `.fit` export.
public struct RideHistoryView: View {
    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject private var store: TriFlowStore
    @Query(sort: \SavedRideEntity.startDate, order: .reverse) private var rides: [SavedRideEntity]

    @State private var exportingFITDocument: FITBinaryDocument?
    @State private var exportFileName: String = "triflow-ride.fit"
    @State private var showFITExporter = false
    @State private var activeSyncRideID: UUID?

    public init() {}

    private var units: UnitSystem { store.settings.unitSystem }
    private var pendingHealthCount: Int { rides.filter { !$0.syncedToHealthKit }.count }

    public var body: some View {
        List {
            if pendingHealthCount > 0 {
                Section {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("\(pendingHealthCount) ride(s) pending Apple Health sync")
                                .font(.subheadline.bold())
                            Text(store.healthKitService.isAvailableOnThisDevice
                                 ? "Tap Sync Now to write full power/HR telemetry & Exertion Level (1–10) to Apple Fitness."
                                 : "Open TriFlow on your iPhone to auto-sync these Mac rides + Exertion Levels to Apple Fitness.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        if store.healthKitService.isAvailableOnThisDevice {
                            Button("Sync Now") {
                                Task {
                                    await store.syncPendingRidesToHealthKit(rides: rides, context: modelContext)
                                }
                            }
                            .buttonStyle(.borderedProminent)
                        }
                    }
                }
            }

            if rides.isEmpty {
                ContentUnavailableView(
                    "No Rides Yet",
                    systemImage: "bicycle",
                    description: Text("Complete your first ERG workout or Virtual/Live route ride to see telemetry, Exertion Level, and sync status here.")
                )
            } else {
                Section("Completed Rides") {
                    ForEach(rides) { entity in
                        rideRow(entity)
                    }
                    .onDelete { offsets in
                        for index in offsets {
                            modelContext.delete(rides[index])
                        }
                        try? modelContext.save()
                    }
                }
            }
        }
        .navigationTitle("History")
        .fileExporter(
            isPresented: $showFITExporter,
            document: exportingFITDocument,
            contentType: .data,
            defaultFilename: exportFileName
        ) { result in
            if case .success = result {
                store.showToast("Exported \(exportFileName)")
            }
        }
        .task {
            await store.syncPendingRidesToHealthKit(rides: rides, context: modelContext)
        }
    }

    private func rideRow(_ entity: SavedRideEntity) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(entity.title).font(.headline)
                Spacer()
                Text(entity.startDate, style: .date)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 14) {
                Text(String(format: "%.1f %@", units.formatDistance(meters: entity.distanceMeters), units.distanceSymbol))
                Text("\(entity.averagePowerWatts)W avg")
                Text("\(entity.normalizedPowerWatts)W NP")
                Text(String(format: "%.0f TSS", entity.trainingStressScore))
                Text("Effort \(entity.effortScore)/10")
                    .foregroundStyle(.orange)
            }
            .font(.caption)
            .foregroundStyle(.secondary)

            HStack(spacing: 10) {
                syncBadge(
                    label: "Apple Health",
                    isSynced: entity.syncedToHealthKit,
                    color: .pink
                )
                syncBadge(
                    label: "Strava",
                    isSynced: entity.syncedToStrava,
                    color: .orange
                )

                Spacer()

                if !entity.syncedToHealthKit && store.healthKitService.isAvailableOnThisDevice {
                    Button("Sync Health") {
                        Task { await syncSingleHealth(entity) }
                    }
                    .font(.caption)
                    .buttonStyle(.bordered)
                    .disabled(activeSyncRideID == entity.id)
                }

                if !entity.syncedToStrava && store.stravaService.isConnected {
                    Button("Upload Strava") {
                        Task { await syncSingleStrava(entity) }
                    }
                    .font(.caption)
                    .buttonStyle(.bordered)
                    .disabled(activeSyncRideID == entity.id)
                }

                Button("Export .fit") {
                    if let record = entity.decodeRecord() {
                        let fitData = FITEncoder.encode(ride: record)
                        exportingFITDocument = FITBinaryDocument(data: fitData)
                        exportFileName = "\(entity.title.replacingOccurrences(of: " ", with: "_")).fit"
                        showFITExporter = true
                    }
                }
                .font(.caption)
                .buttonStyle(.bordered)
            }
        }
        .padding(.vertical, 4)
    }

    private func syncBadge(label: String, isSynced: Bool, color: Color) -> some View {
        HStack(spacing: 4) {
            Image(systemName: isSynced ? "checkmark.circle.fill" : "clock")
            Text(label)
        }
        .font(.caption2.bold())
        .foregroundStyle(isSynced ? color : .secondary)
    }

    private func syncSingleHealth(_ entity: SavedRideEntity) async {
        guard let record = entity.decodeRecord() else { return }
        activeSyncRideID = entity.id
        defer { activeSyncRideID = nil }
        do {
            let uuid = try await store.healthKitService.syncRide(record)
            entity.syncedToHealthKit = true
            entity.healthKitWorkoutUUIDString = uuid.uuidString
            try? modelContext.save()
            store.showToast("Synced to Apple Health (Effort \(entity.effortScore)/10)")
        } catch {
            store.showToast(error.localizedDescription)
        }
    }

    private func syncSingleStrava(_ entity: SavedRideEntity) async {
        guard let record = entity.decodeRecord() else { return }
        activeSyncRideID = entity.id
        defer { activeSyncRideID = nil }
        do {
            let aid = try await store.stravaService.uploadRide(record)
            entity.syncedToStrava = true
            entity.stravaActivityID = aid ?? 0
            try? modelContext.save()
            store.showToast("Uploaded to Strava!")
        } catch {
            store.showToast(error.localizedDescription)
        }
    }
}

/// FileDocument wrapper for exporting binary `.fit` files via SwiftUI `.fileExporter`.
public struct FITBinaryDocument: FileDocument {
    public static var readableContentTypes: [UTType] { [.data] }
    public var data: Data

    public init(data: Data) {
        self.data = data
    }

    public init(configuration: ReadConfiguration) throws {
        self.data = configuration.file.regularFileContents ?? Data()
    }

    public func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
