import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import TriCore

/// Structured ERG workout library with Quick Target Wattage launcher (e.g., hold 180W) and `.zwo` file importer.
public struct WorkoutLibraryView: View {
    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject private var store: TriFlowStore
    @Query(sort: \SavedWorkoutEntity.createdAt, order: .reverse) private var savedEntities: [SavedWorkoutEntity]

    @State private var quickWatts: Int = 180
    @State private var quickMinutes: Int = 45
    @State private var isImportingZWO = false
    @State private var importError: String?

    public init() {}

    private var importedWorkouts: [StructuredWorkout] {
        savedEntities.compactMap { $0.decodeWorkout() }
    }

    public var body: some View {
        List {
            Section("Quick ERG Hold (Instant Target Power)") {
                VStack(alignment: .leading, spacing: 10) {
                    Stepper("Target Power: \(quickWatts) W", value: $quickWatts, in: 60...600, step: 5)
                    Stepper("Duration: \(quickMinutes) min", value: $quickMinutes, in: 10...240, step: 5)
                    Button {
                        let quick = StructuredWorkout.quickERG(watts: quickWatts, durationMinutes: quickMinutes)
                        store.rideEngine.manualERGTargetWatts = quickWatts
                        store.rideEngine.startRide(workout: quick, mode: .erg)
                        store.selectedTab = .ride
                    } label: {
                        Label("Ride \(quickWatts)W in ERG Mode", systemImage: "bolt.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                }
                .padding(.vertical, 4)
            }

            if !importedWorkouts.isEmpty {
                Section("Imported .zwo Workouts") {
                    ForEach(importedWorkouts) { workout in
                        workoutRow(workout)
                    }
                }
            }

            Section("TriFlow Triathlon Library") {
                ForEach(StructuredWorkout.builtInLibrary) { workout in
                    workoutRow(workout)
                }
            }
        }
        .navigationTitle("Workouts")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    isImportingZWO = true
                } label: {
                    Label("Import .zwo", systemImage: "square.and.arrow.down")
                }
            }
        }
        .fileImporter(
            isPresented: $isImportingZWO,
            allowedContentTypes: [UTType.xml, UTType(filenameExtension: "zwo") ?? .xml],
            allowsMultipleSelection: false
        ) { result in
            handleZWOImport(result)
        }
        .alert("Import Error", isPresented: Binding(get: { importError != nil }, set: { if !$0 { importError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(importError ?? "")
        }
    }

    private func workoutRow(_ workout: StructuredWorkout) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(workout.title).font(.headline)
                Text(workout.description)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                HStack(spacing: 12) {
                    Label("\(Int(workout.totalDurationSeconds / 60)) min", systemImage: "clock")
                    Label(String(format: "%.0f TSS", workout.estimatedTSS(ftpWatts: store.settings.ftpWatts)), systemImage: "flame")
                    Text("\(workout.steps.count) steps")
                }
                .font(.caption2)
                .foregroundStyle(.secondary)
            }
            Spacer()
            Button("Ride") {
                store.rideEngine.startRide(workout: workout, mode: .erg)
                store.selectedTab = .ride
            }
            .buttonStyle(.borderedProminent)
        }
        .padding(.vertical, 4)
    }

    private func handleZWOImport(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            let accessed = url.startAccessingSecurityScopedResource()
            defer { if accessed { url.stopAccessingSecurityScopedResource() } }
            do {
                let data = try Data(contentsOf: url)
                let workout = try ZWOParser.parse(data: data)
                modelContext.insert(SavedWorkoutEntity(workout: workout))
                try? modelContext.save()
                store.showToast("Imported \"\(workout.title)\"")
            } catch {
                importError = error.localizedDescription
            }
        case .failure(let error):
            importError = error.localizedDescription
        }
    }
}
