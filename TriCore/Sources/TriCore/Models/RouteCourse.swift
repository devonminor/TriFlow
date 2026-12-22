import Foundation

/// Visual biome for procedural 3D Virtual Worlds (SceneKit).
public enum VirtualWorldTheme: String, Codable, CaseIterable, Identifiable, Sendable {
    case coastalIsland
    case alpineCol
    case desertCanyon
    case sunsetVelodrome

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .coastalIsland: return "Coastal Island"
        case .alpineCol: return "Alpine Col"
        case .desertCanyon: return "Desert Canyon"
        case .sunsetVelodrome: return "Sunset Velodrome"
        }
    }
}

/// A smoothed point along a real (GPX/FIT) or virtual route course.
public struct RouteTrackPoint: Codable, Equatable, Sendable {
    public var distanceMeters: Double
    public var latitude: Double
    public var longitude: Double
    public var elevationMeters: Double
    /// Smoothed road grade in percent (e.g., 5.5 = +5.5% climb, -3.0 = -3% descent).
    public var gradePercent: Double
    /// Heading in degrees (0–360, clockwise from North) for Live World 3D chase camera.
    public var headingDegrees: Double

    public init(
        distanceMeters: Double,
        latitude: Double,
        longitude: Double,
        elevationMeters: Double,
        gradePercent: Double,
        headingDegrees: Double = 0
    ) {
        self.distanceMeters = distanceMeters
        self.latitude = latitude
        self.longitude = longitude
        self.elevationMeters = elevationMeters
        self.gradePercent = gradePercent
        self.headingDegrees = headingDegrees
    }
}

/// A rideable route course — either a real-world imported GPX (Live World) or a built-in Virtual World course.
public struct RouteCourse: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var name: String
    public var summary: String
    public var isRealWorldGPX: Bool
    public var virtualTheme: VirtualWorldTheme
    public var totalDistanceMeters: Double
    public var totalElevationGainMeters: Double
    public var maxGradePercent: Double
    public var points: [RouteTrackPoint]

    public init(
        id: UUID = UUID(),
        name: String,
        summary: String,
        isRealWorldGPX: Bool,
        virtualTheme: VirtualWorldTheme = .coastalIsland,
        totalDistanceMeters: Double,
        totalElevationGainMeters: Double,
        maxGradePercent: Double,
        points: [RouteTrackPoint]
    ) {
        self.id = id
        self.name = name
        self.summary = summary
        self.isRealWorldGPX = isRealWorldGPX
        self.virtualTheme = virtualTheme
        self.totalDistanceMeters = totalDistanceMeters
        self.totalElevationGainMeters = totalElevationGainMeters
        self.maxGradePercent = maxGradePercent
        self.points = points
    }

    /// Interpolates exact elevation, grade, lat/lon, and heading at any distance along the route.
    public func point(atDistance distance: Double, loop: Bool = true) -> RouteTrackPoint {
        guard !points.isEmpty else {
            return RouteTrackPoint(distanceMeters: 0, latitude: 37.7749, longitude: -122.4194, elevationMeters: 0, gradePercent: 0)
        }
        guard points.count > 1, totalDistanceMeters > 0 else { return points[0] }

        let d: Double
        if loop {
            let mod = distance.truncatingRemainder(dividingBy: totalDistanceMeters)
            d = mod >= 0 ? mod : mod + totalDistanceMeters
        } else {
            d = min(max(0, distance), totalDistanceMeters)
        }

        // Binary search for segment containing distance d
        var low = 0
        var high = points.count - 1
        while low + 1 < high {
            let mid = (low + high) / 2
            if points[mid].distanceMeters <= d {
                low = mid
            } else {
                high = mid
            }
        }

        let p0 = points[low]
        let p1 = points[high]
        let segLen = max(0.001, p1.distanceMeters - p0.distanceMeters)
        let t = min(1.0, max(0.0, (d - p0.distanceMeters) / segLen))

        let lat = p0.latitude + (p1.latitude - p0.latitude) * t
        let lon = p0.longitude + (p1.longitude - p0.longitude) * t
        let elev = p0.elevationMeters + (p1.elevationMeters - p0.elevationMeters) * t
        let grade = p0.gradePercent + (p1.gradePercent - p0.gradePercent) * t

        // Shortest-angle interpolation for heading
        var deltaHeading = p1.headingDegrees - p0.headingDegrees
        if deltaHeading > 180 { deltaHeading -= 360 }
        if deltaHeading < -180 { deltaHeading += 360 }
        let heading = (p0.headingDegrees + deltaHeading * t + 360).truncatingRemainder(dividingBy: 360)

        return RouteTrackPoint(
            distanceMeters: d,
            latitude: lat,
            longitude: lon,
            elevationMeters: elev,
            gradePercent: grade,
            headingDegrees: heading
        )
    }

    /// Built-in Virtual Worlds & Real-World Sample Routes so users can ride both modes immediately.
    public static let builtInCourses: [RouteCourse] = [
        makeProceduralCourse(
            name: "Pacific Coast Loop (Virtual Island)",
            summary: "Rolling oceanfront roads with gentle 3–5% coastal rollers — ideal for Zone 2 or tempo.",
            isRealWorldGPX: false,
            theme: .coastalIsland,
            originLat: 36.5552,
            originLon: -121.9233,
            totalMeters: 18_000,
            profile: { fraction in
                25.0 + 35.0 * sin(fraction * .pi * 4.0) + 18.0 * sin(fraction * .pi * 10.0)
            }
        ),
        makeProceduralCourse(
            name: "Col du TriFlow (Virtual Alpine Climb)",
            summary: "Sustained alpine climb peaking at 9.5% — great test for your 24-speed virtual shifting.",
            isRealWorldGPX: false,
            theme: .alpineCol,
            originLat: 45.0910,
            originLon: 6.0698,
            totalMeters: 12_000,
            profile: { fraction in
                if fraction < 0.75 {
                    let climb = fraction / 0.75
                    return 800.0 + 620.0 * climb + 22.0 * sin(climb * .pi * 6.0)
                } else {
                    let descent = (fraction - 0.75) / 0.25
                    return 1420.0 - 400.0 * descent
                }
            }
        ),
        makeProceduralCourse(
            name: "Red Rock Canyon TT (Virtual Desert)",
            summary: "Fast, aerodynamic triathlon time-trial loop with long false flats and punchy risers.",
            isRealWorldGPX: false,
            theme: .desertCanyon,
            originLat: 36.1357,
            originLon: -115.4272,
            totalMeters: 20_000,
            profile: { fraction in
                950.0 + 95.0 * sin(fraction * .pi * 2.0) + 15.0 * cos(fraction * .pi * 8.0)
            }
        ),
        makeProceduralCourse(
            name: "Marin Headlands Coastal Preview (Live Map)",
            summary: "Real-world GPS coordinates overlooking the Golden Gate — launch in Live World for 3D satellite flyover.",
            isRealWorldGPX: true,
            theme: .coastalIsland,
            originLat: 37.8270,
            originLon: -122.4995,
            totalMeters: 10_500,
            profile: { fraction in
                30.0 + 210.0 * pow(sin(fraction * .pi), 1.4)
            }
        )
    ]

    private static func makeProceduralCourse(
        name: String,
        summary: String,
        isRealWorldGPX: Bool,
        theme: VirtualWorldTheme,
        originLat: Double,
        originLon: Double,
        totalMeters: Double,
        profile: (Double) -> Double
    ) -> RouteCourse {
        let segments = 200
        let stepMeters = totalMeters / Double(segments)
        let radiusDeg = (totalMeters / (2.0 * .pi)) / 111_320.0

        var points: [RouteTrackPoint] = []
        var totalGain = 0.0
        var maxGrade = 0.0

        for i in 0...segments {
            let frac = Double(i) / Double(segments)
            let angle = frac * 2.0 * .pi
            let lat = originLat + radiusDeg * sin(angle)
            let lon = originLon + (radiusDeg / cos(originLat * .pi / 180.0)) * cos(angle)
            let elev = profile(frac)
            let dist = Double(i) * stepMeters

            var grade = 0.0
            if i > 0 {
                let dElev = elev - points[i - 1].elevationMeters
                if dElev > 0 { totalGain += dElev }
                grade = max(-10.0, min(16.0, (dElev / stepMeters) * 100.0))
                maxGrade = max(maxGrade, grade)
            }

            // Tangent heading along loop
            let heading = ((angle * 180.0 / .pi) + 90.0).truncatingRemainder(dividingBy: 360.0)
            points.append(
                RouteTrackPoint(
                    distanceMeters: dist,
                    latitude: lat,
                    longitude: lon,
                    elevationMeters: elev,
                    gradePercent: grade,
                    headingDegrees: heading
                )
            )
        }

        return RouteCourse(
            name: name,
            summary: summary,
            isRealWorldGPX: isRealWorldGPX,
            virtualTheme: theme,
            totalDistanceMeters: totalMeters,
            totalElevationGainMeters: totalGain,
            maxGradePercent: maxGrade,
            points: points
        )
    }
}
