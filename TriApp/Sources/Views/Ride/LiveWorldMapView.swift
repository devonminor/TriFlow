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

/// Native Apple MapKit 3D Live World stage with smooth 15 Hz linear forward interpolation between 1 Hz telemetry ticks,
/// forward look-ahead camera framing, directional cyclist avatar, and live upcoming-slope elevation pill.
public struct LiveWorldMapView: View {
    public let route: RouteCourse
    public let distanceMeters: Double
    public let speedMPS: Double
    public let cameraStyle: LiveWorldCameraStyle
    public let isRiding: Bool
    public let cadenceRPM: Double
    public let gradePercent: Double

    @State private var cameraPosition: MapCameraPosition = .automatic
    @State private var visualDistance: Double = 0
    @State private var lastAnchorDate: Date = Date()
    @State private var pedalPulse: Bool = false

    public init(
        route: RouteCourse,
        distanceMeters: Double,
        speedMPS: Double,
        cameraStyle: LiveWorldCameraStyle = .detailed3D,
        isRiding: Bool = false,
        cadenceRPM: Double = 0,
        gradePercent: Double = 0
    ) {
        self.route = route
        self.distanceMeters = distanceMeters
        self.speedMPS = speedMPS
        self.cameraStyle = cameraStyle
        self.isRiding = isRiding
        self.cadenceRPM = cadenceRPM
        self.gradePercent = gradePercent
    }

    private var routeCoordinates: [CLLocationCoordinate2D] {
        route.points.map { CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude) }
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
        TimelineView(.animation(minimumInterval: 1.0 / 15.0, paused: !isRiding)) { timeline in
            let interpolatedDist = interpolatedDistance(at: timeline.date)
            let livePt = route.point(atDistance: interpolatedDist)
            let riderCoord = CLLocationCoordinate2D(latitude: livePt.latitude, longitude: livePt.longitude)

            ZStack(alignment: .topTrailing) {
                Map(position: $cameraPosition, interactionModes: .all) {
                    if routeCoordinates.count >= 2 {
                        MapPolyline(coordinates: routeCoordinates)
                            .stroke(
                                Color(red: 0.06, green: 0.85, blue: 0.96).opacity(0.92),
                                style: StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round)
                            )
                    }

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

                    Annotation("", coordinate: riderCoord) {
                        cyclistMapAvatar
                    }
                }
                .mapStyle(resolvedMapStyle)
                .mapControls {}
                .onChange(of: timeline.date) { _, now in
                    let d = interpolatedDistance(at: now)
                    let p = route.point(atDistance: d)
                    updateCamera(
                        riderCoord: CLLocationCoordinate2D(latitude: p.latitude, longitude: p.longitude),
                        heading: p.headingDegrees,
                        animated: false
                    )
                }

                // Live upcoming-hill & slope mini horizon profile
                UpcomingSlopePill(
                    route: route,
                    distanceMeters: interpolatedDist,
                    currentGradePercent: livePt.gradePercent
                )
                .padding(.top, 102)
                .padding(.trailing, 14)
                .allowsHitTesting(false)
            }
        }
        .onAppear {
            visualDistance = distanceMeters
            lastAnchorDate = Date()
            pedalPulse = isRiding
            let p = route.point(atDistance: distanceMeters)
            updateCamera(
                riderCoord: CLLocationCoordinate2D(latitude: p.latitude, longitude: p.longitude),
                heading: p.headingDegrees,
                animated: false
            )
        }
        .onChange(of: distanceMeters) { _, newDist in
            visualDistance = newDist
            lastAnchorDate = Date()
        }
        .onChange(of: cameraStyle) { _, _ in
            let p = route.point(atDistance: visualDistance)
            updateCamera(
                riderCoord: CLLocationCoordinate2D(latitude: p.latitude, longitude: p.longitude),
                heading: p.headingDegrees,
                animated: true
            )
        }
        .onChange(of: isRiding) { _, riding in
            pedalPulse = riding
            lastAnchorDate = Date()
        }
    }

    private func interpolatedDistance(at now: Date) -> Double {
        guard isRiding else { return distanceMeters }
        let dt = min(1.2, max(0.0, now.timeIntervalSince(lastAnchorDate)))
        return visualDistance + speedMPS * dt
    }

    // MARK: - Directional Cyclist Avatar

    private var cyclistMapAvatar: some View {
        ZStack {
            Image(systemName: "location.north.fill")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(Color.cyan)
                .offset(y: -24)
                .shadow(color: .black.opacity(0.6), radius: 3)

            Circle()
                .fill(Color.cyan.opacity(isRiding ? 0.30 : 0.16))
                .frame(width: pedalPulse && isRiding ? 44 : 34, height: pedalPulse && isRiding ? 44 : 34)
                .animation(.easeInOut(duration: 0.65).repeatForever(autoreverses: true), value: pedalPulse)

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

    private func updateCamera(riderCoord: CLLocationCoordinate2D, heading: Double, animated: Bool) {
        let distance: CLLocationDistance
        let pitch: Double
        let lookAheadMeters: Double

        switch cameraStyle {
        case .detailed3D:
            distance = 350
            pitch = 64
            lookAheadMeters = 135
        case .satellite3D:
            distance = 430
            pitch = 60
            lookAheadMeters = 165
        case .riderPOV:
            distance = 175
            pitch = 74
            lookAheadMeters = 105
        }

        let targetCoord = offsetCoordinate(
            from: riderCoord,
            distanceMeters: lookAheadMeters,
            bearingDegrees: heading
        )

        let camera = MapCamera(
            centerCoordinate: targetCoord,
            distance: distance,
            heading: heading,
            pitch: pitch
        )

        if animated {
            withAnimation(.easeInOut(duration: 0.45)) {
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
