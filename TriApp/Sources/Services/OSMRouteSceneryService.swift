import Foundation
import TriCore

/// Architectural facade style for 3D buildings placed along the GPX or virtual corridor.
public enum OSMBuildingStyle: String, Codable, Sendable {
    case brick
    case glass
    case stone
    case chalet
}

/// Real or biome-synthesized 3D building positioned by linear distance & signed lateral offset from the road.
public struct OSMBuildingFeature: Codable, Identifiable, Equatable, Sendable {
    public let id: String
    public let distanceMeters: Double
    /// Negative = left of road, Positive = right of road (always >= 9m clear of road centerline).
    public let lateralMeters: Double
    public let widthMeters: Double
    public let depthMeters: Double
    public let heightMeters: Double
    public let style: OSMBuildingStyle
    public let hasPitchedRoof: Bool
    public let name: String?

    public init(
        id: String,
        distanceMeters: Double,
        lateralMeters: Double,
        widthMeters: Double,
        depthMeters: Double,
        heightMeters: Double,
        style: OSMBuildingStyle,
        hasPitchedRoof: Bool,
        name: String? = nil
    ) {
        self.id = id
        self.distanceMeters = distanceMeters
        self.lateralMeters = lateralMeters
        self.widthMeters = widthMeters
        self.depthMeters = depthMeters
        self.heightMeters = heightMeters
        self.style = style
        self.hasPitchedRoof = hasPitchedRoof
        self.name = name
    }
}

/// Real or biome-synthesized lake, pond, river, or coastal bay along the route corridor.
public struct OSMWaterFeature: Codable, Identifiable, Equatable, Sendable {
    public let id: String
    public let distanceMeters: Double
    public let lateralMeters: Double
    public let widthMeters: Double
    public let lengthMeters: Double
    public let name: String?

    public init(
        id: String,
        distanceMeters: Double,
        lateralMeters: Double,
        widthMeters: Double,
        lengthMeters: Double,
        name: String? = nil
    ) {
        self.id = id
        self.distanceMeters = distanceMeters
        self.lateralMeters = lateralMeters
        self.widthMeters = widthMeters
        self.lengthMeters = lengthMeters
        self.name = name
    }
}

/// Roadside environmental details (rock formations, bridges, lighthouse, cheering spectators, park dogs).
public struct OSMLandmarkFeature: Codable, Identifiable, Equatable, Sendable {
    public enum Kind: String, Codable, Sendable {
        case rockOutcrop
        case stoneWall
        case lighthouse
        case bridgeArch
        case spectatorGroup
        case parkDog
    }

    public let id: String
    public let distanceMeters: Double
    public let lateralMeters: Double
    public let kind: Kind
    public let scale: Double
    public let title: String?

    public init(
        id: String,
        distanceMeters: Double,
        lateralMeters: Double,
        kind: Kind,
        scale: Double = 1.0,
        title: String? = nil
    ) {
        self.id = id
        self.distanceMeters = distanceMeters
        self.lateralMeters = lateralMeters
        self.kind = kind
        self.scale = scale
        self.title = title
    }
}

/// Complete projected 3D scenery corridor for a GPX or built-in cycling route.
public struct OSMCorridorScenery: Codable, Equatable, Sendable {
    public let routeID: UUID
    public let sourceLabel: String
    public let isLiveOSM: Bool
    public let fetchedAt: Date
    public let buildings: [OSMBuildingFeature]
    public let lakes: [OSMWaterFeature]
    public let landmarks: [OSMLandmarkFeature]

    public init(
        routeID: UUID,
        sourceLabel: String,
        isLiveOSM: Bool,
        fetchedAt: Date = Date(),
        buildings: [OSMBuildingFeature],
        lakes: [OSMWaterFeature],
        landmarks: [OSMLandmarkFeature]
    ) {
        self.routeID = routeID
        self.sourceLabel = sourceLabel
        self.isLiveOSM = isLiveOSM
        self.fetchedAt = fetchedAt
        self.buildings = buildings
        self.lakes = lakes
        self.landmarks = landmarks
    }

    public var summaryBadge: String {
        if isLiveOSM {
            return "OSM 3D • \(buildings.count) bldgs, \(lakes.count) lakes"
        }
        return "\(sourceLabel) • \(buildings.count) landmarks, \(lakes.count) lakes"
    }
}

/// Fetches real OpenStreetMap buildings, lakes, rivers, and landmarks along any GPX route
/// via the free Overpass API, projects them onto the route's linear distance & lateral offset,
/// caches them on disk for instant offline repeat rides, and provides rich biome-tailored
/// procedural fallback worlds for non-GPX or offline sessions.
@MainActor
public final class OSMRouteSceneryService: ObservableObject {
    public static let shared = OSMRouteSceneryService()

    @Published public private(set) var isLoading: Bool = false
    @Published public private(set) var activeScenery: OSMCorridorScenery?

    private var memoryCache: [UUID: OSMCorridorScenery] = [:]

    private init() {}

    public func loadScenery(for route: RouteCourse) async -> OSMCorridorScenery {
        if let cached = memoryCache[route.id] {
            activeScenery = cached
            return cached
        }

        // Check disk cache first (valid for 14 days so repeat GPX rides are instant & offline-ready)
        if let diskCached = loadFromDisk(routeID: route.id),
           Date().timeIntervalSince(diskCached.fetchedAt) < 14 * 86_400 {
            memoryCache[route.id] = diskCached
            activeScenery = diskCached
            return diskCached
        }

        // Immediately publish rich procedural biome scenery so the 3D scene never looks empty while OSM fetches
        let fallback = Self.proceduralScenery(for: route)
        activeScenery = fallback

        guard route.isRealWorldGPX && route.points.count >= 2 else {
            memoryCache[route.id] = fallback
            return fallback
        }

        isLoading = true
        defer { isLoading = false }

        if let osm = await fetchOverpassCorridor(for: route) {
            memoryCache[route.id] = osm
            saveToDisk(osm)
            activeScenery = osm
            return osm
        }

        memoryCache[route.id] = fallback
        return fallback
    }

    // MARK: - OpenStreetMap Overpass Fetch & GPX Corridor Projection

    private func fetchOverpassCorridor(for route: RouteCourse) async -> OSMCorridorScenery? {
        let pts = route.points
        guard let minLat = pts.map(\.latitude).min(),
              let maxLat = pts.map(\.latitude).max(),
              let minLon = pts.map(\.longitude).min(),
              let maxLon = pts.map(\.longitude).max() else {
            return nil
        }

        // Pad bounding box by ~140m (~0.0014 deg) and guard against huge continental tracks
        let latSpan = maxLat - minLat
        let lonSpan = maxLon - minLon
        guard latSpan < 0.25 && lonSpan < 0.25 else {
            return nil
        }

        let s = minLat - 0.0014
        let w = minLon - 0.0016
        let n = maxLat + 0.0014
        let e = maxLon + 0.0016
        let bbox = String(format: "%.5f,%.5f,%.5f,%.5f", s, w, n, e)

        let query = """
        [out:json][timeout:12];
        (
          way["building"](\(bbox));
          way["natural"="water"](\(bbox));
          relation["natural"="water"](\(bbox));
          way["waterway"="riverbank"](\(bbox));
          way["bridge"="yes"](\(bbox));
        );
        out center tags 420;
        """

        let endpoints = [
            "https://overpass-api.de/api/interpreter",
            "https://overpass.kumi.systems/api/interpreter"
        ]

        var responseData: Data?
        for endpoint in endpoints {
            guard let url = URL(string: endpoint) else { continue }
            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            req.timeoutInterval = 13.0
            req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
            req.setValue("TriFlow-iOS/1.0", forHTTPHeaderField: "User-Agent")
            let body = "data=" + (query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "")
            req.httpBody = body.data(using: .utf8)

            if let (data, resp) = try? await URLSession.shared.data(for: req),
               let http = resp as? HTTPURLResponse,
               (200...299).contains(http.statusCode) {
                responseData = data
                break
            }
        }

        guard let data = responseData,
              let parsed = try? JSONDecoder().decode(OverpassResponse.self, from: data) else {
            return nil
        }

        return Self.projectOverpassElements(parsed.elements, onto: route)
    }

    /// Projects raw OSM Overpass elements onto a route's linear distance & signed lateral offset.
    nonisolated public static func projectOverpassElements(
        _ elements: [OverpassElement],
        onto route: RouteCourse
    ) -> OSMCorridorScenery? {
        guard route.points.count >= 2 else { return nil }
        // Downsample route spine to ~120–240 points for super-fast projection on iPhone
        let strideStep = max(1, route.points.count / 180)
        var spine: [RouteTrackPoint] = []
        var idx = 0
        while idx < route.points.count {
            spine.append(route.points[idx])
            idx += strideStep
        }
        if let last = route.points.last, spine.last?.distanceMeters != last.distanceMeters {
            spine.append(last)
        }

        var buildings: [OSMBuildingFeature] = []
        var lakes: [OSMWaterFeature] = []
        var landmarks: [OSMLandmarkFeature] = []

        for elem in elements {
            guard let lat = elem.center?.lat ?? elem.lat,
                  let lon = elem.center?.lon ?? elem.lon else { continue }

            guard let proj = nearestProjection(lat: lat, lon: lon, spine: spine) else { continue }
            let absLat = abs(proj.lateralMeters)
            guard absLat <= 135.0 else { continue }

            let tags = elem.tags ?? [:]
            if let bType = tags["building"] {
                guard absLat >= 9.5 && buildings.count < 160 else { continue }
                // Avoid stacking buildings right on top of each other
                let tooClose = buildings.contains {
                    abs($0.distanceMeters - proj.distanceMeters) < 11.0 &&
                    ($0.lateralMeters * proj.lateralMeters) > 0 &&
                    abs($0.lateralMeters - proj.lateralMeters) < 10.0
                }
                if tooClose { continue }

                let levels = Double(tags["building:levels"] ?? "") ?? defaultLevels(for: bType)
                let height = max(5.5, min(52.0, levels * 3.4))
                let width = max(8.0, min(24.0, 9.0 + Double(elem.id % 11)))
                let depth = max(8.0, min(20.0, 8.5 + Double((elem.id / 7) % 9)))
                let style = classifyBuildingStyle(type: bType, material: tags["building:material"], height: height)
                let pitched = height < 14.0 && style != .glass

                // Push slightly outward so building footprint never clips the road shoulder
                let clearance = max(absLat, 10.0 + width * 0.55)
                let safeLateral = proj.lateralMeters >= 0 ? clearance : -clearance

                buildings.append(
                    OSMBuildingFeature(
                        id: "osm-b-\(elem.id)",
                        distanceMeters: proj.distanceMeters,
                        lateralMeters: safeLateral,
                        widthMeters: width,
                        depthMeters: depth,
                        heightMeters: height,
                        style: style,
                        hasPitchedRoof: pitched,
                        name: tags["name"]
                    )
                )
            } else if tags["natural"] == "water" || tags["waterway"] == "riverbank" {
                guard lakes.count < 18 else { continue }
                let clearance = max(absLat, 26.0)
                let safeLateral = proj.lateralMeters >= 0 ? clearance : -clearance
                let w = max(32.0, min(90.0, 42.0 + Double(elem.id % 35)))
                let l = max(55.0, min(180.0, 85.0 + Double((elem.id / 5) % 80)))
                lakes.append(
                    OSMWaterFeature(
                        id: "osm-w-\(elem.id)",
                        distanceMeters: proj.distanceMeters,
                        lateralMeters: safeLateral,
                        widthMeters: w,
                        lengthMeters: l,
                        name: tags["name"]
                    )
                )
            } else if tags["bridge"] == "yes" {
                guard landmarks.count < 40 else { continue }
                landmarks.append(
                    OSMLandmarkFeature(
                        id: "osm-br-\(elem.id)",
                        distanceMeters: proj.distanceMeters,
                        lateralMeters: 0,
                        kind: .bridgeArch,
                        scale: 1.0,
                        title: tags["name"]
                    )
                )
            }
        }

        // Enrich real OSM corridors with natural boulders, cheering park spectators & roadside dogs
        let extras = syntheticRoadsideDetails(for: route, includeFallbackLakes: lakes.isEmpty)
        if lakes.isEmpty {
            lakes = extras.lakes
        }
        landmarks.append(contentsOf: extras.landmarks)

        guard !buildings.isEmpty || !lakes.isEmpty else { return nil }

        return OSMCorridorScenery(
            routeID: route.id,
            sourceLabel: "OpenStreetMap",
            isLiveOSM: true,
            fetchedAt: Date(),
            buildings: buildings.sorted { $0.distanceMeters < $1.distanceMeters },
            lakes: lakes.sorted { $0.distanceMeters < $1.distanceMeters },
            landmarks: landmarks.sorted { $0.distanceMeters < $1.distanceMeters }
        )
    }

    private nonisolated static func nearestProjection(
        lat: Double,
        lon: Double,
        spine: [RouteTrackPoint]
    ) -> (distanceMeters: Double, lateralMeters: Double)? {
        var bestDistSq = Double.greatestFiniteMagnitude
        var bestPoint: RouteTrackPoint?
        var bestDX = 0.0
        var bestDY = 0.0

        for pt in spine {
            let cosLat = max(0.1, cos(pt.latitude * .pi / 180.0))
            let dx = (lon - pt.longitude) * 111_320.0 * cosLat // East meters
            let dy = (lat - pt.latitude) * 111_320.0          // North meters
            let d2 = dx * dx + dy * dy
            if d2 < bestDistSq {
                bestDistSq = d2
                bestPoint = pt
                bestDX = dx
                bestDY = dy
            }
        }

        guard let pt = bestPoint else { return nil }
        // Route forward vector in East-North plane from compass heading (0 = North, 90 = East)
        let hRad = pt.headingDegrees * .pi / 180.0
        let fwdE = sin(hRad)
        let fwdN = cos(hRad)
        // Right-hand perpendicular vector = (cos(h), -sin(h))
        let rightE = cos(hRad)
        let rightN = -sin(hRad)
        let along = bestDX * fwdE + bestDY * fwdN
        let lateral = bestDX * rightE + bestDY * rightN
        return (max(0.0, pt.distanceMeters + along), lateral)
    }

    private nonisolated static func defaultLevels(for buildingType: String) -> Double {
        switch buildingType.lowercased() {
        case "apartments", "commercial", "office", "hotel": return 6.0
        case "tower", "skyscraper": return 11.0
        case "house", "detached", "cabin", "pavilion": return 2.0
        case "church", "cathedral", "civic", "museum": return 4.5
        default: return 3.5
        }
    }

    private nonisolated static func classifyBuildingStyle(
        type: String,
        material: String?,
        height: Double
    ) -> OSMBuildingStyle {
        let lowerType = type.lowercased()
        let lowerMat = (material ?? "").lowercased()
        if lowerMat.contains("glass") || lowerType == "office" || lowerType == "commercial" || height > 24.0 {
            return .glass
        }
        if lowerMat.contains("wood") || lowerType == "cabin" || lowerType == "hut" {
            return .chalet
        }
        if lowerMat.contains("stone") || lowerType == "church" || lowerType == "museum" || lowerType == "civic" {
            return .stone
        }
        return .brick
    }

    // MARK: - Rich Biome-Tailored Procedural Scenery (Virtual Worlds & Offline GPX Fallback)

    public nonisolated static func proceduralScenery(for route: RouteCourse) -> OSMCorridorScenery {
        let total = max(1200.0, route.totalDistanceMeters)
        let theme = route.virtualTheme
        var buildings: [OSMBuildingFeature] = []
        var lakes: [OSMWaterFeature] = []
        var landmarks: [OSMLandmarkFeature] = []

        switch theme {
        case .coastalIsland:
            // Shimmering coastal bay / lakes along the shoreline + lighthouse + coastal cottages
            var d = 140.0
            var idx = 0
            while d < total {
                let side: Double = (idx % 3 == 0) ? -1.0 : 1.0
                if idx % 2 == 0 {
                    lakes.append(
                        OSMWaterFeature(
                            id: "proc-coast-lake-\(idx)",
                            distanceMeters: d,
                            lateralMeters: 42.0,
                            widthMeters: 68.0,
                            lengthMeters: 165.0,
                            name: "Coastal Bay"
                        )
                    )
                }
                if idx == 1 || idx % 5 == 0 {
                    landmarks.append(
                        OSMLandmarkFeature(
                            id: "proc-lighthouse-\(idx)",
                            distanceMeters: d + 40,
                            lateralMeters: 22.0,
                            kind: .lighthouse,
                            scale: 1.1,
                            title: "Harbor Lighthouse"
                        )
                    )
                }
                buildings.append(
                    OSMBuildingFeature(
                        id: "proc-coast-b-\(idx)",
                        distanceMeters: d + 20,
                        lateralMeters: -18.0 - Double((idx * 5) % 14),
                        widthMeters: 10.0 + Double(idx % 5),
                        depthMeters: 9.0,
                        heightMeters: 7.5 + Double((idx * 3) % 7),
                        style: idx % 2 == 0 ? .stone : .brick,
                        hasPitchedRoof: true
                    )
                )
                landmarks.append(
                    OSMLandmarkFeature(
                        id: "proc-coast-rock-\(idx)",
                        distanceMeters: d + 65,
                        lateralMeters: side * (10.5 + Double(idx % 6)),
                        kind: .rockOutcrop,
                        scale: 0.9 + Double(idx % 4) * 0.25
                    )
                )
                d += 240.0
                idx += 1
            }

        case .alpineCol:
            // Glacial lakes, timber alpine chalets, jagged rock outcrops & climb fans
            var d = 110.0
            var idx = 0
            while d < total {
                if idx % 3 == 0 {
                    lakes.append(
                        OSMWaterFeature(
                            id: "proc-alpine-lake-\(idx)",
                            distanceMeters: d + 30,
                            lateralMeters: (idx % 2 == 0 ? 1.0 : -1.0) * 38.0,
                            widthMeters: 52.0,
                            lengthMeters: 130.0,
                            name: "Glacial Tarn"
                        )
                    )
                }
                buildings.append(
                    OSMBuildingFeature(
                        id: "proc-chalet-\(idx)",
                        distanceMeters: d,
                        lateralMeters: (idx % 2 == 0 ? -1.0 : 1.0) * (17.0 + Double(idx % 8)),
                        widthMeters: 11.5,
                        depthMeters: 9.5,
                        heightMeters: 7.8 + Double(idx % 4),
                        style: .chalet,
                        hasPitchedRoof: true,
                        name: "Alpine Refuge"
                    )
                )
                landmarks.append(
                    OSMLandmarkFeature(
                        id: "proc-alpine-rock-\(idx)",
                        distanceMeters: d + 55,
                        lateralMeters: (idx % 2 == 0 ? 1.0 : -1.0) * (10.0 + Double(idx % 7)),
                        kind: .rockOutcrop,
                        scale: 1.2 + Double(idx % 3) * 0.35
                    )
                )
                d += 210.0
                idx += 1
            }

        case .desertCanyon:
            // Desert oasis river gorge + red-rock canyon formations + adobe structures
            var d = 150.0
            var idx = 0
            while d < total {
                if idx % 4 == 1 {
                    lakes.append(
                        OSMWaterFeature(
                            id: "proc-oasis-\(idx)",
                            distanceMeters: d,
                            lateralMeters: -36.0,
                            widthMeters: 44.0,
                            lengthMeters: 120.0,
                            name: "Canyon Oasis"
                        )
                    )
                }
                landmarks.append(
                    OSMLandmarkFeature(
                        id: "proc-canyon-rock-\(idx)",
                        distanceMeters: d + 20,
                        lateralMeters: (idx % 2 == 0 ? 1.0 : -1.0) * (13.0 + Double(idx % 12)),
                        kind: .rockOutcrop,
                        scale: 1.8 + Double(idx % 4) * 0.45
                    )
                )
                if idx % 3 == 0 {
                    buildings.append(
                        OSMBuildingFeature(
                            id: "proc-adobe-\(idx)",
                            distanceMeters: d + 75,
                            lateralMeters: 20.0,
                            widthMeters: 12.0,
                            depthMeters: 10.0,
                            heightMeters: 6.5,
                            style: .stone,
                            hasPitchedRoof: false
                        )
                    )
                }
                d += 190.0
                idx += 1
            }

        case .sunsetVelodrome:
            // Urban skyline brownstones & glass towers + waterfront lake + park bridges
            var d = 80.0
            var idx = 0
            while d < total {
                if idx % 3 == 0 {
                    lakes.append(
                        OSMWaterFeature(
                            id: "proc-park-lake-\(idx)",
                            distanceMeters: d + 40,
                            lateralMeters: 36.0,
                            widthMeters: 50.0,
                            lengthMeters: 140.0,
                            name: "Park Lake"
                        )
                    )
                }
                buildings.append(
                    OSMBuildingFeature(
                        id: "proc-city-b-\(idx)",
                        distanceMeters: d,
                        lateralMeters: -22.0 - Double((idx * 3) % 16),
                        widthMeters: 13.0 + Double(idx % 7),
                        depthMeters: 12.0,
                        heightMeters: 14.0 + Double((idx * 7) % 24),
                        style: idx % 2 == 0 ? .brick : .glass,
                        hasPitchedRoof: false
                    )
                )
                d += 140.0
                idx += 1
            }
        }

        let extras = syntheticRoadsideDetails(for: route, includeFallbackLakes: false)
        landmarks.append(contentsOf: extras.landmarks)

        return OSMCorridorScenery(
            routeID: route.id,
            sourceLabel: route.isRealWorldGPX ? "GPX Terrain" : theme.displayName,
            isLiveOSM: false,
            fetchedAt: Date(),
            buildings: buildings,
            lakes: lakes,
            landmarks: landmarks
        )
    }

    private nonisolated static func syntheticRoadsideDetails(
        for route: RouteCourse,
        includeFallbackLakes: Bool
    ) -> (lakes: [OSMWaterFeature], landmarks: [OSMLandmarkFeature]) {
        let total = max(1200.0, route.totalDistanceMeters)
        var lakes: [OSMWaterFeature] = []
        var landmarks: [OSMLandmarkFeature] = []

        var d = 95.0
        var idx = 0
        while d < total {
            let side: Double = (idx % 2 == 0) ? 1.0 : -1.0
            if idx % 3 == 0 {
                landmarks.append(
                    OSMLandmarkFeature(
                        id: "det-spec-\(idx)",
                        distanceMeters: d,
                        lateralMeters: side * 6.4,
                        kind: .spectatorGroup,
                        scale: 1.0
                    )
                )
            } else if idx % 3 == 1 {
                landmarks.append(
                    OSMLandmarkFeature(
                        id: "det-dog-\(idx)",
                        distanceMeters: d + 18,
                        lateralMeters: side * 5.8,
                        kind: .parkDog,
                        scale: 1.0
                    )
                )
            } else {
                landmarks.append(
                    OSMLandmarkFeature(
                        id: "det-rock-\(idx)",
                        distanceMeters: d + 10,
                        lateralMeters: side * (9.5 + Double(idx % 5)),
                        kind: .rockOutcrop,
                        scale: 0.9 + Double(idx % 3) * 0.3
                    )
                )
            }

            if includeFallbackLakes && idx % 5 == 2 {
                lakes.append(
                    OSMWaterFeature(
                        id: "det-lake-\(idx)",
                        distanceMeters: d + 40,
                        lateralMeters: 38.0,
                        widthMeters: 52.0,
                        lengthMeters: 135.0,
                        name: "Lake"
                    )
                )
            }
            d += 175.0
            idx += 1
        }
        return (lakes, landmarks)
    }

    // MARK: - Disk Cache

    private func cacheURL(for routeID: UUID) -> URL? {
        guard let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return nil
        }
        return dir.appendingPathComponent("TriFlow/OSMScenery", isDirectory: true)
            .appendingPathComponent("\(routeID.uuidString).json")
    }

    private func loadFromDisk(routeID: UUID) -> OSMCorridorScenery? {
        guard let url = cacheURL(for: routeID),
              let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode(OSMCorridorScenery.self, from: data) else {
            return nil
        }
        return decoded
    }

    private func saveToDisk(_ scenery: OSMCorridorScenery) {
        guard let url = cacheURL(for: scenery.routeID) else { return }
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(scenery)
            try data.write(to: url, options: .atomic)
        } catch {
            // Non-fatal cache write error
        }
    }
}

// MARK: - Overpass API Response Models

public struct OverpassResponse: Decodable, Sendable {
    public let elements: [OverpassElement]
}

public struct OverpassElement: Decodable, Sendable {
    public struct Center: Decodable, Sendable {
        public let lat: Double
        public let lon: Double
    }
    public let id: Int64
    public let lat: Double?
    public let lon: Double?
    public let center: Center?
    public let tags: [String: String]?

    public init(id: Int64, lat: Double? = nil, lon: Double? = nil, center: Center? = nil, tags: [String: String]? = nil) {
        self.id = id
        self.lat = lat
        self.lon = lon
        self.center = center
        self.tags = tags
    }
}
