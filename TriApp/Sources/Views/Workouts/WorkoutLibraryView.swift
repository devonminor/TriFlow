import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import TriCore

/// Structured ERG workout library with visual interval profiles, pre-ride plan inspection,
/// Quick Target Wattage launcher (e.g. hold 180W), and `.zwo` file importer.
public struct WorkoutLibraryView: View {
    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject private var store: TriFlowStore
    @Query(sort: \SavedWorkoutEntity.createdAt, order: .reverse) private var savedEntities: [SavedWorkoutEntity]

    @State private var quickWatts: Int = 180
    @State private var quickMinutes: Int = 45
    @State private var isImportingZWO = false
    @State private var showWorkoutBuilder = false
    @State private var importError: String?
    @State private var previewingWorkout: StructuredWorkout?

    public let onSelectionComplete: (() -> Void)?

    public init(onSelectionComplete: (() -> Void)? = nil) {
        self.onSelectionComplete = onSelectionComplete
    }

    private var importedWorkouts: [StructuredWorkout] {
        savedEntities.compactMap { $0.decodeWorkout() }
    }

    public var body: some View {
        List {
            Section("Create or Upload Workout") {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Build structured intervals visually or import from Zwift (.zwo), TrainingPeaks / Intervals.icu (.erg, .mrc), or JSON.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    HStack(spacing: 10) {
                        Button {
                            showWorkoutBuilder = true
                        } label: {
                            Label("Build Workout", systemImage: "slider.horizontal.3")
                                .font(.subheadline.bold())
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)

                        Button {
                            isImportingZWO = true
                        } label: {
                            Label("Upload File", systemImage: "doc.badge.plus")
                                .font(.subheadline.bold())
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                    }
                }
                .padding(.vertical, 4)
            }

            if store.rideEngine.activeWorkout != nil {
                Section {
                    Button(role: .destructive) {
                        store.rideEngine.prepareRide(workout: nil)
                        onSelectionComplete?()
                    } label: {
                        Label("Clear Active Workout (Switch to Free / Route SIM)", systemImage: "xmark.circle")
                    }
                }
            }

            Section("Quick ERG Hold (Instant Target Power)") {
                VStack(alignment: .leading, spacing: 12) {
                    Stepper("Target Power: \(quickWatts) W", value: $quickWatts, in: 60...600, step: 5)
                    Stepper("Duration: \(quickMinutes) min", value: $quickMinutes, in: 10...240, step: 5)
                    Button {
                        let quick = StructuredWorkout.quickERG(watts: quickWatts, durationMinutes: quickMinutes)
                        store.rideEngine.manualERGTargetWatts = quickWatts
                        store.rideEngine.startRide(workout: quick, mode: .erg)
                        store.selectedTab = .ride
                        onSelectionComplete?()
                    } label: {
                        Label("Ride \(quickWatts)W in ERG Mode", systemImage: "bolt.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                }
                .padding(.vertical, 6)
            }

            if !importedWorkouts.isEmpty {
                Section("My Custom & Uploaded Workouts") {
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
            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    showWorkoutBuilder = true
                } label: {
                    Label("Build", systemImage: "plus")
                }
                Button {
                    isImportingZWO = true
                } label: {
                    Label("Upload", systemImage: "square.and.arrow.down")
                }
            }
        }
        .sheet(isPresented: $showWorkoutBuilder) {
            WorkoutBuilderSheet(ftpWatts: store.settings.ftpWatts) { builtWorkout, startImmediately in
                modelContext.insert(SavedWorkoutEntity(workout: builtWorkout))
                try? modelContext.save()
                store.showToast("Saved \"\(builtWorkout.title)\" (\(builtWorkout.steps.count) blocks)")
                if startImmediately {
                    store.rideEngine.startRide(workout: builtWorkout, mode: .erg)
                    store.selectedTab = .ride
                    onSelectionComplete?()
                }
            }
            #if os(macOS)
            .frame(minWidth: 520, minHeight: 620)
            #endif
        }
        .sheet(item: $previewingWorkout) { workout in
            WorkoutPlanPreviewSheet(
                workout: workout,
                ftpWatts: store.settings.ftpWatts,
                onStartRide: {
                    store.rideEngine.startRide(workout: workout, mode: .erg)
                    store.selectedTab = .ride
                    onSelectionComplete?()
                },
                onLoadInCockpit: {
                    store.rideEngine.prepareRide(workout: workout)
                    store.selectedTab = .ride
                    onSelectionComplete?()
                }
            )
            #if os(macOS)
            .frame(minWidth: 460, minHeight: 560)
            #endif
        }
        .fileImporter(
            isPresented: $isImportingZWO,
            allowedContentTypes: [.item],
            allowsMultipleSelection: false
        ) { result in
            handleWorkoutImport(result)
        }
        .alert("Import Error", isPresented: Binding(get: { importError != nil }, set: { if !$0 { importError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(importError ?? "")
        }
    }

    private func workoutRow(_ workout: StructuredWorkout) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(workout.title)
                        .font(.headline)
                    Text(workout.description)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                Spacer(minLength: 8)
                Button("Preview") {
                    previewingWorkout = workout
                }
                .font(.caption.bold())
                .buttonStyle(.borderedProminent)
            }

            WorkoutIntervalProfileBar(
                workout: workout,
                ftpWatts: store.settings.ftpWatts,
                height: 36
            )

            HStack(spacing: 14) {
                Label("\(Int(workout.totalDurationSeconds / 60)) min", systemImage: "clock")
                Label(String(format: "%.0f TSS", workout.estimatedTSS(ftpWatts: store.settings.ftpWatts)), systemImage: "flame")
                Label("\(workout.steps.count) steps", systemImage: "list.bullet")
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 6)
        .contentShape(Rectangle())
        .onTapGesture {
            previewingWorkout = workout
        }
    }

    private func handleWorkoutImport(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            let accessed = url.startAccessingSecurityScopedResource()
            defer { if accessed { url.stopAccessingSecurityScopedResource() } }
            do {
                let data = try Data(contentsOf: url)
                let workout = try WorkoutFileImporter.importWorkout(
                    data: data,
                    fileName: url.lastPathComponent,
                    athleteFTPWatts: store.settings.ftpWatts
                )
                modelContext.insert(SavedWorkoutEntity(workout: workout))
                try? modelContext.save()
                store.showToast("Uploaded \"\(workout.title)\" (\(workout.steps.count) steps)")
                previewingWorkout = workout
            } catch {
                importError = error.localizedDescription
            }
        case .failure(let error):
            importError = error.localizedDescription
        }
    }
}
