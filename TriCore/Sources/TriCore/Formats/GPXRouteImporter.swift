import Foundation
import CoreGPX

/// Imports real-world `.gpx` cycling routes using the open-source `CoreGPX` Swift package,
/// applies GPS elevation smoothing (so raw barometric/satellite noise doesn't jerk the KICKR CORE II),
/// and computes distance, grade, and forward headings for both Live World 3D and Virtual World riding.
public enum GPXRouteImporter {
    public enum ImportError: Error, LocalizedError {
        case failedToParse
        case insufficientPoints

        public var errorDescription: String? {
            switch self {
            case .failedToParse: return "Could not parse the selected GPX file."
            case .insufficientPoints: return "GPX route needs at least 2 GPS coordinates."
            }
        }
    }

    public static func importGPX(data: Data, fallbackName: String = "Imported Route") throws -> RouteCourse {
        guard let gpx = GPXParser(withData: data).parsedData() else {
            throw ImportError.failedToParse
        }

        // Collect raw (lat, lon, ele) and inline point text cues from tracks first, falling back to routes
        var rawPoints: [(lat: Double, lon: Double, ele: Double)] = []
        var rawCues: [(lat: Double, lon: Double, title: String, message: String)] = []
        var routeName = gpx.metadata?.name ?? ""

        for track in gpx.tracks {
            if routeName.isEmpty, let name = track.name, !name.isEmpty {
                routeName = name
            }
            for segment in track.segments {
                for pt in segment.points {
                    if let lat = pt.latitude, let lon = pt.longitude {
                        rawPoints.append((lat, lon, pt.elevation ?? 0.0))
                        let title = (pt.name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                        let desc = (pt.desc ?? pt.comment ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                        if !title.isEmpty || !desc.isEmpty {
                            rawCues.append((lat, lon, title.isEmpty ? "Course Note" : title, desc))
                        }
                    }
                }
            }
        }

        if rawPoints.isEmpty {
            for route in gpx.routes {
                if routeName.isEmpty, let name = route.name, !name.isEmpty {
                    routeName = name
                }
                for pt in route.points {
                    if let lat = pt.latitude, let lon = pt.longitude {
                        rawPoints.append((lat, lon, pt.elevation ?? 0.0))
                        let title = (pt.name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                        let desc = (pt.desc ?? pt.comment ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                        if !title.isEmpty || !desc.isEmpty {
                            rawCues.append((lat, lon, title.isEmpty ? "Course Note" : title, desc))
                        }
                    }
                }
            }
        }

        // Also extract GPX top-level <wpt> waypoints (turn cues, climb notes, water stops, coaching text)
        for wpt in gpx.waypoints {
            guard let lat = wpt.latitude, let lon = wpt.longitude else { continue }
            let title = (wpt.name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let desc = (wpt.desc ?? wpt.comment ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if !title.isEmpty || !desc.isEmpty {
                rawCues.append((lat, lon, title.isEmpty ? "Waypoint" : title, desc))
            }
        }

        guard rawPoints.count >= 2 else {
            throw ImportError.insufficientPoints
        }

        return buildSmoothedCourse(
            rawPoints: rawPoints,
            name: routeName.isEmpty ? fallbackName : routeName,
            rawCues: rawCues
        )
    }

    /// Builds a smoothed, trainer-ready `RouteCourse` from raw GPS coordinates and optional GPX text cues.
    public static func buildSmoothedCourse(
        rawPoints: [(lat: Double, lon: Double, ele: Double)],
        name: String,
        smoothingRadiusMeters: Double = 60.0,
        rawCues: [(lat: Double, lon: Double, title: String, message: String)] = []
    ) -> RouteCourse {
        // 1) Deduplicate near-zero steps and compute cumulative distance
        var filtered: [(lat: Double, lon: Double, ele: Double, dist: Double)] = []
        var cumulative = 0.0

        for pt in rawPoints {
            if let last = filtered.last {
                let d = haversineMeters(lat1: last.lat, lon1: last.lon, lat2: pt.lat, lon2: pt.lon)
                if d < 3.0 { continue }
                cumulative += d
            }
            filtered.append((pt.lat, pt.lon, pt.ele, cumulative))
        }

        if filtered.count < 2, let first = rawPoints.first, let last = rawPoints.last {
            let d = max(10.0, haversineMeters(lat1: first.lat, lon1: first.lon, lat2: last.lat, lon2: last.lon))
            filtered = [(first.lat, first.lon, first.ele, 0), (last.lat, last.lon, last.ele, d)]
        }

        // 2) Distance-weighted moving average on elevation to remove noisy GPS spikes
        var smoothedElev = [Double](repeating: 0, count: filtered.count)
        for i in 0..<filtered.count {
            let centerDist = filtered[i].dist
            var weightedSum = 0.0
            var weightTotal = 0.0

            var j = i
            while j >= 0 && (centerDist - filtered[j].dist) <= smoothingRadiusMeters {
                let w = 1.0 - ((centerDist - filtered[j].dist) / (smoothingRadiusMeters + 1.0))
                weightedSum += filtered[j].ele * w
                weightTotal += w
                j -= 1
            }
            var k = i + 1
            while k < filtered.count && (filtered[k].dist - centerDist) <= smoothingRadiusMeters {
                let w = 1.0 - ((filtered[k].dist - centerDist) / (smoothingRadiusMeters + 1.0))
                weightedSum += filtered[k].ele * w
                weightTotal += w
                k += 1
            }
            smoothedElev[i] = weightTotal > 0 ? weightedSum / weightTotal : filtered[i].ele
        }

        // 3) Compute smoothed grade (%) & compass heading
        var trackPoints: [RouteTrackPoint] = []
        var totalGain = 0.0
        var maxGrade = 0.0

        for i in 0..<filtered.count {
            let p = filtered[i]
            let grade: Double
            let heading: Double

            if i > 0 {
                let prev = filtered[i - 1]
                let dx = max(1.0, p.dist - prev.dist)
                let dy = smoothedElev[i] - smoothedElev[i - 1]
                if dy > 0 { totalGain += dy }
                // Clamp to KICKR CORE II's -10% to +16% gradient capability
                grade = max(-10.0, min(16.0, (dy / dx) * 100.0))
                maxGrade = max(maxGrade, grade)
                heading = bearingDegrees(lat1: prev.lat, lon1: prev.lon, lat2: p.lat, lon2: p.lon)
            } else {
                grade = 0
                heading = filtered.count > 1
                    ? bearingDegrees(lat1: p.lat, lon1: p.lon, lat2: filtered[1].lat, lon2: filtered[1].lon)
                    : 0
            }

            trackPoints.append(
                RouteTrackPoint(
                    distanceMeters: p.dist,
                    latitude: p.lat,
                    longitude: p.lon,
                    elevationMeters: smoothedElev[i],
                    gradePercent: grade,
                    headingDegrees: heading
                )
            )
        }

        // 4) Project any GPX <wpt> / point text cues onto their nearest track point distance
        var projectedCues: [RouteCue] = []
        for cue in rawCues {
            var nearestDist = 0.0
            var minMeters = Double.greatestFiniteMagnitude
            for pt in trackPoints {
                let distToPt = haversineMeters(lat1: cue.lat, lon1: cue.lon, lat2: pt.latitude, lon2: pt.longitude)
                if distToPt < minMeters {
                    minMeters = distToPt
                    nearestDist = pt.distanceMeters
                }
            }
            // Only keep cues within 500 m of the route corridor
            if minMeters <= 500.0 {
                projectedCues.append(RouteCue(distanceMeters: nearestDist, title: cue.title, message: cue.message))
            }
        }
        projectedCues.sort { $0.distanceMeters < $1.distanceMeters }

        let totalDist = filtered.last?.dist ?? 0
        let cueNote = projectedCues.isEmpty ? "" : " • \(projectedCues.count) on-screen cues"
        return RouteCourse(
            name: name,
            summary: "Imported GPX route (\(filtered.count) points\(cueNote))",
            isRealWorldGPX: true,
            virtualTheme: .coastalIsland,
            totalDistanceMeters: totalDist,
            totalElevationGainMeters: totalGain,
            maxGradePercent: maxGrade,
            points: trackPoints,
            cues: projectedCues
        )
    }

    public static func haversineMeters(lat1: Double, lon1: Double, lat2: Double, lon2: Double) -> Double {
        let r = 6_371_000.0
        let dLat = (lat2 - lat1) * .pi / 180.0
        let dLon = (lon2 - lon1) * .pi / 180.0
        let a = sin(dLat / 2) * sin(dLat / 2)
            + cos(lat1 * .pi / 180.0) * cos(lat2 * .pi / 180.0) * sin(dLon / 2) * sin(dLon / 2)
        return r * 2.0 * atan2(sqrt(a), sqrt(max(0, 1.0 - a)))
    }

    public static func bearingDegrees(lat1: Double, lon1: Double, lat2: Double, lon2: Double) -> Double {
        let phi1 = lat1 * .pi / 180.0
        let phi2 = lat2 * .pi / 180.0
        let dLon = (lon2 - lon1) * .pi / 180.0
        let y = sin(dLon) * cos(phi2)
        let x = cos(phi1) * sin(phi2) - sin(phi1) * cos(phi2) * cos(dLon)
        let deg = atan2(y, x) * 180.0 / .pi
        return (deg + 360.0).truncatingRemainder(dividingBy: 360.0)
    }
}
