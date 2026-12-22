import SwiftUI
import MapKit
import TriCore

/// Visual camera style for real-world Live World cycling courses.
/// All modes use forward look-ahead camera offsets aligned to `riderHeading` so you always clearly see the road ahead.
public enum LiveWorldCameraStyle: String, CaseIterable, Identifiable, Sendable {
    case detailed3D = "3D Park"
    case satellite3D = "Satellite"
    case riderPOV = "Rider POV"

    public var id: String { rawValue }

    public var icon: String {
        switch self {
        case .detailed3D: return "tree.fill"
        case .satellite3D: return "globe.americas.fill"
        case .riderPOV: return "location.north.line.fill"
        }
    }
}

/// Native Apple MapKit 3D Live World stage with forward look-ahead camera framing.
/// Offsets the camera target ahead of the rider along `riderHeading` so:
/// 1. The rider avatar stays clearly visible in the upper-center viewport (never hidden behind bottom HUD cards),
/// 2. 300–500+ meters of upcoming road curves & 3D trees/buildings remain clearly visible in front of you, and
/// 3. GPX landmark/text cue pins appear right on the road ahead.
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
        case .detailed3D, .riderPOV:
            return .standard(elevation: .realistic, emphasis: .automatic, pointsOfInterest: .excludingAll)
        case .satellite3D:
            return .hybrid(elevation: .realistic, pointsOfInterest: .excludingAll)
        }
    }

    public var body: some View {
        Map(position: $cameraPosition, interactionModes: .all) {
            // Glowing paved road course polyline
            if routeCoordinates.count >= 2 {
                MapPolyline(coordinates: routeCoordinates)
                    .stroke(
                        Color(red: 0.06, green: 0.85, blue: 0.96).opacity(0.92),
                        style: StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round)
                    )
            }

            // Subtle cue / landmark markers along the course (from GPX <wpt> or park landmarks)
            ForEach(route.cues) { cue in
                let pt = route.point(atDistance: cue.distanceMeters)
                Annotation(
                    "",
                    coordinate: CLLocationCoordinate2D(latitude: pt.latitude, longitude: pt.longitude)
                ) {
                    Circle()
                        .fill(Color.cyan.opacity(0.85))
                        .frame(width: 9, height: 9)
                        .overlay(Circle().stroke(Color.white, lineWidth: 1.5))
                }
            }

            // Directional Cyclist Avatar with forward sight cone
            Annotation("", coordinate: riderCoordinate) {
                cyclistMapAvatar
            }
        }
        .mapStyle(resolvedMapStyle)
        .onAppear {
            updateCamera(animated: false)
            pedalPulse = isRiding
        }
        .onChange(of: riderLatitude) { _, _ in
            updateCamera(animated: true)
        }
        .onChange(of: riderLongitude) { _, _ in
            updateCamera(animated: true)
        }
        .onChange(of: cameraStyle) { _, _ in
            updateCamera(animated: true)
        }
        .onChange(of: isRiding) { _, riding in
            pedalPulse = riding
            updateCamera(animated: true)
        }
    }

    // MARK: - Directional Cyclist Avatar

    private var cyclistMapAvatar: some View {
        ZStack {
            // Forward direction chevron pointing UP (since the chase camera aligns heading = UP!)
            Image(systemName: "location.north.fill")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(Color.cyan)
                .offset(y: -24)
                .shadow(color: .black.opacity(0.6), radius: 3)

            // Cadence pulse aura
            Circle()
                .fill(Color.cyan.opacity(isRiding ? 0.30 : 0.16))
                .frame(width: pedalPulse && isRiding ? 44 : 34, height: pedalPulse && isRiding ? 44 : 34)
                .animation(.easeInOut(duration: 0.65).repeatForever(autoreverses: true), value: pedalPulse)

            // Crisp orange/coral cyclist badge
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
                .shadow(color: .black.opacity(0.5), radius: 5, y: 2)

            Image(systemName: "bicycle")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(.white)
        }
    }

    // MARK: - Forward Look-Ahead Camera Framing

    /// Computes a look-ahead camera target strictly ahead of the rider along `riderHeading`
    /// so the rider sits cleanly in the visible road area while showing a wide stretch of road ahead.
    private func updateCamera(animated: Bool) {
        let distance: CLLocationDistance
        let pitch: Double
        let lookAheadMeters: Double

        switch cameraStyle {
        case .detailed3D:
            // Wide, clear 3D Park view so you easily see curves, trees, and upcoming climbs
            distance = 350
            pitch = 64
            lookAheadMeters = 135
        case .satellite3D:
            // High-clarity aerial 3D satellite view
            distance = 430
            pitch = 60
            lookAheadMeters = 165
        case .riderPOV:
            // Low-angle forward-facing perspective straight down the paved park drive
            distance = 170
            pitch = 75
            lookAheadMeters = 105
        }

        let targetCoord = offsetCoordinate(
            from: riderCoordinate,
            distanceMeters: lookAheadMeters,
            bearingDegrees: riderHeading
        )

        let camera = MapCamera(
            centerCoordinate: targetCoord,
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

    private func offsetCoordinate(
        from origin: CLLocationCoordinate2D,
        distanceMeters: Double,
        bearingDegrees: Double
    ) -> CLLocationCoordinate2D {
        let earthRadius = 6_371_000.0
        let angularDist = distanceMeters / earthRadius
        let bearing = bearingDegrees * .pi / 180.0
        let lat1 = origin.latitude * .pi / 180.0
        let lon1 = origin.longitude * .pi / 180.0

        let lat2 = asin(sin(lat1) * cos(angularDist) + cos(lat1) * sin(angularDist) * cos(bearing))
        let lon2 = lon1 + atan2(
            sin(bearing) * sin(angularDist) * cos(lat1),
            cos(angularDist) - sin(lat1) * sin(lat2)
        )
        return CLLocationCoordinate2D(latitude: lat2 * 180.0 / .pi, longitude: lon2 * 180.0 / .pi)
    }
}
