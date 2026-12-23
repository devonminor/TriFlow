import SwiftUI
import SwiftData
import Charts
import UniformTypeIdentifiers
import TriCore

/// Dual Virtual Worlds & Real-World GPX Route Library with elevation profile previews and one-tap SIM launch.
public struct RouteLibraryView: View {
    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject private var store: TriFlowStore
    @Query(sort: \SavedRouteEntity.createdAt, order: .reverse) private var savedEntities: [SavedRouteEntity]

    @State private var isImportingGPX = false
    @State private var importError: String?

    public let onSelectionComplete: (() -> Void)?

    public init(onSelectionComplete: (() -> Void)? = nil) {
        self.onSelectionComplete = onSelectionComplete
    }

    private var units: UnitSystem { store.settings.unitSystem }
    private var importedRoutes: [RouteCourse] { savedEntities.compactMap { $0.decodeCourse() } }

    public var body: some View {
        List {
            Section("Upload GPX Route") {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Import any real-world .gpx road route — waypoints and descriptions automatically appear as on-screen cues while you ride.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Button {
                        isImportingGPX = true
                    } label: {
                        Label("Upload .gpx Route File", systemImage: "map.fill")
                            .font(.subheadline.bold())
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                }
                .padding(.vertical, 4)
            }

            if !importedRoutes.isEmpty {
                Section("My Uploaded GPX Courses") {
                    ForEach(importedRoutes) { route in
                        routeRow(route, preferredWorld: .liveMap3D)
                    }
                }
            }

            Section("Built-in Road & Virtual Courses") {
                ForEach(RouteCourse.builtInCourses) { route in
                    routeRow(route, preferredWorld: route.isRealWorldGPX ? .liveMap3D : .virtual3D)
                }
            }
        }
        .navigationTitle("Routes & GPX")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    isImportingGPX = true
                } label: {
                    Label("Upload .gpx", systemImage: "map.fill")
                }
            }
        }
        .fileImporter(
            isPresented: $isImportingGPX,
            allowedContentTypes: [.item],
            allowsMultipleSelection: false
        ) { result in
            handleGPXImport(result)
        }
        .alert("GPX Import Error", isPresented: Binding(get: { importError != nil }, set: { if !$0 { importError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(importError ?? "")
        }
    }

    private func routeRow(_ route: RouteCourse, preferredWorld: WorldDisplayMode) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(route.name).font(.headline)
                        Text(route.isRealWorldGPX ? "LIVE" : "VIRTUAL")
                            .font(.caption2.bold())
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(route.isRealWorldGPX ? Color.cyan.opacity(0.2) : Color.purple.opacity(0.2), in: Capsule())
                            .foregroundStyle(route.isRealWorldGPX ? .cyan : .purple)
                    }
                    Text(route.summary)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                Spacer()
                Menu("Select") {
                    Button("Load in Live World (3D Map)") {
                        store.rideEngine.prepareRide(workout: store.rideEngine.activeWorkout, route: route, world: .liveMap3D)
                        store.selectedTab = .ride
                        onSelectionComplete?()
                    }
                    Button("Load in Virtual World (60 FPS 3D)") {
                        store.rideEngine.prepareRide(workout: store.rideEngine.activeWorkout, route: route, world: .virtual3D)
                        store.selectedTab = .ride
                        onSelectionComplete?()
                    }
                    Button("Start Riding Immediately") {
                        launch(route: route, world: preferredWorld)
                    }
                }
                .buttonStyle(.borderedProminent)
            }

            // Compact Elevation Profile Preview
            if route.points.count >= 2 {
                Chart(route.points, id: \.distanceMeters) { pt in
                    AreaMark(
                        x: .value("Distance", units.formatDistance(meters: pt.distanceMeters)),
                        y: .value("Elevation", units.formatElevation(meters: pt.elevationMeters))
                    )
                    .foregroundStyle(LinearGradient(colors: [.orange.opacity(0.45), .clear], startPoint: .top, endPoint: .bottom))
                    LineMark(
                        x: .value("Distance", units.formatDistance(meters: pt.distanceMeters)),
                        y: .value("Elevation", units.formatElevation(meters: pt.elevationMeters))
                    )
                    .foregroundStyle(.orange)
                }
                .chartXAxis(.hidden)
                .chartYAxis(.hidden)
                .frame(height: 44)
            }

            HStack(spacing: 12) {
                Label(String(format: "%.1f %@", units.formatDistance(meters: route.totalDistanceMeters), units.distanceSymbol), systemImage: "point.topleft.down.curvedto.point.bottomright.up")
                Label(String(format: "+%.0f %@", units.formatElevation(meters: route.totalElevationGainMeters), units.elevationSymbol), systemImage: "mountain.2")
                Label(String(format: "Max %.1f%%", route.maxGradePercent), systemImage: "arrow.up.right")
                if !route.cues.isEmpty {
                    Label("\(route.cues.count) cues", systemImage: "signpost.right.fill")
                        .foregroundStyle(.cyan)
                }
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
            .lineLimit(1)
        }
        .padding(.vertical, 6)
    }

    private func launch(route: RouteCourse, world: WorldDisplayMode) {
        store.rideEngine.startRide(workout: nil, route: route, mode: .freeRide, world: world)
        store.selectedTab = .ride
        onSelectionComplete?()
    }

    private func handleGPXImport(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            let accessed = url.startAccessingSecurityScopedResource()
            defer { if accessed { url.stopAccessingSecurityScopedResource() } }
            do {
                let data = try Data(contentsOf: url)
                let fallbackName = url.deletingPathExtension().lastPathComponent
                let course = try GPXRouteImporter.importGPX(data: data, fallbackName: fallbackName)
                modelContext.insert(SavedRouteEntity(course: course))
                try? modelContext.save()
                store.showToast("Imported GPX \"\(course.name)\"")
            } catch {
                importError = error.localizedDescription
            }
        case .failure(let error):
            importError = error.localizedDescription
        }
    }
}
