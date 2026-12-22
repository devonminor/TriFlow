import SwiftUI
import MapKit
import TriCore

/// Visual camera style for real-world Live World cycling courses.
public enum LiveWorldCameraStyle: String, CaseIterable, Identifiable, Sendable {
    case detailed3D = "3D Park"
    case satellite3D = "Satellite"
    case streetPOV = "Street POV"

    public var id: String { rawValue }

    public var icon: String {
        switch self {
        case .detailed3D: return "tree.fill"
        case .satellite3D: return "globe.americas.fill"
        case .streetPOV: return "binoculars.fill"
        }
    }
}

/// Native Apple MapKit 3D Road Chase & Street-Level Look Around ("Live World") stage.
/// Renders NYC Detailed City Experience (3D trees, paved drives, landmarks), photorealistic 3D satellite flyover,
/// or Apple Look Around street-level photography with an animated cyclist avatar riding strictly along the road.
public struct LiveWorldMapView: View {
    public let route: RouteCourse
    public let riderLatitude: Double
    public let riderLongitude: Double
    public let riderHeading: Double
    public let cameraStyle: LiveWorldCameraStyle
    public let isRiding: Bool
    public let cadenceRPM: Double
    public let gradePercent: Double

    @State private var cameraPosition: MapCameraPosition = .automatic
    @State private var lookAroundScene: MKLookAroundScene?
    @State private var lastLookAroundCoordinate: CLLocationCoordinate2D?
    @State private var lookAroundUnavailableHere: Bool = false
    @State private var lookAroundTask: Task<Void, Never>?
    @State private var pedalPulse: Bool = false

    public init(
        route: RouteCourse,
        riderLatitude: Double,
        riderLongitude: Double,
        riderHeading: Double,
        cameraStyle: LiveWorldCameraStyle = .detailed3D,
        isRiding: Bool = false,
        cadenceRPM: Double = 0,
        gradePercent: Double = 0
    ) {
        self.route = route
        self.riderLatitude = riderLatitude
        self.riderLongitude = riderLongitude
        self.riderHeading = riderHeading
        self.cameraStyle = cameraStyle
        self.isRiding = isRiding
        self.cadenceRPM = cadenceRPM
        self.gradePercent = gradePercent
    }

    private var routeCoordinates: [CLLocationCoordinate2D] {
        route.points.map { CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude) }
    }

    private var riderCoordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: riderLatitude, longitude: riderLongitude)
    }

    private var resolvedMapStyle: MapStyle {
        switch cameraStyle {
        case .detailed3D, .streetPOV:
            return .standard(elevation: .realistic, emphasis: .automatic, pointsOfInterest: .excludingAll)
        case .satellite3D:
            return .hybrid(elevation: .realistic, pointsOfInterest: .excludingAll)
        }
    }

    public var body: some View {
        ZStack {
            // Base 3D MapKit Chase Camera (also serves as seamless fallback when Street POV passes car-free interior segments)
            Map(position: $cameraPosition, interactionModes: .all) {
                if routeCoordinates.count >= 2 {
                    MapPolyline(coordinates: routeCoordinates)
                        .stroke(
                            LinearGradient(
                                colors: [Color(red: 0.05, green: 0.85, blue: 0.72), Color(red: 0.16, green: 0.52, blue: 1.0)],
                                startPoint: .leading,
                                endPoint: .trailing
                            ),
                            style: StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round)
                        )
                }

                Annotation("", coordinate: riderCoordinate) {
                    cyclistMapAvatar
                }
            }
            .mapStyle(resolvedMapStyle)

            // Street-Level Look Around Layer (real-world street photography + rear cyclist avatar HUD)
            if cameraStyle == .streetPOV, lookAroundScene != nil {
                LookAroundPreview(
                    scene: $lookAroundScene,
                    allowsNavigation: false,
                    showsRoadLabels: true,
                    pointsOfInterest: .excludingAll
                )
                .ignoresSafeArea()
                .allowsHitTesting(false)
                .transition(.opacity)

                // Overlaid cyclist avatar anchored above the bottom telemetry HUD
                VStack {
                    Spacer()
                    streetPOVAvatarHUD
                        .padding(.bottom, isRiding ? 235 : 220)
                }
                .allowsHitTesting(false)
            }

            // Subtle informational pill if Street POV hits a car-free interior park road without Look Around capture
            if cameraStyle == .streetPOV && lookAroundScene == nil && lookAroundUnavailableHere {
                VStack {
                    Spacer().frame(height: 108)
                    HStack(spacing: 6) {
                        Image(systemName: "tree.fill")
                            .foregroundStyle(.mint)
                        Text("Car-free park segment — 3D Park chase active")
                            .font(.caption2.weight(.semibold))
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(.ultraThinMaterial, in: Capsule())
                    Spacer()
                }
                .allowsHitTesting(false)
            }
        }
        .onAppear {
            updateCamera(animated: false)
            if cameraStyle == .streetPOV {
                refreshLookAroundIfNeeded(force: true)
            }
            startPedalPulseIfNeeded()
        }
        .onDisappear {
            lookAroundTask?.cancel()
        }
        .onChange(of: riderLatitude) { _, _ in
            updateCamera(animated: true)
            if cameraStyle == .streetPOV {
                refreshLookAroundIfNeeded(force: false)
            }
        }
        .onChange(of: riderLongitude) { _, _ in
            updateCamera(animated: true)
            if cameraStyle == .streetPOV {
                refreshLookAroundIfNeeded(force: false)
            }
        }
        .onChange(of: cameraStyle) { _, newStyle in
            updateCamera(animated: true)
            if newStyle == .streetPOV {
                refreshLookAroundIfNeeded(force: true)
            } else {
                lookAroundTask?.cancel()
            }
        }
        .onChange(of: isRiding) { _, _ in
            startPedalPulseIfNeeded()
        }
    }

    // MARK: - Animated Cyclist Avatars

    private var cyclistMapAvatar: some View {
        ZStack {
            // Subtle cadence pulse ring while actively pedaling
            Circle()
                .fill(Color(red: 0.05, green: 0.85, blue: 0.72).opacity(isRiding ? 0.30 : 0.16))
                .frame(width: pedalPulse && isRiding ? 46 : 34, height: pedalPulse && isRiding ? 46 : 34)
                .animation(.easeInOut(duration: 0.65).repeatForever(autoreverses: true), value: pedalPulse)

            // Cyclist badge
            Circle()
                .fill(
                    LinearGradient(
                        colors: [Color(red: 1.0, green: 0.45, blue: 0.22), Color(red: 0.96, green: 0.24, blue: 0.38)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: 28, height: 28)
                .overlay(Circle().stroke(Color.white, lineWidth: 2.5))
                .shadow(color: .black.opacity(0.45), radius: 5, y: 2)

            Image(systemName: "bicycle")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(.white)
        }
    }

    private var streetPOVAvatarHUD: some View {
        VStack(spacing: 4) {
            ZStack {
                Circle()
                    .fill(.ultraThinMaterial)
                    .frame(width: 62, height: 62)
                    .overlay(
                        Circle().stroke(
                            LinearGradient(colors: [.mint, .orange], startPoint: .topLeading, endPoint: .bottomTrailing),
                            lineWidth: 2.5
                        )
                    )
                Image(systemName: "figure.outdoor.cycle")
                    .font(.system(size: 28, weight: .semibold))
                    .foregroundStyle(.white)
                    .offset(y: (isRiding && pedalPulse) ? -1.5 : 1.5)
                    .animation(.easeInOut(duration: 0.4).repeatForever(autoreverses: true), value: pedalPulse)
            }
            .shadow(color: .black.opacity(0.45), radius: 10, y: 4)

            if abs(gradePercent) >= 0.4 {
                Text(String(format: "%+.1f%%", gradePercent))
                    .font(.caption2.bold().monospacedDigit())
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(gradePercent > 2.5 ? Color.orange.opacity(0.85) : Color.black.opacity(0.65), in: Capsule())
                    .foregroundStyle(.white)
            }
        }
    }

    // MARK: - Camera & Look Around Updates

    private func startPedalPulseIfNeeded() {
        pedalPulse = isRiding
    }

    private func updateCamera(animated: Bool) {
        let distance: CLLocationDistance = (cameraStyle == .detailed3D) ? 115 : 175
        let pitch: Double = (cameraStyle == .detailed3D) ? 74 : 68
        let camera = MapCamera(
            centerCoordinate: riderCoordinate,
            distance: distance,
            heading: riderHeading,
            pitch: pitch
        )
        if animated {
            withAnimation(.easeInOut(duration: 0.85)) {
                cameraPosition = .camera(camera)
            }
        } else {
            cameraPosition = .camera(camera)
        }
    }

    private func refreshLookAroundIfNeeded(force: Bool) {
        let current = riderCoordinate
        if !force, let last = lastLookAroundCoordinate {
            let movedMeters = CLLocation(latitude: last.latitude, longitude: last.longitude)
                .distance(from: CLLocation(latitude: current.latitude, longitude: current.longitude))
            if movedMeters < 22 { return }
        }
        lastLookAroundCoordinate = current

        lookAroundTask?.cancel()
        lookAroundTask = Task {
            let request = MKLookAroundSceneRequest(coordinate: current)
            do {
                let scene = try await request.scene
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    withAnimation(.easeInOut(duration: 0.35)) {
                        self.lookAroundScene = scene
                        self.lookAroundUnavailableHere = (scene == nil)
                    }
                }
            } catch {
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    self.lookAroundUnavailableHere = (self.lookAroundScene == nil)
                }
            }
        }
    }
}
