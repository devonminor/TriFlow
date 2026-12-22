import SwiftUI
import MapKit
import TriCore

/// Native Apple MapKit 3D Satellite Flyover ("Live World") view for pre-riding imported GPX courses.
/// Follows the rider's exact virtual position along the real-world GPS polyline with a tilted 3D chase camera.
public struct LiveWorldMapView: View {
    public let route: RouteCourse
    public let riderLatitude: Double
    public let riderLongitude: Double
    public let riderHeading: Double

    @State private var cameraPosition: MapCameraPosition = .automatic

    public init(
        route: RouteCourse,
        riderLatitude: Double,
        riderLongitude: Double,
        riderHeading: Double
    ) {
        self.route = route
        self.riderLatitude = riderLatitude
        self.riderLongitude = riderLongitude
        self.riderHeading = riderHeading
    }

    private var routeCoordinates: [CLLocationCoordinate2D] {
        route.points.map { CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude) }
    }

    private var riderCoordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: riderLatitude, longitude: riderLongitude)
    }

    public var body: some View {
        Map(position: $cameraPosition) {
            if routeCoordinates.count >= 2 {
                MapPolyline(coordinates: routeCoordinates)
                    .stroke(.cyan, style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
            }

            Annotation("You", coordinate: riderCoordinate) {
                ZStack {
                    Circle()
                        .fill(Color.orange.opacity(0.35))
                        .frame(width: 28, height: 28)
                    Circle()
                        .fill(Color.orange)
                        .frame(width: 14, height: 14)
                        .overlay(Circle().stroke(Color.white, lineWidth: 2))
                }
            }
        }
        .mapStyle(.imagery(elevation: .realistic))
        .onAppear {
            updateCamera(animated: false)
        }
        .onChange(of: riderLatitude) { _, _ in
            updateCamera(animated: true)
        }
        .onChange(of: riderLongitude) { _, _ in
            updateCamera(animated: true)
        }
    }

    private func updateCamera(animated: Bool) {
        let camera = MapCamera(
            centerCoordinate: riderCoordinate,
            distance: 320,
            heading: riderHeading,
            pitch: 62
        )
        if animated {
            withAnimation(.easeInOut(duration: 0.9)) {
                cameraPosition = .camera(camera)
            }
        } else {
            cameraPosition = .camera(camera)
        }
    }
}
