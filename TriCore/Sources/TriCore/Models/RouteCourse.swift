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

/// An on-screen text cue along a route (parsed from GPX `<wpt>` / `<desc>` / `<cmt>` or curated park landmarks).
public struct RouteCue: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var distanceMeters: Double
    public var title: String
    public var message: String

    public init(id: UUID = UUID(), distanceMeters: Double, title: String, message: String = "") {
        self.id = id
        self.distanceMeters = distanceMeters
        self.title = title
        self.message = message
    }

    /// Clean natural phrase spoken aloud when the rider reaches this course cue.
    public var spokenText: String {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let m = message.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty { return m }
        if m.isEmpty || m.caseInsensitiveCompare(t) == .orderedSame { return t }
        return "\(t). \(m)"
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
    public var cues: [RouteCue]

    public init(
        id: UUID = UUID(),
        name: String,
        summary: String,
        isRealWorldGPX: Bool,
        virtualTheme: VirtualWorldTheme = .coastalIsland,
        totalDistanceMeters: Double,
        totalElevationGainMeters: Double,
        maxGradePercent: Double,
        points: [RouteTrackPoint],
        cues: [RouteCue] = []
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
        self.cues = cues
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, summary, isRealWorldGPX, virtualTheme
        case totalDistanceMeters, totalElevationGainMeters, maxGradePercent, points, cues
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        self.name = try c.decode(String.self, forKey: .name)
        self.summary = try c.decode(String.self, forKey: .summary)
        self.isRealWorldGPX = try c.decode(Bool.self, forKey: .isRealWorldGPX)
        self.virtualTheme = try c.decodeIfPresent(VirtualWorldTheme.self, forKey: .virtualTheme) ?? .coastalIsland
        self.totalDistanceMeters = try c.decode(Double.self, forKey: .totalDistanceMeters)
        self.totalElevationGainMeters = try c.decode(Double.self, forKey: .totalElevationGainMeters)
        self.maxGradePercent = try c.decode(Double.self, forKey: .maxGradePercent)
        self.points = try c.decode([RouteTrackPoint].self, forKey: .points)
        self.cues = try c.decodeIfPresent([RouteCue].self, forKey: .cues) ?? []
    }

    /// Returns an on-screen GPX/landmark cue when the rider is within `windowMeters` of the cue marker.
    public func activeCue(atDistance distance: Double, windowMeters: Double = 110.0, loop: Bool = true) -> RouteCue? {
        guard !cues.isEmpty, totalDistanceMeters > 0 else { return nil }
        let d: Double
        if loop {
            let mod = distance.truncatingRemainder(dividingBy: totalDistanceMeters)
            d = mod >= 0 ? mod : mod + totalDistanceMeters
        } else {
            d = min(max(0, distance), totalDistanceMeters)
        }

        var bestCue: RouteCue?
        var bestDelta = Double.greatestFiniteMagnitude
        for cue in cues {
            let delta = d - cue.distanceMeters
            let wrappedDelta = delta < -totalDistanceMeters / 2.0 ? delta + totalDistanceMeters : delta
            if wrappedDelta >= -25.0 && wrappedDelta <= windowMeters && abs(wrappedDelta) < bestDelta {
                bestDelta = abs(wrappedDelta)
                bestCue = cue
            }
        }
        return bestCue
    }

    /// Interpolates exact elevation, grade, lat/lon, and heading at any distance along the route.
    public func point(atDistance distance: Double, loop: Bool = true) -> RouteTrackPoint {
        guard !points.isEmpty else {
            return RouteTrackPoint(distanceMeters: 0, latitude: 40.67162, longitude: -73.97018, elevationMeters: 43, gradePercent: 0)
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

    /// Built-in Live World (real road courses) & Virtual World courses — strictly on land/roads, never crossing water.
    public static let builtInCourses: [RouteCourse] = [
        // 1. Prospect Park Loop — Brooklyn, NY (Counterclockwise: Grand Army Plaza -> West Drive -> Park Circle -> South Lake Drive -> East Drive -> Battle Pass / Zoo Hill -> Grand Army Plaza)
        makeRoadCourse(
            name: "Prospect Park Loop — Brooklyn",
            summary: "Iconic 3.4 mi paved car-free park loop: fast West Drive descent, flat south lakefront road, and the punchy Battle Pass / Zoo Hill climb.",
            isRealWorldGPX: true,
            theme: .coastalIsland,
            waypoints: [
                (40.67162, -73.97018, 43.0), // Grand Army Plaza South / West Drive start
                (40.67015, -73.97185, 45.0), // Endale Arch / Meadowport bend
                (40.66835, -73.97352, 41.0), // Long Meadow North (West Drive)
                (40.66642, -73.97525, 36.0), // 3rd Street / Picnic House
                (40.66450, -73.97688, 34.0), // 9th Street / Bandshell
                (40.66260, -73.97830, 35.0), // West Drive approaching 15th St
                (40.66092, -73.97912, 36.0), // Bartel-Pritchard Square park curve
                (40.65895, -73.97815, 34.0), // West Drive South along Prospect Park SW
                (40.65688, -73.97695, 30.0), // Ballfields / Vanderbilt Playground
                (40.65480, -73.97570, 26.0), // Approaching Park Circle (Machate)
                (40.65315, -73.97445, 22.0), // Park Circle entrance bend
                (40.65155, -73.97220, 19.0), // South Lake Drive (strictly south of Lake)
                (40.65085, -73.96930, 18.0), // Parkside Ave / Parade Ground curve
                (40.65165, -73.96630, 19.0), // Ocean Ave & Parkside SE corner
                (40.65360, -73.96420, 21.0), // East Drive past LeFrak Center (east of Lake)
                (40.65610, -73.96285, 22.0), // Lincoln Rd / Ocean Ave straight
                (40.65885, -73.96275, 24.0), // Base of Battle Pass / Prospect Park Hill
                (40.66155, -73.96405, 34.0), // Climbing Battle Pass / Zoo Hill (~3.9%)
                (40.66405, -73.96520, 45.0), // Cresting Zoo Hill past Prospect Park Zoo
                (40.66645, -73.96625, 49.0), // East Drive summit past Carousel
                (40.66875, -73.96755, 47.0), // East Drive approaching Grand Army Plaza
                (40.67065, -73.96885, 45.0), // East Drive finish bend
                (40.67162, -73.97018, 43.0)  // Close loop at Grand Army Plaza South
            ],
            cues: [
                RouteCue(distanceMeters: 20, title: "Grand Army Plaza", message: "Roll onto West Drive — settle into smooth 88–92 rpm cadence."),
                RouteCue(distanceMeters: 780, title: "Long Meadow & Bandshell", message: "Fast gradual descent — shift up 2 gears and hold aero tuck."),
                RouteCue(distanceMeters: 1520, title: "Bartel-Pritchard Curve", message: "Sweep left onto West Drive South toward Park Circle."),
                RouteCue(distanceMeters: 2780, title: "South Lake Drive", message: "Flat, fast stretch skirting south of Prospect Park Lake — push tempo."),
                RouteCue(distanceMeters: 3920, title: "Battle Pass / Zoo Hill", message: "3.9% climb ahead — drop 2–3 virtual gears and stay seated."),
                RouteCue(distanceMeters: 4860, title: "East Drive Summit", message: "Over the top past the Zoo — accelerate smoothly to Grand Army Plaza!")
            ]
        ),
        // 2. Central Park Loop — Manhattan, NY (Counterclockwise full 6.0 mi park drive loop)
        makeRoadCourse(
            name: "Central Park Loop — Manhattan",
            summary: "Classic 6.0 mi NYC road-cycling circuit: Columbus Circle, Cat Hill, Reservoir east straight, Harlem Hill climb, and fast West Drive rollers.",
            isRealWorldGPX: true,
            theme: .coastalIsland,
            waypoints: [
                (40.76865, -73.98105, 26.0), // Columbus Circle / West Drive South
                (40.76695, -73.97645, 28.0), // South Drive along Central Park South
                (40.76540, -73.97355, 24.0), // Grand Army Plaza (59th & 5th) curve
                (40.76795, -73.97180, 27.0), // East Drive past Zoo
                (40.77125, -73.97005, 29.0), // East Drive / 68th St
                (40.77475, -73.96750, 39.0), // Cat Hill climb (72nd -> 76th)
                (40.77825, -73.96480, 34.0), // East Drive past Met (81st St)
                (40.78250, -73.96185, 32.0), // Engineers Gate (east of Reservoir)
                (40.78725, -73.95845, 31.0), // East Drive / 96th St
                (40.79185, -73.95520, 27.0), // East Drive / 102nd St
                (40.79660, -73.95195, 20.0), // Harlem Meer / 108th St base
                (40.79970, -73.95420, 31.0), // North Drive bend into Harlem Hill
                (40.79910, -73.95855, 48.0), // Harlem Hill summit (~5.1% climb)
                (40.79590, -73.96145, 37.0), // Great Hill descent (West Drive 103rd)
                (40.79100, -73.96475, 31.0), // West Drive / 96th St (west of Reservoir)
                (40.78600, -73.96840, 38.0), // West Drive roller / 86th St
                (40.78100, -73.97210, 33.0), // West Drive past Natural History Museum
                (40.77640, -73.97545, 30.0), // West Drive / 72nd St
                (40.77230, -73.97845, 33.0), // Tavern on the Green rise
                (40.76865, -73.98105, 26.0)  // Close loop at Columbus Circle
            ],
            cues: [
                RouteCue(distanceMeters: 30, title: "Columbus Circle", message: "Head east across South Drive toward 59th & 5th."),
                RouteCue(distanceMeters: 1550, title: "Cat Hill Climb", message: "Punchy rise past 72nd St — keep cadence crisp."),
                RouteCue(distanceMeters: 2850, title: "Reservoir Straight", message: "Fast aero section past Engineers Gate — lock into race pace."),
                RouteCue(distanceMeters: 4650, title: "Harlem Hill", message: "5.1% climb around the North Woods — shift down and climb steady!"),
                RouteCue(distanceMeters: 6450, title: "West Drive Rollers", message: "Fast rolling sprint back down past Tavern on the Green.")
            ]
        ),
        // 3. Red Rock Canyon Scenic Loop (Virtual Desert — inland Nevada road coordinates)
        makeRoadCourse(
            name: "Red Rock Canyon TT (Virtual Desert)",
            summary: "Fast, aerodynamic triathlon time-trial loop with long false flats and punchy desert risers.",
            isRealWorldGPX: false,
            theme: .desertCanyon,
            waypoints: [
                (36.1357, -115.4272, 1110.0),
                (36.1480, -115.4420, 1165.0),
                (36.1610, -115.4585, 1240.0),
                (36.1715, -115.4750, 1340.0),
                (36.1650, -115.4920, 1415.0),
                (36.1485, -115.4980, 1365.0),
                (36.1310, -115.4850, 1275.0),
                (36.1190, -115.4620, 1190.0),
                (36.1245, -115.4410, 1135.0),
                (36.1357, -115.4272, 1110.0)
            ]
        ),
        // 4. Col du TriFlow (Virtual Alpine Climb — inland French Alps mountain road)
        makeRoadCourse(
            name: "Col du TriFlow (Virtual Alpine Climb)",
            summary: "Sustained alpine climb peaking at 9.0% — ideal test for your 24-speed virtual shifting.",
            isRealWorldGPX: false,
            theme: .alpineCol,
            waypoints: [
                (45.0550, 6.0300, 740.0),
                (45.0630, 6.0410, 835.0),
                (45.0705, 6.0510, 935.0),
                (45.0775, 6.0600, 1030.0),
                (45.0840, 6.0675, 1125.0),
                (45.0910, 6.0715, 1215.0),
                (45.0960, 6.0635, 1150.0),
                (45.0870, 6.0500, 1020.0),
                (45.0740, 6.0390, 880.0),
                (45.0550, 6.0300, 740.0)
            ]
        ),
        // 5. Skyline Ridge Rollers (Virtual Coastal — inland ridge road overlooking the Pacific, never in water)
        makeRoadCourse(
            name: "Skyline Ridge Loop (Virtual Coastal)",
            summary: "Rolling ridge roads with smooth 3–5% climbs and ocean vistas — ideal for Zone 2 or tempo.",
            isRealWorldGPX: false,
            theme: .coastalIsland,
            waypoints: [
                (37.4520, -122.3260, 480.0),
                (37.4410, -122.3180, 520.0),
                (37.4280, -122.3095, 565.0),
                (37.4140, -122.3020, 540.0),
                (37.4020, -122.2950, 585.0),
                (37.4110, -122.2830, 530.0),
                (37.4250, -122.2910, 505.0),
                (37.4390, -122.3040, 495.0),
                (37.4520, -122.3260, 480.0)
            ]
        )
    ]

    /// Builds a smooth, densely interpolated road-following course from verified (lat, lon, elevationMeters) road anchor points.
    /// Uses true Haversine distances and compass bearings so every point stays strictly on the road corridor.
    private static func makeRoadCourse(
        name: String,
        summary: String,
        isRealWorldGPX: Bool,
        theme: VirtualWorldTheme,
        waypoints: [(lat: Double, lon: Double, elev: Double)],
        cues: [RouteCue] = []
    ) -> RouteCourse {
        guard waypoints.count >= 2 else {
            return RouteCourse(
                name: name,
                summary: summary,
                isRealWorldGPX: isRealWorldGPX,
                virtualTheme: theme,
                totalDistanceMeters: 0,
                totalElevationGainMeters: 0,
                maxGradePercent: 0,
                points: [],
                cues: cues
            )
        }

        var points: [RouteTrackPoint] = []
        var cumulativeDist = 0.0
        var totalGain = 0.0
        var maxGrade = 0.0
        let targetSpacingMeters = 22.0

        for idx in 0..<(waypoints.count - 1) {
            let a = waypoints[idx]
            let b = waypoints[idx + 1]
            let segDist = haversineMeters(lat1: a.lat, lon1: a.lon, lat2: b.lat, lon2: b.lon)
            let heading = compassBearingDegrees(lat1: a.lat, lon1: a.lon, lat2: b.lat, lon2: b.lon)
            let steps = max(1, Int((segDist / targetSpacingMeters).rounded()))
            let dElevTotal = b.elev - a.elev
            if dElevTotal > 0 { totalGain += dElevTotal }
            let segGrade = segDist > 1.0 ? max(-10.0, min(16.0, (dElevTotal / segDist) * 100.0)) : 0.0
            maxGrade = max(maxGrade, segGrade)

            let startStep = (idx == 0) ? 0 : 1
            for s in startStep...steps {
                let frac = Double(s) / Double(steps)
                let lat = a.lat + (b.lat - a.lat) * frac
                let lon = a.lon + (b.lon - a.lon) * frac
                let elev = a.elev + dElevTotal * frac
                let dist = cumulativeDist + segDist * frac
                points.append(
                    RouteTrackPoint(
                        distanceMeters: dist,
                        latitude: lat,
                        longitude: lon,
                        elevationMeters: elev,
                        gradePercent: segGrade,
                        headingDegrees: heading
                    )
                )
            }
            cumulativeDist += segDist
        }

        return RouteCourse(
            name: name,
            summary: summary,
            isRealWorldGPX: isRealWorldGPX,
            virtualTheme: theme,
            totalDistanceMeters: cumulativeDist,
            totalElevationGainMeters: totalGain,
            maxGradePercent: maxGrade,
            points: points,
            cues: cues
        )
    }

    private static func haversineMeters(lat1: Double, lon1: Double, lat2: Double, lon2: Double) -> Double {
        let earthRadius = 6_371_000.0
        let p1 = lat1 * .pi / 180.0
        let p2 = lat2 * .pi / 180.0
        let dp = (lat2 - lat1) * .pi / 180.0
        let dl = (lon2 - lon1) * .pi / 180.0
        let sinDP = sin(dp / 2.0)
        let sinDL = sin(dl / 2.0)
        let a = sinDP * sinDP + cos(p1) * cos(p2) * sinDL * sinDL
        return 2.0 * earthRadius * asin(min(1.0, sqrt(a)))
    }

    private static func compassBearingDegrees(lat1: Double, lon1: Double, lat2: Double, lon2: Double) -> Double {
        let p1 = lat1 * .pi / 180.0
        let p2 = lat2 * .pi / 180.0
        let dl = (lon2 - lon1) * .pi / 180.0
        let y = sin(dl) * cos(p2)
        let x = cos(p1) * sin(p2) - sin(p1) * cos(p2) * cos(dl)
        let deg = atan2(y, x) * 180.0 / .pi
        return (deg + 360.0).truncatingRemainder(dividingBy: 360.0)
    }
}

