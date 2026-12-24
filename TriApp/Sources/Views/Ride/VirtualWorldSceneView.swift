import SwiftUI
import SceneKit
import QuartzCore
import TriCore

/// Broadcast-style 3D camera modes for Virtual World cycling.
public enum VirtualCameraMode: String, CaseIterable, Identifiable, Sendable {
    case motoChase = "Moto"
    case autoBroadcast = "Auto TV"
    case helicopter = "Heli"
    case lowWheel = "Low"
    case frontQuarter = "Front"
    case roadside = "Fly-By"

    public var id: String { rawValue }

    public var icon: String {
        switch self {
        case .motoChase: return "video.fill"
        case .autoBroadcast: return "sparkles.tv.fill"
        case .helicopter: return "airplane"
        case .lowWheel: return "circle.dotted.circle"
        case .frontQuarter: return "person.crop.rectangle"
        case .roadside: return "camera.viewfinder"
        }
    }
}

/// Atmospheric lighting presets for the 3D Virtual World.
public enum VirtualLightingMode: String, CaseIterable, Identifiable, Sendable {
    case daylight = "Day"
    case goldenHour = "Sunset"
    case eveningLights = "Night"
    case powerGlow = "Power"

    public var id: String { rawValue }

    public var icon: String {
        switch self {
        case .daylight: return "sun.max.fill"
        case .goldenHour: return "sunset.fill"
        case .eveningLights: return "moon.stars.fill"
        case .powerGlow: return "bolt.fill"
        }
    }
}

/// Smooth 60 FPS Metal-backed 3D Virtual World powered by Apple SceneKit (`SCNSceneRendererDelegate`).
/// Renders real GPX elevation gradients & heading curves alongside:
/// - Procedural PBR asphalt, grass/meadows, striated cliffs, shimmering lakes, and architectural building facades,
/// - Real OpenStreetMap buildings, lakes, bridges & landmarks projected onto any GPX route corridor,
/// - Atmospheric sky dome, glowing sun/moon, layered drifting clouds, and snow-capped mountain ridges,
/// - Parametric aero road bike + articulated cyclist (and AI pacers) with exact 2-link leg inverse kinematics,
/// - Broadcast camera director, distance-matched 15s glowing interval gates, and time-of-day / power-reactive lighting.
public struct VirtualWorldSceneView: View {
    public let route: RouteCourse
    public let theme: VirtualWorldTheme
    public let speedMPS: Double
    public let cadenceRPM: Double
    public let gradePercent: Double
    public let distanceMeters: Double
    public let powerWatts: Int
    public let ftpWatts: Int
    public let powerZoneHex: String
    public let showUpcomingGate: Bool
    public let upcomingGate: UpcomingIntervalGate?
    public let cameraMode: VirtualCameraMode
    public let lightingMode: VirtualLightingMode
    public let showPacers: Bool
    public let scenery: OSMCorridorScenery?
    public let isRiding: Bool

    public init(
        route: RouteCourse = RouteCourse.builtInCourses[0],
        theme: VirtualWorldTheme,
        speedMPS: Double,
        cadenceRPM: Double = 85,
        gradePercent: Double,
        distanceMeters: Double,
        powerWatts: Int = 0,
        ftpWatts: Int = 220,
        powerZoneHex: String,
        showUpcomingGate: Bool = false,
        upcomingGate: UpcomingIntervalGate? = nil,
        cameraMode: VirtualCameraMode = .motoChase,
        lightingMode: VirtualLightingMode = .daylight,
        showPacers: Bool = true,
        scenery: OSMCorridorScenery? = nil,
        isRiding: Bool = false
    ) {
        self.route = route
        self.theme = theme
        self.speedMPS = speedMPS
        self.cadenceRPM = cadenceRPM
        self.gradePercent = gradePercent
        self.distanceMeters = distanceMeters
        self.powerWatts = powerWatts
        self.ftpWatts = ftpWatts
        self.powerZoneHex = powerZoneHex
        self.showUpcomingGate = showUpcomingGate
        self.upcomingGate = upcomingGate
        self.cameraMode = cameraMode
        self.lightingMode = lightingMode
        self.showPacers = showPacers
        self.scenery = scenery
        self.isRiding = isRiding
    }

    public var body: some View {
        SceneKitWorldRepresentable(
            route: route,
            theme: theme,
            speedMPS: speedMPS,
            cadenceRPM: cadenceRPM,
            gradePercent: gradePercent,
            distanceMeters: distanceMeters,
            powerWatts: powerWatts,
            ftpWatts: ftpWatts,
            powerZoneHex: powerZoneHex,
            showUpcomingGate: showUpcomingGate,
            upcomingGate: upcomingGate,
            cameraMode: cameraMode,
            lightingMode: lightingMode,
            showPacers: showPacers,
            scenery: scenery,
            isRiding: isRiding
        )
    }
}

/// Compact floating upcoming-elevation & slope badge shared by both Virtual World and Live World.
public struct UpcomingSlopePill: View {
    public let route: RouteCourse
    public let distanceMeters: Double
    public let currentGradePercent: Double

    public init(route: RouteCourse, distanceMeters: Double, currentGradePercent: Double) {
        self.route = route
        self.distanceMeters = distanceMeters
        self.currentGradePercent = currentGradePercent
    }

    private var gradeColor: Color {
        switch currentGradePercent {
        case 6.0...: return Color(red: 1.0, green: 0.28, blue: 0.38)
        case 3.0..<6.0: return Color(red: 1.0, green: 0.58, blue: 0.16)
        case 1.0..<3.0: return Color(red: 1.0, green: 0.84, blue: 0.20)
        case ..<(-1.5): return Color(red: 0.20, green: 0.78, blue: 1.0)
        default: return Color(red: 0.22, green: 0.86, blue: 0.54)
        }
    }

    private var slopeLabel: String {
        if currentGradePercent >= 5.5 { return "STEEP" }
        if currentGradePercent >= 2.2 { return "CLIMB" }
        if currentGradePercent <= -2.0 { return "DESCENT" }
        return "FLAT"
    }

    public var body: some View {
        VStack(alignment: .trailing, spacing: 4) {
            HStack(spacing: 5) {
                Image(systemName: currentGradePercent >= 1.5 ? "arrow.up.right" : (currentGradePercent <= -1.5 ? "arrow.down.right" : "arrow.right"))
                    .font(.caption2.bold())
                Text(String(format: "%+.1f%%", currentGradePercent))
                    .font(.caption.bold().monospacedDigit())
                Text(slopeLabel)
                    .font(.system(size: 8, weight: .heavy))
                    .padding(.horizontal, 4)
                    .padding(.vertical, 1.5)
                    .background(gradeColor.opacity(0.25), in: Capsule())
            }
            .foregroundStyle(gradeColor)

            // Mini upcoming 900m elevation ribbon
            GeometryReader { geo in
                let sampleCount = 24
                let horizonMeters = 900.0
                let samples = (0...sampleCount).map { i in
                    route.point(atDistance: distanceMeters + (Double(i) / Double(sampleCount)) * horizonMeters).elevationMeters
                }
                let minE = (samples.min() ?? 0) - 2.0
                let maxE = max(minE + 12.0, (samples.max() ?? 12) + 2.0)

                ZStack(alignment: .bottomLeading) {
                    Path { path in
                        for (idx, elev) in samples.enumerated() {
                            let x = geo.size.width * CGFloat(idx) / CGFloat(sampleCount)
                            let yNorm = CGFloat((elev - minE) / (maxE - minE))
                            let y = geo.size.height * (1.0 - yNorm)
                            if idx == 0 {
                                path.move(to: CGPoint(x: x, y: geo.size.height))
                                path.addLine(to: CGPoint(x: x, y: y))
                            } else {
                                path.addLine(to: CGPoint(x: x, y: y))
                            }
                        }
                        path.addLine(to: CGPoint(x: geo.size.width, y: geo.size.height))
                        path.closeSubpath()
                    }
                    .fill(
                        LinearGradient(
                            colors: [gradeColor.opacity(0.45), gradeColor.opacity(0.05)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )

                    Path { path in
                        for (idx, elev) in samples.enumerated() {
                            let x = geo.size.width * CGFloat(idx) / CGFloat(sampleCount)
                            let yNorm = CGFloat((elev - minE) / (maxE - minE))
                            let y = geo.size.height * (1.0 - yNorm)
                            if idx == 0 { path.move(to: CGPoint(x: x, y: y)) }
                            else { path.addLine(to: CGPoint(x: x, y: y)) }
                        }
                    }
                    .stroke(gradeColor, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))

                    let firstNorm = CGFloat(((samples.first ?? minE) - minE) / (maxE - minE))
                    Circle()
                        .fill(.white)
                        .frame(width: 6, height: 6)
                        .position(x: 3, y: geo.size.height * (1.0 - firstNorm))
                }
            }
            .frame(width: 112, height: 26)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(Color(red: 0.05, green: 0.08, blue: 0.14).opacity(0.86), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(gradeColor.opacity(0.50), lineWidth: 1.2))
    }
}

#if os(iOS)
private struct SceneKitWorldRepresentable: UIViewRepresentable {
    let route: RouteCourse
    let theme: VirtualWorldTheme
    let speedMPS: Double
    let cadenceRPM: Double
    let gradePercent: Double
    let distanceMeters: Double
    let powerWatts: Int
    let ftpWatts: Int
    let powerZoneHex: String
    let showUpcomingGate: Bool
    let upcomingGate: UpcomingIntervalGate?
    let cameraMode: VirtualCameraMode
    let lightingMode: VirtualLightingMode
    let showPacers: Bool
    let scenery: OSMCorridorScenery?
    let isRiding: Bool

    func makeCoordinator() -> VirtualWorldCoordinator { VirtualWorldCoordinator() }

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        context.coordinator.configure(view: view, theme: theme, route: route, lighting: lightingMode, scenery: scenery)
        return view
    }

    func updateUIView(_ uiView: SCNView, context: Context) {
        context.coordinator.pushTelemetry(
            route: route,
            theme: theme,
            speedMPS: speedMPS,
            cadenceRPM: cadenceRPM,
            gradePercent: gradePercent,
            distanceMeters: distanceMeters,
            powerWatts: powerWatts,
            ftpWatts: ftpWatts,
            zoneHex: powerZoneHex,
            showGate: showUpcomingGate,
            upcomingGate: upcomingGate,
            cameraMode: cameraMode,
            lightingMode: lightingMode,
            showPacers: showPacers,
            scenery: scenery,
            isRiding: isRiding
        )
    }
}
#elseif os(macOS)
private struct SceneKitWorldRepresentable: NSViewRepresentable {
    let route: RouteCourse
    let theme: VirtualWorldTheme
    let speedMPS: Double
    let cadenceRPM: Double
    let gradePercent: Double
    let distanceMeters: Double
    let powerWatts: Int
    let ftpWatts: Int
    let powerZoneHex: String
    let showUpcomingGate: Bool
    let upcomingGate: UpcomingIntervalGate?
    let cameraMode: VirtualCameraMode
    let lightingMode: VirtualLightingMode
    let showPacers: Bool
    let scenery: OSMCorridorScenery?
    let isRiding: Bool

    func makeCoordinator() -> VirtualWorldCoordinator { VirtualWorldCoordinator() }

    func makeNSView(context: Context) -> SCNView {
        let view = SCNView()
        context.coordinator.configure(view: view, theme: theme, route: route, lighting: lightingMode, scenery: scenery)
        return view
    }

    func updateNSView(_ nsView: SCNView, context: Context) {
        context.coordinator.pushTelemetry(
            route: route,
            theme: theme,
            speedMPS: speedMPS,
            cadenceRPM: cadenceRPM,
            gradePercent: gradePercent,
            distanceMeters: distanceMeters,
            powerWatts: powerWatts,
            ftpWatts: ftpWatts,
            zoneHex: powerZoneHex,
            showGate: showUpcomingGate,
            upcomingGate: upcomingGate,
            cameraMode: cameraMode,
            lightingMode: lightingMode,
            showPacers: showPacers,
            scenery: scenery,
            isRiding: isRiding
        )
    }
}
#endif

/// 60 FPS `SCNSceneRendererDelegate` coordinator rendering a rich, realistic cycling environment:
/// PBR road & contoured hillsides, real OSM/GPX buildings & lakes, snow-capped mountains,
/// multi-altitude drifting clouds, articulated IK aero cyclists & pacers, and broadcast cameras.
private final class VirtualWorldCoordinator: NSObject, SCNSceneRendererDelegate {
    private let scene = SCNScene()
    private let cameraNode = SCNNode()
    private let sunNode = SCNNode()
    private let ambientNode = SCNNode()
    private let skyDomeNode = SCNNode()
    private let skyDomeMaterial = SCNMaterial()
    private let sunDiscNode = SCNNode()
    private let sunDiscMaterial = SCNMaterial()

    private var playerRig: RealisticCyclistBuilder.CyclistRig!
    private let edgeLineMaterial = SCNMaterial()
    private let lampBulbMaterial = SCNMaterial()
    private let waterMaterial = SCNMaterial()
    private let terrainMaterial = SCNMaterial()
    private let rockMaterial = SCNMaterial()
    private let cloudMaterial = SCNMaterial()
    private let barkMaterial = SCNMaterial()
    private var foliageMaterials: [SCNMaterial] = []
    private var buildingDayMaterials: [OSMBuildingStyle: SCNMaterial] = [:]
    private var buildingNightMaterials: [OSMBuildingStyle: SCNMaterial] = [:]

    private struct RoadSegmentNodes {
        let root: SCNNode
        let deck: SCNNode
        let dash: SCNNode
        let chevronLeft: SCNNode
        let chevronRight: SCNNode
        let leftBank: SCNNode
        let rightBank: SCNNode
        let leftRidge: SCNNode
        let rightRidge: SCNNode
        let leftPost: SCNNode
        let rightPost: SCNNode
        let streetLamp: SCNNode
    }

    private final class PacerBot {
        let rig: RealisticCyclistBuilder.CyclistRig
        let zoneColor: PlatformColor
        let ftpFraction: Double
        let isOncoming: Bool
        var distanceMeters: Double
        var lateralOffset: Double
        var speedMPS: Double
        var wheelAngle: Double = 0
        var crankAngle: Double

        init(
            rig: RealisticCyclistBuilder.CyclistRig,
            zoneColor: PlatformColor,
            ftpFraction: Double,
            isOncoming: Bool,
            distanceMeters: Double,
            lateralOffset: Double,
            initialPhase: Double
        ) {
            self.rig = rig
            self.zoneColor = zoneColor
            self.ftpFraction = ftpFraction
            self.isOncoming = isOncoming
            self.distanceMeters = distanceMeters
            self.lateralOffset = lateralOffset
            self.speedMPS = 8.5
            self.crankAngle = initialPhase
        }
    }

    private struct BuildingPoolItem {
        let root: SCNNode
        let body: SCNNode
        let roof: SCNNode
    }

    private struct WaterPoolItem {
        let root: SCNNode
        let surface: SCNNode
        let shore: SCNNode
    }

    private struct LandmarkPoolItem {
        let root: SCNNode
        let kind: OSMLandmarkFeature.Kind
        let animatablePart: SCNNode?
    }

    private var segments: [RoadSegmentNodes] = []
    private var vegetationProps: [(node: SCNNode, lateralOffset: Double, zAnchorOffset: Double)] = []
    private var grassTufts: [(node: SCNNode, lateralOffset: Double, zAnchorOffset: Double)] = []
    private var mountainNodes: [SCNNode] = []
    private var cloudNodes: [(node: SCNNode, speed: Double)] = []
    private var pacerBots: [PacerBot] = []
    private var buildingPool: [BuildingPoolItem] = []
    private var waterPool: [WaterPoolItem] = []
    private var landmarkPool: [OSMLandmarkFeature.Kind: [LandmarkPoolItem]] = [:]

    private var gateNode: SCNNode?
    private var gateMaterial = SCNMaterial()
    private var gateCurtainMaterial = SCNMaterial()
    private var currentTheme: VirtualWorldTheme?
    private var currentLighting: VirtualLightingMode?

    // Thread-safe telemetry snapshot updated from SwiftUI, consumed at 60 FPS by SceneKit render thread
    private let lock = NSLock()
    private var activeRoute: RouteCourse = RouteCourse.builtInCourses[0]
    private var activeScenery: OSMCorridorScenery?
    private var targetSpeedMPS: Double = 0
    private var targetCadenceRPM: Double = 0
    private var targetGradePercent: Double = 0
    private var targetDistanceMeters: Double = 0
    private var targetDistanceTimestamp: TimeInterval = 0
    private var targetPowerWatts: Int = 0
    private var targetFTPWatts: Int = 220
    private var targetIsRiding: Bool = false
    private var targetShowGate: Bool = false
    private var targetUpcomingGate: UpcomingIntervalGate?
    private var targetGateTimestamp: TimeInterval = 0
    private var targetZoneHex: String = "#338CFF"
    private var pendingTheme: VirtualWorldTheme = .coastalIsland
    private var pendingCameraMode: VirtualCameraMode = .motoChase
    private var pendingLightingMode: VirtualLightingMode = .daylight
    private var pendingShowPacers: Bool = true
    private var routeVersion: Int = 0

    // Continuous 60 FPS interpolated state
    private var lastFrameTime: TimeInterval?
    private var lastRenderedRouteVersion: Int = -1
    private var visualDistance: Double = 0
    private var visualHeadingDegrees: Double = 0
    private var hasVisualHeading: Bool = false
    private var smoothedSpeed: Double = 0
    private var smoothedGrade: Double = 0
    private var smoothedCadence: Double = 0
    private var smoothedPowerRatio: Double = 0.65
    private var smoothedRiderYaw: Double = 0
    private var standFactor: Double = 0
    private var aeroFactor: Double = 0
    private var crankAngle: Double = 0
    private var wheelAngle: Double = 0
    private var waterScrollTime: Double = 0
    private var spectatorWaveTime: Double = 0
    private var orbitPhase: Double = 0
    private var roadsideZOffset: Double = -26.0
    private var broadcastShotIndex: Int = 0
    private var broadcastShotElapsed: Double = 0
    private var lastCameraCutKey: String = ""
    private var smoothedCamPos: SCNVector3?
    private var smoothedCamLookAt: SCNVector3?
    private var pacersSeeded: Bool = false
    private var roadSegmentLength: Double = 6.0
    private let behindSegmentCount: Int = 24
    private let forwardSegmentCount: Int = 44
    private var segmentCount: Int { behindSegmentCount + forwardSegmentCount }

    #if os(iOS)
    private typealias PlatformColor = UIColor
    #else
    private typealias PlatformColor = NSColor
    #endif

    func configure(
        view: SCNView,
        theme: VirtualWorldTheme,
        route: RouteCourse,
        lighting: VirtualLightingMode,
        scenery: OSMCorridorScenery?
    ) {
        activeRoute = route
        activeScenery = scenery ?? OSMRouteSceneryService.proceduralScenery(for: route)
        pendingTheme = theme
        pendingLightingMode = lighting

        view.scene = scene
        view.delegate = self
        view.antialiasingMode = .multisampling4X
        view.allowsCameraControl = false
        view.isPlaying = true
        view.preferredFramesPerSecond = 60

        prepareSharedMaterials(for: theme)

        cameraNode.camera = SCNCamera()
        cameraNode.camera?.zNear = 0.2
        cameraNode.camera?.zFar = 640
        cameraNode.camera?.fieldOfView = 58
        cameraNode.position = SCNVector3(SCNFloat(0), SCNFloat(1.55), SCNFloat(3.8))
        cameraNode.eulerAngles = SCNVector3(SCNFloat(-0.24), SCNFloat(0), SCNFloat(0))
        scene.rootNode.addChildNode(cameraNode)

        sunNode.light = SCNLight()
        sunNode.light?.type = .directional
        sunNode.light?.intensity = 1450
        sunNode.light?.color = PlatformColor(red: 1.0, green: 0.96, blue: 0.88, alpha: 1)
        sunNode.eulerAngles = SCNVector3(SCNFloat(-0.68), SCNFloat(0.48), SCNFloat(0))
        scene.rootNode.addChildNode(sunNode)

        ambientNode.light = SCNLight()
        ambientNode.light?.type = .ambient
        ambientNode.light?.intensity = 540
        ambientNode.light?.color = PlatformColor(red: 0.76, green: 0.86, blue: 1.0, alpha: 1)
        scene.rootNode.addChildNode(ambientNode)

        buildSkyDomeAndSun()
        buildRoadRibbon()
        buildLayeredMountainRange()
        buildVolumetricClouds()
        buildVegetationAndGrass(for: theme)
        buildSceneryPools()

        let gate = buildIntervalGate()
        gate.isHidden = true
        scene.rootNode.addChildNode(gate)
        gateNode = gate

        playerRig = RealisticCyclistBuilder.build(scheme: .player, includeHeadlight: true)
        playerRig.root.position = SCNVector3(SCNFloat(0), SCNFloat(0.06), SCNFloat(-3.8))
        scene.rootNode.addChildNode(playerRig.root)

        buildPacerBots()
        applyAtmosphere(theme: theme, lighting: lighting, zoneHex: "#338CFF")
    }

    func pushTelemetry(
        route: RouteCourse,
        theme: VirtualWorldTheme,
        speedMPS: Double,
        cadenceRPM: Double,
        gradePercent: Double,
        distanceMeters: Double,
        powerWatts: Int,
        ftpWatts: Int,
        zoneHex: String,
        showGate: Bool,
        upcomingGate: UpcomingIntervalGate?,
        cameraMode: VirtualCameraMode,
        lightingMode: VirtualLightingMode,
        showPacers: Bool,
        scenery: OSMCorridorScenery?,
        isRiding: Bool
    ) {
        lock.lock()
        let routeChanged = (activeRoute.id != route.id)
        if routeChanged {
            routeVersion += 1
        }
        activeRoute = route
        if let scenery {
            activeScenery = scenery
        } else if routeChanged || activeScenery == nil {
            activeScenery = OSMRouteSceneryService.proceduralScenery(for: route)
        }
        pendingTheme = theme
        targetSpeedMPS = speedMPS
        targetCadenceRPM = cadenceRPM
        targetGradePercent = gradePercent
        if abs(distanceMeters - targetDistanceMeters) > 0.0001 || routeChanged {
            targetDistanceMeters = distanceMeters
            targetDistanceTimestamp = CACurrentMediaTime()
        }
        targetPowerWatts = powerWatts
        targetFTPWatts = max(60, ftpWatts)
        targetZoneHex = zoneHex
        targetShowGate = showGate
        if upcomingGate != targetUpcomingGate {
            targetUpcomingGate = upcomingGate
            targetGateTimestamp = CACurrentMediaTime()
        }
        pendingCameraMode = cameraMode
        pendingLightingMode = lightingMode
        pendingShowPacers = showPacers
        targetIsRiding = isRiding
        lock.unlock()
    }

    // MARK: - Shared Procedural PBR Materials

    private func prepareSharedMaterials(for theme: VirtualWorldTheme) {
        terrainMaterial.diffuse.contents = ProceduralWorldTextures.terrainDiffuse(for: theme)
        terrainMaterial.diffuse.wrapS = .repeat
        terrainMaterial.diffuse.wrapT = .repeat
        terrainMaterial.diffuse.contentsTransform = SCNMatrix4MakeScale(10, 2.2, 1)
        terrainMaterial.roughness.contents = 0.92

        rockMaterial.diffuse.contents = ProceduralWorldTextures.rockDiffuse(for: theme)
        rockMaterial.diffuse.wrapS = .repeat
        rockMaterial.diffuse.wrapT = .repeat
        rockMaterial.diffuse.contentsTransform = SCNMatrix4MakeScale(2.5, 2.5, 1)
        rockMaterial.roughness.contents = 0.88

        waterMaterial.diffuse.contents = ProceduralWorldTextures.waterDiffuse()
        waterMaterial.diffuse.wrapS = .repeat
        waterMaterial.diffuse.wrapT = .repeat
        waterMaterial.diffuse.contentsTransform = SCNMatrix4MakeScale(4.0, 6.0, 1)
        waterMaterial.specular.contents = PlatformColor(red: 0.85, green: 0.95, blue: 1.0, alpha: 1)
        waterMaterial.metalness.contents = 0.25
        waterMaterial.roughness.contents = 0.14
        waterMaterial.transparency = 0.92

        barkMaterial.diffuse.contents = ProceduralWorldTextures.barkDiffuse()
        barkMaterial.diffuse.wrapS = .repeat
        barkMaterial.diffuse.wrapT = .repeat
        barkMaterial.roughness.contents = 0.94

        foliageMaterials = (0..<4).map { idx in
            let m = SCNMaterial()
            m.diffuse.contents = ProceduralWorldTextures.foliageDiffuse(variant: idx)
            m.diffuse.wrapS = .repeat
            m.diffuse.wrapT = .repeat
            m.roughness.contents = 0.86
            return m
        }

        cloudMaterial.diffuse.contents = PlatformColor(white: 1.0, alpha: 0.84)
        cloudMaterial.roughness.contents = 1.0

        for style in [OSMBuildingStyle.brick, .glass, .stone, .chalet] {
            let dayMat = SCNMaterial()
            dayMat.diffuse.contents = ProceduralWorldTextures.buildingFacade(style: style, nightMode: false)
            dayMat.diffuse.wrapS = .repeat
            dayMat.diffuse.wrapT = .repeat
            dayMat.roughness.contents = style == .glass ? 0.18 : 0.78
            dayMat.metalness.contents = style == .glass ? 0.45 : 0.05
            buildingDayMaterials[style] = dayMat

            let nightMat = SCNMaterial()
            let nightImg = ProceduralWorldTextures.buildingFacade(style: style, nightMode: true)
            nightMat.diffuse.contents = nightImg
            nightMat.emission.contents = nightImg
            nightMat.emission.intensity = 0.48
            nightMat.diffuse.wrapS = .repeat
            nightMat.diffuse.wrapT = .repeat
            nightMat.emission.wrapS = .repeat
            nightMat.emission.wrapT = .repeat
            nightMat.roughness.contents = style == .glass ? 0.22 : 0.82
            buildingNightMaterials[style] = nightMat
        }
    }

    // MARK: - 60 FPS Continuous Interpolation & Procedural World Rendering

    func renderer(_ renderer: SCNSceneRenderer, updateAtTime time: TimeInterval) {
        let dt: Double
        if let last = lastFrameTime {
            dt = min(0.05, max(0.001, time - last))
        } else {
            dt = 1.0 / 60.0
        }
        lastFrameTime = time

        lock.lock()
        let route = activeRoute
        let scenery = activeScenery
        let theme = pendingTheme
        let rVer = routeVersion
        let tSpeed = targetIsRiding ? targetSpeedMPS : 0.0
        let tCadence = targetIsRiding ? targetCadenceRPM : 0.0
        let tGrade = targetGradePercent
        let tDist = targetDistanceMeters
        let tDistStamp = targetDistanceTimestamp
        let tPower = targetPowerWatts
        let tFTP = targetFTPWatts
        let showGate = targetShowGate
        let upcomingGate = targetUpcomingGate
        let gateStamp = targetGateTimestamp
        let zoneHex = targetZoneHex
        let camMode = pendingCameraMode
        let lightMode = pendingLightingMode
        let showPacers = pendingShowPacers
        let riding = targetIsRiding
        lock.unlock()

        if lastRenderedRouteVersion != rVer {
            lastRenderedRouteVersion = rVer
            visualDistance = tDist
            hasVisualHeading = false
            pacersSeeded = false
            smoothedCamPos = nil
            smoothedCamLookAt = nil
        }

        if currentTheme != theme {
            terrainMaterial.diffuse.contents = ProceduralWorldTextures.terrainDiffuse(for: theme)
            rockMaterial.diffuse.contents = ProceduralWorldTextures.rockDiffuse(for: theme)
            rebuildVegetationForTheme(theme)
        }
        if currentTheme != theme || currentLighting != lightMode {
            applyAtmosphere(theme: theme, lighting: lightMode, zoneHex: zoneHex)
        }

        // Smooth velocity, cadence, power ratio, and grade at 60 FPS
        let alpha = min(1.0, dt * 5.0)
        smoothedSpeed += (tSpeed - smoothedSpeed) * alpha
        smoothedCadence += (tCadence - smoothedCadence) * alpha
        smoothedGrade += (tGrade - smoothedGrade) * min(1.0, dt * 3.0)
        let powerRatio = Double(tPower) / Double(max(60, tFTP))
        smoothedPowerRatio += (powerRatio - smoothedPowerRatio) * min(1.0, dt * 3.5)

        // Monotonic forward-only 60 FPS distance interpolation:
        // Telemetry arrives at ~1 Hz, so extrapolate expected continuous position from
        // `targetDistanceTimestamp` and gently bias forward velocity — NEVER pull backward.
        if riding {
            let now = CACurrentMediaTime()
            let elapsedSinceTick = (tDistStamp > 0) ? max(0.0, min(1.5, now - tDistStamp)) : 0.0
            let expectedDist = tDist + smoothedSpeed * elapsedSinceTick
            let distErr = expectedDist - visualDistance
            if abs(distErr) > 45.0 {
                visualDistance = tDist
            } else {
                let maxSlowdown = smoothedSpeed * 0.25
                let maxBoost = max(0.4, smoothedSpeed * 0.35)
                let speedAdjust = max(-maxSlowdown, min(maxBoost, distErr * 0.65))
                let forwardSpeed = max(0.0, smoothedSpeed + speedAdjust)
                visualDistance += forwardSpeed * dt
            }
        } else {
            if abs(tDist - visualDistance) > 2.0 {
                visualDistance = tDist
            } else {
                visualDistance += (tDist - visualDistance) * min(1.0, dt * 4.0)
            }
        }

        // Animate shimmering water UV ripples & roadside spectator cheering
        waterScrollTime += dt
        spectatorWaveTime += dt * 4.2
        let scrollU = SCNFloat((waterScrollTime * 0.045).truncatingRemainder(dividingBy: 1.0))
        let scrollV = SCNFloat((waterScrollTime * 0.030).truncatingRemainder(dividingBy: 1.0))
        let waterScale = SCNMatrix4MakeScale(4.0, 6.0, 1.0)
        waterMaterial.diffuse.contentsTransform = SCNMatrix4Translate(waterScale, scrollU, scrollV, 0)

        // Power-Reactive Glow mode modulates road edge lines & streetlights live
        if lightMode == .powerGlow {
            let zCol = colorFromHex(zoneHex)
            let pulse = 0.65 + 0.35 * sin(crankAngle * 1.5)
            let reactive = zCol.withAlphaComponent(CGFloat(max(0.45, min(1.0, pulse))))
            edgeLineMaterial.emission.contents = reactive
            lampBulbMaterial.diffuse.contents = zCol
            lampBulbMaterial.emission.contents = reactive
        }

        // Animate player aero bike + IK cyclist
        let wheelRadius = 0.34
        wheelAngle -= (smoothedSpeed * dt) / wheelRadius
        crankAngle += (smoothedCadence / 60.0) * 2.0 * .pi * dt

        let shouldStand = riding && (smoothedPowerRatio >= 1.12 || (smoothedGrade >= 5.5 && smoothedCadence >= 25 && smoothedCadence <= 78))
        let shouldAero = riding && !shouldStand && smoothedGrade <= -2.5 && smoothedSpeed >= 9.5
        standFactor += ((shouldStand ? 1.0 : 0.0) - standFactor) * min(1.0, dt * 3.5)
        aeroFactor += ((shouldAero ? 1.0 : 0.0) - aeroFactor) * min(1.0, dt * 3.0)

        RealisticCyclistBuilder.animate(
            rig: playerRig,
            wheelAngle: wheelAngle,
            crankAngle: crankAngle,
            gradePercent: smoothedGrade,
            standFactor: standFactor,
            aeroFactor: aeroFactor,
            riding: riding,
            zoneColor: colorFromHex(zoneHex)
        )

        // Update road segments, contoured hillsides, OSM buildings/lakes/landmarks, vegetation, pacers & camera
        updateContouredWorld(
            route: route,
            scenery: scenery,
            baseDistance: visualDistance,
            dt: dt,
            riding: riding,
            ftpWatts: tFTP,
            showGate: showGate,
            upcomingGate: upcomingGate,
            gateStamp: gateStamp,
            cameraMode: camMode,
            lightingMode: lightMode,
            showPacers: showPacers
        )

        // Multi-altitude clouds drift naturally across the sky
        for item in cloudNodes {
            var x = Double(item.node.position.x) + dt * item.speed
            if x > 220 { x = -220 }
            item.node.position.x = SCNFloat(x)
        }
    }

    private func sampleRoutePoint(route: RouteCourse, at distance: Double) -> RouteTrackPoint {
        if distance >= 0 {
            return route.point(atDistance: distance)
        }
        let total = route.totalDistanceMeters
        // Closed loops wrap cleanly behind the start line; point-to-point courses extend smoothly from start
        if total > 200,
           let first = route.points.first,
           let last = route.points.last {
            let dLat = (first.latitude - last.latitude) * 111_000.0
            let dLon = (first.longitude - last.longitude) * 85_000.0
            if (dLat * dLat + dLon * dLon) < 250.0 * 250.0 {
                var wrapped = distance.truncatingRemainder(dividingBy: total)
                if wrapped < 0 { wrapped += total }
                return route.point(atDistance: wrapped)
            }
        }
        return route.point(atDistance: 0)
    }

    private func smoothedElevation(route: RouteCourse, at distance: Double) -> Double {
        let ePrev = sampleRoutePoint(route: route, at: distance - 4.0).elevationMeters
        let eMid = sampleRoutePoint(route: route, at: distance).elevationMeters
        let eNext = sampleRoutePoint(route: route, at: distance + 4.0).elevationMeters
        return (ePrev + 2.0 * eMid + eNext) * 0.25
    }

    private func updateContouredWorld(
        route: RouteCourse,
        scenery: OSMCorridorScenery?,
        baseDistance: Double,
        dt: Double,
        riding: Bool,
        ftpWatts: Int,
        showGate: Bool,
        upcomingGate: UpcomingIntervalGate?,
        gateStamp: TimeInterval,
        cameraMode: VirtualCameraMode,
        lightingMode: VirtualLightingMode,
        showPacers: Bool
    ) {
        let baseElev = smoothedElevation(route: route, at: baseDistance)

        // Continuously smooth rider heading across GPX vertices using shortest wrapped angle
        let rawHeading = route.point(atDistance: max(0.0, baseDistance + 4.0)).headingDegrees
        if !hasVisualHeading {
            visualHeadingDegrees = rawHeading
            hasVisualHeading = true
        } else {
            var headingDiff = rawHeading - visualHeadingDegrees
            while headingDiff > 180 { headingDiff -= 360 }
            while headingDiff < -180 { headingDiff += 360 }
            visualHeadingDegrees += headingDiff * min(1.0, dt * 4.5)
            if visualHeadingDegrees >= 360 { visualHeadingDegrees -= 360 }
            if visualHeadingDegrees < 0 { visualHeadingDegrees += 360 }
        }
        let baseHeading = visualHeadingDegrees

        let elevExaggeration = 3.0
        var subOffset = baseDistance.truncatingRemainder(dividingBy: roadSegmentLength)
        if subOffset < 0 { subOffset += roadSegmentLength }
        let baseSegmentIndex = Int(floor(baseDistance / roadSegmentLength))

        let totalSegs = segmentCount
        var curveRads = [Double](repeating: 0, count: totalSegs)
        var segPts: [RouteTrackPoint] = []
        segPts.reserveCapacity(totalSegs)

        for i in 0..<totalSegs {
            let relSeg = i - behindSegmentCount
            let distAlong = baseDistance + Double(relSeg) * roadSegmentLength - subOffset
            let pt = sampleRoutePoint(route: route, at: distAlong)
            segPts.append(pt)

            var dHeading = pt.headingDegrees - baseHeading
            while dHeading > 180 { dHeading -= 360 }
            while dHeading < -180 { dHeading += 360 }
            curveRads[i] = max(-0.55, min(0.55, dHeading * .pi / 180.0 * 0.45))
        }

        // Anchor x = 0 continuously at baseDistance (z = 2.0) and integrate BOTH forward and backward,
        // eliminating 6m segment-wrap snaps ahead AND keeping 144m of continuous road behind the cyclist!
        var lateralXs = [Double](repeating: 0, count: totalSegs)
        lateralXs[behindSegmentCount] = -sin(curveRads[behindSegmentCount]) * subOffset * 0.72
        if behindSegmentCount + 1 < totalSegs {
            for i in (behindSegmentCount + 1)..<totalSegs {
                lateralXs[i] = lateralXs[i - 1] + sin(curveRads[i - 1]) * roadSegmentLength * 0.72
            }
        }
        if behindSegmentCount > 0 {
            for i in stride(from: behindSegmentCount - 1, through: 0, by: -1) {
                lateralXs[i] = lateralXs[i + 1] - sin(curveRads[i]) * roadSegmentLength * 0.72
            }
        }

        var spinePoints: [(z: Double, x: Double, y: Double, pitch: Double, yaw: Double)] = []
        spinePoints.reserveCapacity(totalSegs)

        let showStreetLamps = (lightingMode == .eveningLights || lightingMode == .goldenHour || lightingMode == .powerGlow)

        for i in 0..<totalSegs {
            let relSeg = i - behindSegmentCount
            let distAlong = baseDistance + Double(relSeg) * roadSegmentLength - subOffset
            let pt = segPts[i]
            let curveRad = curveRads[i]
            let lateralX = lateralXs[i]

            let z = 2.0 - Double(relSeg) * roadSegmentLength + subOffset
            let y = (smoothedElevation(route: route, at: distAlong) - baseElev) * elevExaggeration
            let nextY = (smoothedElevation(route: route, at: distAlong + roadSegmentLength) - baseElev) * elevExaggeration
            let segPitch = atan2(nextY - y, roadSegmentLength)
            let segYaw = -curveRad * 0.65

            let seg = segments[i]
            seg.root.position = SCNVector3(SCNFloat(lateralX), SCNFloat(y), SCNFloat(z))
            seg.root.eulerAngles = SCNVector3(SCNFloat(segPitch), SCNFloat(segYaw), SCNFloat(0))

            let worldIdx = baseSegmentIndex + relSeg
            seg.dash.isHidden = (abs(worldIdx) % 2 != 0)

            let segGrade = pt.gradePercent
            let showChevron = (segGrade >= 2.2) && (abs(worldIdx) % 2 == 0)
            seg.chevronLeft.isHidden = !showChevron
            seg.chevronRight.isHidden = !showChevron
            if showChevron {
                let cColor: PlatformColor
                if segGrade >= 6.0 {
                    cColor = PlatformColor(red: 1.0, green: 0.25, blue: 0.35, alpha: 0.96)
                } else if segGrade >= 3.8 {
                    cColor = PlatformColor(red: 1.0, green: 0.56, blue: 0.14, alpha: 0.96)
                } else {
                    cColor = PlatformColor(red: 1.0, green: 0.85, blue: 0.22, alpha: 0.94)
                }
                seg.chevronLeft.geometry?.firstMaterial?.diffuse.contents = cColor
                seg.chevronLeft.geometry?.firstMaterial?.emission.contents = cColor
                seg.chevronRight.geometry?.firstMaterial?.diffuse.contents = cColor
                seg.chevronRight.geometry?.firstMaterial?.emission.contents = cColor
            }

            let showPost = (abs(worldIdx) % 3 == 0)
            seg.leftPost.isHidden = !showPost
            seg.rightPost.isHidden = !showPost
            seg.streetLamp.isHidden = !(showStreetLamps && (abs(worldIdx) % 6 == 0))

            // Gently vary outer hillside ridge height smoothly with world distance
            let ridgeWave = sin(Double(worldIdx) * 0.16) * 1.6
            seg.leftRidge.position.y = SCNFloat(1.6 + ridgeWave)
            seg.rightRidge.position.y = SCNFloat(1.6 - ridgeWave * 0.8)

            spinePoints.append((z: z, x: lateralX, y: y, pitch: segPitch, yaw: segYaw))
        }

        let maxSpineIdx = max(0, spinePoints.count - 1)
        let minAheadDist = -Double(behindSegmentCount - 1) * roadSegmentLength
        let maxAheadDist = Double(forwardSegmentCount - 2) * roadSegmentLength
        func sampleRoadPose(aheadDist: Double) -> (x: Double, y: Double, z: Double, pitch: Double, yaw: Double) {
            let clampedAhead = max(minAheadDist, min(maxAheadDist, aheadDist))
            let exactY = (smoothedElevation(route: route, at: baseDistance + clampedAhead) - baseElev) * elevExaggeration
            let exactIdx = max(0.0, min(Double(maxSpineIdx), Double(behindSegmentCount) + (clampedAhead + subOffset) / roadSegmentLength))
            let i0 = Int(floor(exactIdx))
            let i1 = min(maxSpineIdx, i0 + 1)
            let frac = exactIdx - Double(i0)
            let x = spinePoints[i0].x + (spinePoints[i1].x - spinePoints[i0].x) * frac
            let pitch = spinePoints[i0].pitch + (spinePoints[i1].pitch - spinePoints[i0].pitch) * frac
            let yaw = spinePoints[i0].yaw + (spinePoints[i1].yaw - spinePoints[i0].yaw) * frac
            let z = 2.0 - clampedAhead
            return (x, exactY, z, pitch, yaw)
        }

        // Anchor hero cyclist smoothly on asphalt with gentle curve-steering yaw
        let bikePose = sampleRoadPose(aheadDist: 5.8)
        let bikeY = bikePose.y
        smoothedRiderYaw += (bikePose.yaw - smoothedRiderYaw) * min(1.0, dt * 6.0)
        playerRig.root.position = SCNVector3(SCNFloat(bikePose.x), SCNFloat(bikeY + 0.04), SCNFloat(-3.8))
        playerRig.root.eulerAngles.y = SCNFloat(smoothedRiderYaw)

        // Keep sky dome centered on rider height so horizon stays natural even on massive mountain climbs
        skyDomeNode.position = SCNVector3(SCNFloat(bikePose.x), SCNFloat(bikeY), SCNFloat(-4.0))

        // Broadcast camera director
        let riderPitch = atan(max(-0.18, min(0.32, smoothedGrade / 100.0 * elevExaggeration)))
        updateBroadcastCamera(
            mode: cameraMode,
            riding: riding,
            dt: dt,
            bikeX: bikePose.x,
            bikeY: bikeY,
            riderPitch: riderPitch
        )

        // Position roadside multi-canopy trees & grass tufts continuously BOTH ahead (-225m) AND behind (+135m)
        let propLoopLen = 360.0
        for item in vegetationProps {
            var relDist = (item.zAnchorOffset - baseDistance).truncatingRemainder(dividingBy: propLoopLen)
            if relDist < 0 { relDist += propLoopLen }
            let wrappedZ = 135.0 - relDist
            let aheadDist = 2.0 - wrappedZ
            let pose = sampleRoadPose(aheadDist: aheadDist)
            item.node.position = SCNVector3(
                SCNFloat(pose.x + item.lateralOffset),
                SCNFloat(pose.y - 0.24),
                SCNFloat(wrappedZ)
            )
        }

        let tuftLoopLen = 260.0
        for item in grassTufts {
            var relDist = (item.zAnchorOffset - baseDistance).truncatingRemainder(dividingBy: tuftLoopLen)
            if relDist < 0 { relDist += tuftLoopLen }
            let wrappedZ = 105.0 - relDist
            let aheadDist = 2.0 - wrappedZ
            let pose = sampleRoadPose(aheadDist: aheadDist)
            item.node.position = SCNVector3(
                SCNFloat(pose.x + item.lateralOffset),
                SCNFloat(pose.y - 0.12),
                SCNFloat(wrappedZ)
            )
        }

        // Update real OSM / biome 3D buildings, shimmering lakes & roadside landmarks!
        updateCorridorScenery(
            route: route,
            scenery: scenery,
            baseDistance: baseDistance,
            lightingMode: lightingMode,
            sampleRoadPose: sampleRoadPose
        )

        // Update AI Pacer Cyclists
        updatePacerBots(
            route: route,
            baseDistance: baseDistance,
            dt: dt,
            riding: riding,
            ftpWatts: ftpWatts,
            showPacers: showPacers,
            sampleRoadPose: sampleRoadPose
        )

        // Layered snow-capped mountains parallaxing on BOTH front and rear horizons
        for (idx, m) in mountainNodes.enumerated() {
            let isRear = Double(m.position.z) > 0
            let pitchShift = isRear ? (-riderPitch * 24.0) : (riderPitch * 28.0)
            let baseY = 10.0 + Double(idx % 3) * 8.0 + pitchShift
            m.position.y = SCNFloat(baseY)
        }

        // Distance-matched 15s glowing interval gate
        if let gateNode {
            if let gate = upcomingGate, riding {
                let elapsedSinceUpdate = max(0.0, min(1.4, CACurrentMediaTime() - gateStamp))
                let liveAheadFromBike = gate.distanceAheadMeters - smoothedSpeed * elapsedSinceUpdate
                let aheadFromOrigin = liveAheadFromBike + 5.8
                if aheadFromOrigin > -3.0 && aheadFromOrigin < 220.0 {
                    gateNode.isHidden = false
                    let gPose = sampleRoadPose(aheadDist: aheadFromOrigin)
                    gateNode.position = SCNVector3(SCNFloat(gPose.x), SCNFloat(gPose.y), SCNFloat(gPose.z))
                    gateNode.eulerAngles = SCNVector3(SCNFloat(gPose.pitch), SCNFloat(gPose.yaw), SCNFloat(0))
                    let gCol = colorFromHex(gate.nextZoneHex)
                    gateMaterial.diffuse.contents = gCol
                    gateMaterial.emission.contents = gCol
                    gateCurtainMaterial.diffuse.contents = gCol.withAlphaComponent(0.16)
                    gateCurtainMaterial.emission.contents = gCol.withAlphaComponent(0.22)
                } else {
                    gateNode.isHidden = true
                }
            } else {
                _ = showGate
                gateNode.isHidden = true
            }
        }
    }

    // MARK: - Real OSM / GPX Corridor Buildings, Shimmering Lakes & Landmarks

    private func updateCorridorScenery(
        route: RouteCourse,
        scenery: OSMCorridorScenery?,
        baseDistance: Double,
        lightingMode: VirtualLightingMode,
        sampleRoadPose: (Double) -> (x: Double, y: Double, z: Double, pitch: Double, yaw: Double)
    ) {
        guard let scenery else {
            for b in buildingPool { b.root.isHidden = true }
            for w in waterPool { w.root.isHidden = true }
            for (_, list) in landmarkPool { for item in list { item.root.isHidden = true } }
            return
        }

        let totalLen = max(1000.0, route.totalDistanceMeters)
        let loopedBase = baseDistance.truncatingRemainder(dividingBy: totalLen)
        let useNightFacades = (lightingMode == .eveningLights || lightingMode == .goldenHour || lightingMode == .powerGlow)

        func relativeForwardDistance(to featureDist: Double) -> Double {
            var delta = featureDist - loopedBase
            if delta < -140.0 { delta += totalLen }
            if delta > totalLen - 140.0 { delta -= totalLen }
            return delta
        }

        // 1. Buildings (pooled up to 28 visible simultaneously from -130m behind to +235m ahead)
        var bUsed = 0
        for b in scenery.buildings {
            guard bUsed < buildingPool.count else { break }
            let delta = relativeForwardDistance(to: b.distanceMeters)
            guard delta >= -130.0 && delta <= 235.0 else { continue }

            let ahead = delta + 5.8
            let pose = sampleRoadPose(ahead)
            let slot = buildingPool[bUsed]
            bUsed += 1

            slot.root.isHidden = false
            slot.root.position = SCNVector3(
                SCNFloat(pose.x + b.lateralMeters),
                SCNFloat(pose.y - 0.35),
                SCNFloat(pose.z)
            )
            slot.root.eulerAngles = SCNVector3(SCNFloat(0), SCNFloat(pose.yaw), SCNFloat(0))

            slot.body.scale = SCNVector3(SCNFloat(b.widthMeters), SCNFloat(b.heightMeters), SCNFloat(b.depthMeters))
            slot.body.position = SCNVector3(SCNFloat(0), SCNFloat(b.heightMeters * 0.5), SCNFloat(0))
            let mat = (useNightFacades ? buildingNightMaterials[b.style] : buildingDayMaterials[b.style])
                ?? buildingDayMaterials[.brick]!
            slot.body.geometry?.materials = [mat]

            slot.roof.isHidden = !b.hasPitchedRoof
            if b.hasPitchedRoof {
                slot.roof.scale = SCNVector3(SCNFloat(b.widthMeters * 1.06), SCNFloat(min(4.2, b.widthMeters * 0.32)), SCNFloat(b.depthMeters * 1.06))
                slot.roof.position = SCNVector3(SCNFloat(0), SCNFloat(b.heightMeters + min(4.2, b.widthMeters * 0.32) * 0.48), SCNFloat(0))
            }
        }
        for idx in bUsed..<buildingPool.count {
            buildingPool[idx].root.isHidden = true
        }

        // 2. Shimmering Lakes & Rivers (pooled up to 6 visible simultaneously)
        var wUsed = 0
        for lake in scenery.lakes {
            guard wUsed < waterPool.count else { break }
            let delta = relativeForwardDistance(to: lake.distanceMeters)
            guard delta >= -135.0 && delta <= 260.0 else { continue }

            let ahead = max(-135.0, min(230.0, delta + 5.8))
            let pose = sampleRoadPose(ahead)
            let slot = waterPool[wUsed]
            wUsed += 1

            slot.root.isHidden = false
            slot.root.position = SCNVector3(
                SCNFloat(pose.x + lake.lateralMeters),
                SCNFloat(pose.y - 0.14),
                SCNFloat(2.0 - (delta + 5.8))
            )
            slot.root.eulerAngles = SCNVector3(SCNFloat(0), SCNFloat(pose.yaw), SCNFloat(0))
            slot.surface.scale = SCNVector3(SCNFloat(lake.widthMeters), SCNFloat(1.0), SCNFloat(lake.lengthMeters))
            slot.shore.scale = SCNVector3(SCNFloat(lake.widthMeters + 4.5), SCNFloat(1.0), SCNFloat(lake.lengthMeters + 4.5))
        }
        for idx in wUsed..<waterPool.count {
            waterPool[idx].root.isHidden = true
        }

        // 3. Roadside Landmarks (rock outcrops, lighthouses, bridges, spectators, park dogs)
        var usedCounts: [OSMLandmarkFeature.Kind: Int] = [:]
        for lm in scenery.landmarks {
            guard let pool = landmarkPool[lm.kind] else { continue }
            let used = usedCounts[lm.kind, default: 0]
            guard used < pool.count else { continue }

            let delta = relativeForwardDistance(to: lm.distanceMeters)
            guard delta >= -125.0 && delta <= 220.0 else { continue }

            let ahead = delta + 5.8
            let pose = sampleRoadPose(ahead)
            let slot = pool[used]
            usedCounts[lm.kind] = used + 1

            slot.root.isHidden = false
            let yOffset: Double = (lm.kind == .bridgeArch) ? 0.0 : -0.22
            slot.root.position = SCNVector3(
                SCNFloat(pose.x + lm.lateralMeters),
                SCNFloat(pose.y + yOffset),
                SCNFloat(pose.z)
            )
            let faceRoadYaw = (lm.kind == .bridgeArch) ? pose.yaw : (pose.yaw + (lm.lateralMeters > 0 ? -Double.pi / 2 : Double.pi / 2))
            slot.root.eulerAngles = SCNVector3(SCNFloat(0), SCNFloat(faceRoadYaw), SCNFloat(0))
            let s = SCNFloat(lm.scale)
            slot.root.scale = SCNVector3(s, s, s)

            // Lively subtle animation for cheering spectators, wagging dogs, and lighthouse beacon
            if let anim = slot.animatablePart {
                switch lm.kind {
                case .spectatorGroup:
                    anim.eulerAngles.z = SCNFloat(sin(spectatorWaveTime + Double(used)) * 0.45)
                case .parkDog:
                    anim.eulerAngles.z = SCNFloat(sin(spectatorWaveTime * 2.2 + Double(used)) * 0.35)
                case .lighthouse:
                    anim.eulerAngles.y = SCNFloat(waterScrollTime * 1.4)
                default:
                    break
                }
            }
        }
        for (kind, pool) in landmarkPool {
            let used = usedCounts[kind, default: 0]
            for idx in used..<pool.count {
                pool[idx].root.isHidden = true
            }
        }
    }

    // MARK: - Broadcast Camera Director

    private func updateBroadcastCamera(
        mode: VirtualCameraMode,
        riding: Bool,
        dt: Double,
        bikeX: Double,
        bikeY: Double,
        riderPitch: Double
    ) {
        let cutKey: String
        let desiredPos: SCNVector3
        let desiredLookAt: SCNVector3

        if !riding && mode == .autoBroadcast {
            orbitPhase += dt * 0.22
            let angle = 0.42 + sin(orbitPhase) * 0.45
            let radius = 6.2
            let cx = bikeX + sin(angle) * radius
            let cz = -3.8 + cos(angle) * radius
            let cy = bikeY + 1.55
            cutKey = "idleOrbit"
            desiredPos = SCNVector3(SCNFloat(cx), SCNFloat(cy), SCNFloat(cz))
            desiredLookAt = SCNVector3(SCNFloat(bikeX), SCNFloat(bikeY + 0.55), SCNFloat(-4.2))
        } else {
            let effectiveMode: VirtualCameraMode
            if mode == .autoBroadcast {
                let sequence: [(mode: VirtualCameraMode, duration: Double)] = [
                    (.motoChase, 9.0),
                    (.helicopter, 6.0),
                    (.lowWheel, 5.0),
                    (.frontQuarter, 5.0),
                    (.roadside, 5.0)
                ]
                broadcastShotElapsed += dt
                let currentDur = sequence[broadcastShotIndex % sequence.count].duration
                if broadcastShotElapsed >= currentDur {
                    broadcastShotElapsed = 0
                    broadcastShotIndex = (broadcastShotIndex + 1) % sequence.count
                    if sequence[broadcastShotIndex].mode == .roadside {
                        roadsideZOffset = -30.0
                    }
                }
                effectiveMode = sequence[broadcastShotIndex].mode
            } else {
                effectiveMode = mode
            }

            cutKey = effectiveMode.rawValue

            switch effectiveMode {
            case .motoChase, .autoBroadcast:
                let camHeight = bikeY + 1.72 - riderPitch * 0.35
                desiredPos = SCNVector3(SCNFloat(bikeX), SCNFloat(camHeight), SCNFloat(3.5))
                // Aim slightly lower than the bike's torso so the rider sits cleanly above the bottom telemetry HUD
                desiredLookAt = SCNVector3(SCNFloat(bikeX), SCNFloat(bikeY + 0.20 + riderPitch * 1.6), SCNFloat(-5.4))

            case .helicopter:
                // Frame cyclist in the upper-middle of the screen so the bottom HUD never blocks the avatar
                desiredPos = SCNVector3(SCNFloat(bikeX + 5.8), SCNFloat(bikeY + 6.9), SCNFloat(4.2))
                desiredLookAt = SCNVector3(SCNFloat(bikeX), SCNFloat(bikeY - 1.05), SCNFloat(-4.8))

            case .lowWheel:
                desiredPos = SCNVector3(SCNFloat(bikeX - 1.65), SCNFloat(bikeY + 0.68), SCNFloat(-0.9))
                desiredLookAt = SCNVector3(SCNFloat(bikeX + 0.12), SCNFloat(bikeY + 0.45), SCNFloat(-6.2))

            case .frontQuarter:
                desiredPos = SCNVector3(SCNFloat(bikeX + 2.4), SCNFloat(bikeY + 1.42), SCNFloat(-8.4))
                desiredLookAt = SCNVector3(SCNFloat(bikeX), SCNFloat(bikeY + 0.42), SCNFloat(-3.8))

            case .roadside:
                if riding {
                    roadsideZOffset += max(4.0, smoothedSpeed) * dt
                    if roadsideZOffset > 7.5 {
                        roadsideZOffset = -32.0
                    }
                } else {
                    roadsideZOffset = -10.0
                }
                desiredPos = SCNVector3(SCNFloat(bikeX + 4.4), SCNFloat(bikeY + 1.38), SCNFloat(roadsideZOffset))
                desiredLookAt = SCNVector3(SCNFloat(bikeX), SCNFloat(bikeY + 0.50), SCNFloat(-3.8))
            }
        }

        // Crisp TV cut on mode switch; silky exponential damping within the same camera angle
        if lastCameraCutKey != cutKey || smoothedCamPos == nil || smoothedCamLookAt == nil {
            lastCameraCutKey = cutKey
            smoothedCamPos = desiredPos
            smoothedCamLookAt = desiredLookAt
        } else if let prevPos = smoothedCamPos, let prevLook = smoothedCamLookAt {
            let camAlpha = SCNFloat(min(1.0, dt * 8.5))
            smoothedCamPos = SCNVector3(
                prevPos.x + (desiredPos.x - prevPos.x) * camAlpha,
                prevPos.y + (desiredPos.y - prevPos.y) * camAlpha,
                prevPos.z + (desiredPos.z - prevPos.z) * camAlpha
            )
            smoothedCamLookAt = SCNVector3(
                prevLook.x + (desiredLookAt.x - prevLook.x) * camAlpha,
                prevLook.y + (desiredLookAt.y - prevLook.y) * camAlpha,
                prevLook.z + (desiredLookAt.z - prevLook.z) * camAlpha
            )
        }

        if let pos = smoothedCamPos, let look = smoothedCamLookAt {
            cameraNode.position = pos
            // Always pass explicit world-up (0, 1, 0) so switching Front -> Moto never leaves the horizon tilted!
            cameraNode.look(
                at: look,
                up: SCNVector3(SCNFloat(0), SCNFloat(1), SCNFloat(0)),
                localFront: SCNVector3(SCNFloat(0), SCNFloat(0), SCNFloat(-1))
            )
        }
    }

    // MARK: - AI Pacer & Companion Cyclists (Upgraded Aero Rigs)

    private func buildPacerBots() {
        let specs: [(scheme: RealisticCyclistBuilder.ColorScheme, zone: PlatformColor, ftpFrac: Double, oncoming: Bool, offsetDist: Double, laneX: Double)] = [
            // Endurance Pacer (emerald kit)
            (.init(frame: PlatformColor(white: 0.92, alpha: 1), jerseyPrimary: PlatformColor(red: 0.12, green: 0.78, blue: 0.46, alpha: 1), jerseyAccent: PlatformColor(white: 0.12, alpha: 1), helmet: PlatformColor(white: 0.96, alpha: 1)),
             PlatformColor(red: 0.12, green: 0.78, blue: 0.46, alpha: 1), 0.72, false, 14.0, 1.45),
            // Tempo Pacer (amber kit)
            (.init(frame: PlatformColor(red: 0.16, green: 0.22, blue: 0.34, alpha: 1), jerseyPrimary: PlatformColor(red: 1.0, green: 0.62, blue: 0.12, alpha: 1), jerseyAccent: PlatformColor(red: 0.12, green: 0.14, blue: 0.20, alpha: 1), helmet: PlatformColor(red: 0.14, green: 0.16, blue: 0.22, alpha: 1)),
             PlatformColor(red: 1.0, green: 0.62, blue: 0.12, alpha: 1), 0.86, false, -8.0, -1.45),
            // Threshold Attacker (crimson/magenta kit)
            (.init(frame: PlatformColor(red: 0.96, green: 0.82, blue: 0.20, alpha: 1), jerseyPrimary: PlatformColor(red: 0.92, green: 0.20, blue: 0.48, alpha: 1), jerseyAccent: PlatformColor(white: 0.95, alpha: 1), helmet: PlatformColor(white: 0.96, alpha: 1)),
             PlatformColor(red: 0.92, green: 0.20, blue: 0.48, alpha: 1), 1.02, false, 28.0, 1.05),
            // Oncoming cyclist in opposite lane (cobalt kit)
            (.init(frame: PlatformColor(white: 0.85, alpha: 1), jerseyPrimary: PlatformColor(red: 0.16, green: 0.64, blue: 0.98, alpha: 1), jerseyAccent: PlatformColor(red: 0.08, green: 0.16, blue: 0.30, alpha: 1), helmet: PlatformColor(white: 0.95, alpha: 1)),
             PlatformColor(red: 0.16, green: 0.64, blue: 0.98, alpha: 1), 0.80, true, 95.0, -2.20)
        ]

        for (idx, spec) in specs.enumerated() {
            let rig = RealisticCyclistBuilder.build(scheme: spec.scheme, includeHeadlight: spec.oncoming)
            scene.rootNode.addChildNode(rig.root)
            pacerBots.append(
                PacerBot(
                    rig: rig,
                    zoneColor: spec.zone,
                    ftpFraction: spec.ftpFrac,
                    isOncoming: spec.oncoming,
                    distanceMeters: spec.offsetDist,
                    lateralOffset: spec.laneX,
                    initialPhase: Double(idx) * 1.4
                )
            )
        }
    }

    private func updatePacerBots(
        route: RouteCourse,
        baseDistance: Double,
        dt: Double,
        riding: Bool,
        ftpWatts: Int,
        showPacers: Bool,
        sampleRoadPose: (Double) -> (x: Double, y: Double, z: Double, pitch: Double, yaw: Double)
    ) {
        if !pacersSeeded {
            pacersSeeded = true
            let offsets = [14.0, -7.0, 26.0, 110.0]
            for (idx, bot) in pacerBots.enumerated() where idx < offsets.count {
                bot.distanceMeters = max(0, baseDistance + offsets[idx])
            }
        }

        for bot in pacerBots {
            guard showPacers else {
                bot.rig.root.isHidden = true
                continue
            }

            let botPoint = sampleRoutePoint(route: route, at: bot.distanceMeters)
            if !riding {
                // Halt all companion & oncoming riders cleanly when ride is stopped/paused (no pedaling in place!)
                bot.speedMPS = 0.0
            } else if bot.isOncoming {
                let oncomingSpeed = VirtualShiftingEngine.solveRoadSpeedMPS(
                    powerWatts: Double(ftpWatts) * bot.ftpFraction,
                    gradePercent: -botPoint.gradePercent,
                    totalMassKg: 78.0
                )
                bot.speedMPS = oncomingSpeed
                bot.distanceMeters -= oncomingSpeed * dt
                if bot.distanceMeters < baseDistance - 125.0 || bot.distanceMeters > baseDistance + 220.0 {
                    bot.distanceMeters = baseDistance + 175.0
                }
            } else {
                let gap = bot.distanceMeters - baseDistance
                var powerScale = 1.0
                if gap > 34.0 {
                    powerScale = 0.58
                } else if gap < -24.0 {
                    powerScale = 1.28
                }
                let targetWatts = Double(ftpWatts) * bot.ftpFraction * powerScale
                let targetSpeed = VirtualShiftingEngine.solveRoadSpeedMPS(
                    powerWatts: targetWatts,
                    gradePercent: botPoint.gradePercent,
                    totalMassKg: 76.0
                )
                bot.speedMPS += (targetSpeed - bot.speedMPS) * min(1.0, dt * 2.5)
                bot.distanceMeters += bot.speedMPS * dt
                if abs(bot.distanceMeters - baseDistance) > 125.0 {
                    bot.distanceMeters = baseDistance + (gap > 0 ? 45.0 : -18.0)
                }
            }

            let relAhead = (bot.distanceMeters - baseDistance) + 5.8
            if relAhead < -120.0 || relAhead > 210.0 {
                bot.rig.root.isHidden = true
                continue
            }
            bot.rig.root.isHidden = false

            let pose = sampleRoadPose(relAhead)
            bot.rig.root.position = SCNVector3(
                SCNFloat(pose.x + bot.lateralOffset),
                SCNFloat(pose.y + 0.04),
                SCNFloat(pose.z)
            )

            let botMoving = riding && bot.speedMPS > 0.5
            if botMoving {
                bot.wheelAngle -= (bot.speedMPS * dt) / 0.34
                let pacerCadence = 84.0
                bot.crankAngle += (pacerCadence / 60.0) * 2.0 * .pi * dt
            }

            RealisticCyclistBuilder.animate(
                rig: bot.rig,
                wheelAngle: bot.wheelAngle,
                crankAngle: bot.crankAngle,
                gradePercent: bot.isOncoming ? -botPoint.gradePercent : botPoint.gradePercent,
                standFactor: (botMoving && botPoint.gradePercent >= 6.0 && !bot.isOncoming) ? 0.8 : 0.0,
                aeroFactor: (botMoving && botPoint.gradePercent <= -3.0) ? 0.7 : 0.0,
                riding: botMoving,
                zoneColor: bot.zoneColor
            )
            let yaw = bot.isOncoming ? (pose.yaw + .pi) : pose.yaw
            bot.rig.root.eulerAngles.y = SCNFloat(yaw)
        }
    }

    // MARK: - Scene Construction

    private func buildSkyDomeAndSun() {
        let dome = SCNSphere(radius: 470)
        skyDomeMaterial.lightingModel = .constant
        skyDomeMaterial.isDoubleSided = true
        skyDomeMaterial.cullMode = .front
        dome.materials = [skyDomeMaterial]
        skyDomeNode.geometry = dome
        scene.rootNode.addChildNode(skyDomeNode)

        let disc = SCNSphere(radius: 18)
        sunDiscMaterial.lightingModel = .constant
        sunDiscMaterial.diffuse.contents = PlatformColor(red: 1.0, green: 0.96, blue: 0.82, alpha: 1)
        disc.materials = [sunDiscMaterial]
        sunDiscNode.geometry = disc
        sunDiscNode.position = SCNVector3(SCNFloat(140), SCNFloat(150), SCNFloat(-360))
        scene.rootNode.addChildNode(sunDiscNode)
    }

    private func buildRoadRibbon() {
        let roadMat = SCNMaterial()
        roadMat.diffuse.contents = ProceduralWorldTextures.asphaltDiffuse()
        roadMat.diffuse.wrapS = .repeat
        roadMat.diffuse.wrapT = .repeat
        roadMat.diffuse.contentsTransform = SCNMatrix4MakeScale(1.4, 1.2, 1)
        roadMat.roughness.contents = 0.86

        let curbMat = SCNMaterial()
        curbMat.diffuse.contents = PlatformColor(white: 0.62, alpha: 1)
        curbMat.roughness.contents = 0.90

        edgeLineMaterial.diffuse.contents = PlatformColor(white: 0.92, alpha: 0.94)

        let dashMat = SCNMaterial()
        dashMat.diffuse.contents = PlatformColor(red: 1.0, green: 0.82, blue: 0.16, alpha: 1.0)

        let postMat = SCNMaterial()
        postMat.diffuse.contents = PlatformColor(white: 0.88, alpha: 1)

        let poleMat = SCNMaterial()
        poleMat.diffuse.contents = PlatformColor(white: 0.24, alpha: 1)
        poleMat.metalness.contents = 0.4

        lampBulbMaterial.diffuse.contents = PlatformColor(red: 1.0, green: 0.86, blue: 0.56, alpha: 1)
        lampBulbMaterial.emission.contents = PlatformColor(red: 1.0, green: 0.78, blue: 0.42, alpha: 1)

        for idx in 0..<segmentCount {
            let root = SCNNode()

            // Textured asphalt road slab
            let deckGeo = SCNBox(width: 7.8, height: 0.16, length: CGFloat(roadSegmentLength + 0.45), chamferRadius: 0)
            deckGeo.materials = [roadMat]
            let deck = SCNNode(geometry: deckGeo)
            deck.position = SCNVector3(SCNFloat(0), SCNFloat(-0.08), SCNFloat(-roadSegmentLength / 2.0))
            root.addChildNode(deck)

            // Granite curbs flanking the asphalt
            for side: Double in [-4.02, 4.02] {
                let curbGeo = SCNBox(width: 0.28, height: 0.20, length: CGFloat(roadSegmentLength + 0.40), chamferRadius: 0.03)
                curbGeo.materials = [curbMat]
                let curb = SCNNode(geometry: curbGeo)
                curb.position = SCNVector3(SCNFloat(side), SCNFloat(-0.04), SCNFloat(-roadSegmentLength / 2.0))
                root.addChildNode(curb)
            }

            // Crisp road shoulder stripes
            for side: Double in [-3.55, 3.55] {
                let lineGeo = SCNBox(width: 0.14, height: 0.02, length: CGFloat(roadSegmentLength + 0.35), chamferRadius: 0)
                lineGeo.materials = [edgeLineMaterial]
                let line = SCNNode(geometry: lineGeo)
                line.position = SCNVector3(SCNFloat(side), SCNFloat(0.01), SCNFloat(-roadSegmentLength / 2.0))
                root.addChildNode(line)
            }

            let dashGeo = SCNBox(width: 0.15, height: 0.025, length: 3.2, chamferRadius: 0)
            dashGeo.materials = [dashMat]
            let dash = SCNNode(geometry: dashGeo)
            dash.position = SCNVector3(SCNFloat(0), SCNFloat(0.012), SCNFloat(-roadSegmentLength / 2.0))
            root.addChildNode(dash)

            // Climb chevrons
            let chevMat = SCNMaterial()
            let chevGeo = SCNBox(width: 0.36, height: 0.035, length: 2.15, chamferRadius: 0.02)
            chevGeo.materials = [chevMat]
            let chevL = SCNNode(geometry: chevGeo)
            chevL.position = SCNVector3(SCNFloat(-0.74), SCNFloat(0.025), SCNFloat(-roadSegmentLength / 2.0))
            chevL.eulerAngles = SCNVector3(SCNFloat(0), SCNFloat(-0.72), SCNFloat(0))
            chevL.isHidden = true
            root.addChildNode(chevL)

            let chevR = SCNNode(geometry: chevGeo)
            chevR.position = SCNVector3(SCNFloat(0.74), SCNFloat(0.025), SCNFloat(-roadSegmentLength / 2.0))
            chevR.eulerAngles = SCNVector3(SCNFloat(0), SCNFloat(0.72), SCNFloat(0))
            chevR.isHidden = true
            root.addChildNode(chevR)

            // Inner lush textured meadow verges
            let bankGeo = SCNBox(width: 68.0, height: 0.45, length: CGFloat(roadSegmentLength + 0.8), chamferRadius: 0)
            bankGeo.materials = [terrainMaterial]
            let leftBank = SCNNode(geometry: bankGeo)
            leftBank.position = SCNVector3(SCNFloat(-38.1), SCNFloat(-0.28), SCNFloat(-roadSegmentLength / 2.0))
            root.addChildNode(leftBank)

            let rightBank = SCNNode(geometry: bankGeo)
            rightBank.position = SCNVector3(SCNFloat(38.1), SCNFloat(-0.28), SCNFloat(-roadSegmentLength / 2.0))
            root.addChildNode(rightBank)

            // Outer sculpted rolling hillside ridges (overlapping zero-chamfer slabs prevent segment seams)
            let ridgeGeo = SCNBox(width: 48.0, height: 8.5, length: CGFloat(roadSegmentLength + 1.8), chamferRadius: 0)
            ridgeGeo.materials = [terrainMaterial]
            let leftRidge = SCNNode(geometry: ridgeGeo)
            leftRidge.position = SCNVector3(SCNFloat(-78.0), SCNFloat(1.6), SCNFloat(-roadSegmentLength / 2.0))
            leftRidge.eulerAngles = SCNVector3(SCNFloat(0), SCNFloat(0), SCNFloat(-0.18))
            root.addChildNode(leftRidge)

            let rightRidge = SCNNode(geometry: ridgeGeo)
            rightRidge.position = SCNVector3(SCNFloat(78.0), SCNFloat(1.6), SCNFloat(-roadSegmentLength / 2.0))
            rightRidge.eulerAngles = SCNVector3(SCNFloat(0), SCNFloat(0), SCNFloat(0.18))
            root.addChildNode(rightRidge)

            // Roadside reflector posts
            let postGeo = SCNCylinder(radius: 0.06, height: 0.95)
            postGeo.materials = [postMat]
            let leftPost = SCNNode(geometry: postGeo)
            leftPost.position = SCNVector3(SCNFloat(-4.5), SCNFloat(0.45), SCNFloat(-roadSegmentLength / 2.0))
            root.addChildNode(leftPost)

            let rightPost = SCNNode(geometry: postGeo)
            rightPost.position = SCNVector3(SCNFloat(4.5), SCNFloat(0.45), SCNFloat(-roadSegmentLength / 2.0))
            root.addChildNode(rightPost)

            // Overhanging streetlamp
            let lampRoot = SCNNode()
            let lampSide: Double = (idx % 2 == 0) ? -4.8 : 4.8
            let armDir: Double = (lampSide < 0) ? 1.0 : -1.0
            let poleGeo = SCNCylinder(radius: 0.085, height: 6.2)
            poleGeo.materials = [poleMat]
            let poleNode = SCNNode(geometry: poleGeo)
            poleNode.position = SCNVector3(SCNFloat(lampSide), SCNFloat(3.1), SCNFloat(-roadSegmentLength / 2.0))
            lampRoot.addChildNode(poleNode)

            let armGeo = SCNBox(width: 1.8, height: 0.085, length: 0.085, chamferRadius: 0.02)
            armGeo.materials = [poleMat]
            let armNode = SCNNode(geometry: armGeo)
            armNode.position = SCNVector3(SCNFloat(lampSide + armDir * 0.85), SCNFloat(6.1), SCNFloat(-roadSegmentLength / 2.0))
            lampRoot.addChildNode(armNode)

            let bulbGeo = SCNSphere(radius: 0.22)
            bulbGeo.materials = [lampBulbMaterial]
            let bulbNode = SCNNode(geometry: bulbGeo)
            bulbNode.position = SCNVector3(SCNFloat(lampSide + armDir * 1.65), SCNFloat(5.96), SCNFloat(-roadSegmentLength / 2.0))
            lampRoot.addChildNode(bulbNode)
            lampRoot.isHidden = true
            root.addChildNode(lampRoot)

            scene.rootNode.addChildNode(root)
            segments.append(
                RoadSegmentNodes(
                    root: root,
                    deck: deck,
                    dash: dash,
                    chevronLeft: chevL,
                    chevronRight: chevR,
                    leftBank: leftBank,
                    rightBank: rightBank,
                    leftRidge: leftRidge,
                    rightRidge: rightRidge,
                    leftPost: leftPost,
                    rightPost: rightPost,
                    streetLamp: lampRoot
                )
            )
        }
    }

    private func buildLayeredMountainRange() {
        let snowMat = SCNMaterial()
        snowMat.diffuse.contents = PlatformColor(red: 0.92, green: 0.95, blue: 0.99, alpha: 1)
        snowMat.roughness.contents = 0.68

        let specs: [(x: Double, z: Double, r: CGFloat, h: CGFloat, snowCap: Bool)] = [
            // Front horizon mountains (-Z)
            (-165, -310, 88, 92, true),
            (-86, -345, 108, 126, true),
            (6, -360, 118, 142, true),
            (98, -335, 96, 114, true),
            (178, -300, 82, 86, false),
            (-120, -270, 66, 62, false),
            (54, -275, 72, 68, false),
            (-36, -265, 58, 52, false),
            // Rear horizon mountains (+Z) for seamless Front-facing camera depth!
            (-155, 295, 84, 88, true),
            (-64, 330, 104, 118, true),
            (32, 345, 112, 132, true),
            (126, 315, 92, 104, true),
            (-105, 255, 62, 58, false),
            (72, 260, 68, 64, false)
        ]

        for p in specs {
            let cluster = SCNNode()
            // Multi-faceted jagged mountain body (low radial segment count creates crisp rocky alpine ridges!)
            let mainPeak = SCNCone(topRadius: 2.5, bottomRadius: p.r, height: p.h)
            mainPeak.radialSegmentCount = 7
            mainPeak.materials = [rockMaterial]
            let mainNode = SCNNode(geometry: mainPeak)
            cluster.addChildNode(mainNode)

            // Secondary offset shoulder ridge for natural asymmetric silhouette
            let shoulder = SCNCone(topRadius: 4.0, bottomRadius: p.r * 0.65, height: p.h * 0.72)
            shoulder.radialSegmentCount = 6
            shoulder.materials = [rockMaterial]
            let shNode = SCNNode(geometry: shoulder)
            shNode.position = SCNVector3(SCNFloat(p.r * 0.35), SCNFloat(-p.h * 0.14), SCNFloat(12))
            cluster.addChildNode(shNode)

            if p.snowCap {
                let cap = SCNCone(topRadius: 2.2, bottomRadius: p.r * 0.33, height: p.h * 0.34)
                cap.radialSegmentCount = 7
                cap.materials = [snowMat]
                let capNode = SCNNode(geometry: cap)
                capNode.position = SCNVector3(SCNFloat(0), SCNFloat(p.h * 0.34), SCNFloat(0))
                cluster.addChildNode(capNode)
            }

            cluster.position = SCNVector3(SCNFloat(p.x), SCNFloat(10), SCNFloat(p.z))
            scene.rootNode.addChildNode(cluster)
            mountainNodes.append(cluster)
        }
    }

    private func buildVolumetricClouds() {
        for i in 0..<20 {
            let cluster = SCNNode()
            let puffCount = 4 + (i % 3)
            for j in 0..<puffCount {
                let rad = CGFloat(5.5 + Double((i * 3 + j * 2) % 5) * 2.4)
                let puff = SCNSphere(radius: rad)
                puff.materials = [cloudMaterial]
                let n = SCNNode(geometry: puff)
                let ox = Double(j) * 7.2 - Double(puffCount - 1) * 3.6
                let oy = (j % 2 == 0) ? 1.8 : -0.6
                let oz = Double((j * 3) % 5 - 2) * 2.2
                n.position = SCNVector3(SCNFloat(ox), SCNFloat(oy), SCNFloat(oz))
                n.scale = SCNVector3(SCNFloat(1.65), SCNFloat(0.52), SCNFloat(0.95))
                cluster.addChildNode(n)
            }
            let xPos = Double(-205 + i * 22)
            let yPos = Double(42 + (i % 4) * 14)
            let zPos: Double = (i < 13)
                ? Double(-125 - (i % 5) * 48)
                : Double(115 + ((i - 13) % 4) * 45)
            cluster.position = SCNVector3(SCNFloat(xPos), SCNFloat(yPos), SCNFloat(zPos))
            scene.rootNode.addChildNode(cluster)
            cloudNodes.append((node: cluster, speed: 0.55 + Double(i % 4) * 0.32))
        }
    }

    private func buildSceneryPools() {
        // 1. Pooled architectural 3D buildings (with reusable body + pitched roof)
        let roofMat = SCNMaterial()
        roofMat.diffuse.contents = PlatformColor(red: 0.28, green: 0.20, blue: 0.18, alpha: 1)
        roofMat.roughness.contents = 0.85

        for _ in 0..<28 {
            let root = SCNNode()
            let box = SCNBox(width: 1, height: 1, length: 1, chamferRadius: 0.02)
            let body = SCNNode(geometry: box)
            root.addChildNode(body)

            let pyramid = SCNPyramid(width: 1, height: 1, length: 1)
            pyramid.materials = [roofMat]
            let roof = SCNNode(geometry: pyramid)
            root.addChildNode(roof)

            root.isHidden = true
            scene.rootNode.addChildNode(root)
            buildingPool.append(BuildingPoolItem(root: root, body: body, roof: roof))
        }

        // 2. Pooled shimmering lakes & waterfronts
        let shoreMat = SCNMaterial()
        shoreMat.diffuse.contents = PlatformColor(red: 0.64, green: 0.56, blue: 0.42, alpha: 0.92)
        shoreMat.roughness.contents = 0.95

        for _ in 0..<6 {
            let root = SCNNode()
            let shoreGeo = SCNCylinder(radius: 0.5, height: 0.06)
            shoreGeo.materials = [shoreMat]
            let shore = SCNNode(geometry: shoreGeo)
            shore.position = SCNVector3(SCNFloat(0), SCNFloat(-0.04), SCNFloat(0))
            root.addChildNode(shore)

            let surfGeo = SCNCylinder(radius: 0.5, height: 0.08)
            surfGeo.materials = [waterMaterial]
            let surf = SCNNode(geometry: surfGeo)
            surf.position = SCNVector3(SCNFloat(0), SCNFloat(0.02), SCNFloat(0))
            root.addChildNode(surf)

            root.isHidden = true
            scene.rootNode.addChildNode(root)
            waterPool.append(WaterPoolItem(root: root, surface: surf, shore: shore))
        }

        // 3. Pooled roadside landmarks (rocks, lighthouses, bridges, cheering spectators, park dogs)
        let poolSizes: [(OSMLandmarkFeature.Kind, Int)] = [
            (.rockOutcrop, 12),
            (.lighthouse, 2),
            (.bridgeArch, 3),
            (.spectatorGroup, 6),
            (.parkDog, 5)
        ]
        for (kind, count) in poolSizes {
            var items: [LandmarkPoolItem] = []
            for idx in 0..<count {
                let item = makeLandmarkNode(kind: kind, seed: idx)
                item.root.isHidden = true
                scene.rootNode.addChildNode(item.root)
                items.append(item)
            }
            landmarkPool[kind] = items
        }
    }

    private func makeLandmarkNode(kind: OSMLandmarkFeature.Kind, seed: Int) -> LandmarkPoolItem {
        let root = SCNNode()
        switch kind {
        case .rockOutcrop:
            // Clustered faceted striated boulders
            for i in 0..<3 {
                let r = CGFloat(1.1 + Double((seed + i) % 3) * 0.65)
                let h = CGFloat(1.4 + Double((seed + i * 2) % 3) * 0.95)
                let geo = SCNSphere(radius: r)
                geo.segmentCount = 10
                geo.materials = [rockMaterial]
                let n = SCNNode(geometry: geo)
                n.scale = SCNVector3(SCNFloat(1.2), SCNFloat(h / (r * 1.6)), SCNFloat(0.95))
                n.position = SCNVector3(SCNFloat(Double(i - 1) * 1.15), SCNFloat(r * 0.45), SCNFloat(Double(i % 2) * 0.7))
                root.addChildNode(n)
            }
            return LandmarkPoolItem(root: root, kind: kind, animatablePart: nil)

        case .lighthouse:
            let whiteMat = SCNMaterial()
            whiteMat.diffuse.contents = PlatformColor(white: 0.94, alpha: 1)
            let redMat = SCNMaterial()
            redMat.diffuse.contents = PlatformColor(red: 0.85, green: 0.18, blue: 0.16, alpha: 1)

            let tower = SCNCone(topRadius: 1.5, bottomRadius: 2.5, height: 15.0)
            tower.materials = [whiteMat]
            let tNode = SCNNode(geometry: tower)
            tNode.position = SCNVector3(SCNFloat(0), SCNFloat(7.5), SCNFloat(0))
            root.addChildNode(tNode)

            for bandY: Double in [4.5, 10.5] {
                let band = SCNCylinder(radius: bandY < 7 ? 2.25 : 1.82, height: 2.0)
                band.materials = [redMat]
                let bn = SCNNode(geometry: band)
                bn.position = SCNVector3(SCNFloat(0), SCNFloat(bandY), SCNFloat(0))
                root.addChildNode(bn)
            }

            let beaconPivot = SCNNode()
            beaconPivot.position = SCNVector3(SCNFloat(0), SCNFloat(15.8), SCNFloat(0))
            let lampMat = SCNMaterial()
            lampMat.diffuse.contents = PlatformColor(red: 1.0, green: 0.95, blue: 0.65, alpha: 1)
            lampMat.emission.contents = PlatformColor(red: 1.0, green: 0.90, blue: 0.45, alpha: 1)
            let glass = SCNCylinder(radius: 1.2, height: 1.8)
            glass.materials = [lampMat]
            beaconPivot.addChildNode(SCNNode(geometry: glass))
            root.addChildNode(beaconPivot)

            let cap = SCNCone(topRadius: 0.1, bottomRadius: 1.7, height: 2.2)
            cap.materials = [redMat]
            let cNode = SCNNode(geometry: cap)
            cNode.position = SCNVector3(SCNFloat(0), SCNFloat(17.8), SCNFloat(0))
            root.addChildNode(cNode)
            return LandmarkPoolItem(root: root, kind: kind, animatablePart: beaconPivot)

        case .bridgeArch:
            let steelMat = SCNMaterial()
            steelMat.diffuse.contents = PlatformColor(red: 0.34, green: 0.40, blue: 0.46, alpha: 1)
            steelMat.metalness.contents = 0.55
            for xPos: Double in [-4.9, 4.9] {
                let pier = SCNBox(width: 0.85, height: 6.5, length: 1.6, chamferRadius: 0.08)
                pier.materials = [rockMaterial]
                let pn = SCNNode(geometry: pier)
                pn.position = SCNVector3(SCNFloat(xPos), SCNFloat(3.25), SCNFloat(0))
                root.addChildNode(pn)
            }
            let span = SCNBox(width: 11.2, height: 0.95, length: 2.0, chamferRadius: 0.08)
            span.materials = [steelMat]
            let sn = SCNNode(geometry: span)
            sn.position = SCNVector3(SCNFloat(0), SCNFloat(6.5), SCNFloat(0))
            root.addChildNode(sn)
            return LandmarkPoolItem(root: root, kind: kind, animatablePart: nil)

        case .spectatorGroup:
            let jacketColors: [PlatformColor] = [
                PlatformColor(red: 0.92, green: 0.28, blue: 0.32, alpha: 1),
                PlatformColor(red: 0.18, green: 0.58, blue: 0.94, alpha: 1),
                PlatformColor(red: 0.98, green: 0.72, blue: 0.16, alpha: 1)
            ]
            var waveArm: SCNNode?
            for i in 0..<2 {
                let person = SCNNode()
                person.position = SCNVector3(SCNFloat(Double(i) * 0.85 - 0.4), SCNFloat(0), SCNFloat(0))
                let coatMat = SCNMaterial()
                coatMat.diffuse.contents = jacketColors[(seed + i) % jacketColors.count]
                let legs = SCNCylinder(radius: 0.14, height: 0.85)
                legs.firstMaterial?.diffuse.contents = PlatformColor(red: 0.14, green: 0.18, blue: 0.28, alpha: 1)
                let ln = SCNNode(geometry: legs)
                ln.position = SCNVector3(SCNFloat(0), SCNFloat(0.42), SCNFloat(0))
                person.addChildNode(ln)

                let body = SCNCapsule(capRadius: 0.18, height: 0.72)
                body.materials = [coatMat]
                let bn = SCNNode(geometry: body)
                bn.position = SCNVector3(SCNFloat(0), SCNFloat(1.12), SCNFloat(0))
                person.addChildNode(bn)

                let head = SCNSphere(radius: 0.13)
                head.firstMaterial?.diffuse.contents = PlatformColor(red: 0.86, green: 0.67, blue: 0.54, alpha: 1)
                let hn = SCNNode(geometry: head)
                hn.position = SCNVector3(SCNFloat(0), SCNFloat(1.62), SCNFloat(0))
                person.addChildNode(hn)

                if i == 0 {
                    let armPivot = SCNNode()
                    armPivot.position = SCNVector3(SCNFloat(0.22), SCNFloat(1.38), SCNFloat(0))
                    let arm = SCNCapsule(capRadius: 0.045, height: 0.48)
                    arm.materials = [coatMat]
                    let an = SCNNode(geometry: arm)
                    an.position = SCNVector3(SCNFloat(0.08), SCNFloat(0.20), SCNFloat(0))
                    armPivot.addChildNode(an)
                    person.addChildNode(armPivot)
                    waveArm = armPivot
                }
                root.addChildNode(person)
            }
            return LandmarkPoolItem(root: root, kind: kind, animatablePart: waveArm)

        case .parkDog:
            let furMat = SCNMaterial()
            furMat.diffuse.contents = (seed % 2 == 0)
                ? PlatformColor(red: 0.82, green: 0.62, blue: 0.34, alpha: 1) // golden retriever
                : PlatformColor(red: 0.38, green: 0.26, blue: 0.18, alpha: 1) // chocolate lab
            let body = SCNCapsule(capRadius: 0.15, height: 0.72)
            body.materials = [furMat]
            let bn = SCNNode(geometry: body)
            bn.eulerAngles = SCNVector3(SCNFloat(Double.pi / 2), SCNFloat(0), SCNFloat(0))
            bn.position = SCNVector3(SCNFloat(0), SCNFloat(0.42), SCNFloat(0))
            root.addChildNode(bn)

            let head = SCNSphere(radius: 0.13)
            head.materials = [furMat]
            let hn = SCNNode(geometry: head)
            hn.position = SCNVector3(SCNFloat(0), SCNFloat(0.56), SCNFloat(-0.36))
            root.addChildNode(hn)

            for lx: Double in [-0.09, 0.09] {
                for lz: Double in [-0.22, 0.22] {
                    let leg = SCNCylinder(radius: 0.042, height: 0.38)
                    leg.materials = [furMat]
                    let ln = SCNNode(geometry: leg)
                    ln.position = SCNVector3(SCNFloat(lx), SCNFloat(0.19), SCNFloat(lz))
                    root.addChildNode(ln)
                }
            }

            let tailPivot = SCNNode()
            tailPivot.position = SCNVector3(SCNFloat(0), SCNFloat(0.48), SCNFloat(0.32))
            let tail = SCNCapsule(capRadius: 0.032, height: 0.28)
            tail.materials = [furMat]
            let tn = SCNNode(geometry: tail)
            tn.position = SCNVector3(SCNFloat(0), SCNFloat(0.12), SCNFloat(0.08))
            tn.eulerAngles = SCNVector3(SCNFloat(0.55), SCNFloat(0), SCNFloat(0))
            tailPivot.addChildNode(tn)
            root.addChildNode(tailPivot)
            return LandmarkPoolItem(root: root, kind: kind, animatablePart: tailPivot)

        case .stoneWall:
            let wall = SCNBox(width: 0.8, height: 1.4, length: 8.0, chamferRadius: 0.08)
            wall.materials = [rockMaterial]
            let wn = SCNNode(geometry: wall)
            wn.position = SCNVector3(SCNFloat(0), SCNFloat(0.7), SCNFloat(0))
            root.addChildNode(wn)
            return LandmarkPoolItem(root: root, kind: kind, animatablePart: nil)
        }
    }

    private func buildVegetationAndGrass(for theme: VirtualWorldTheme) {
        // 64 lush multi-canopy trees spanning the full 360m corridor (+135m behind to -225m ahead)
        for i in 0..<64 {
            let side: Double = (i % 2 == 0) ? -1.0 : 1.0
            let lateral = side * (7.4 + Double((i * 13) % 24))
            let zOffset = Double(i) * 5.625
            let prop = makeDetailedTree(theme: theme, index: i)
            scene.rootNode.addChildNode(prop)
            vegetationProps.append((node: prop, lateralOffset: lateral, zAnchorOffset: zOffset))
        }

        // 52 roadside grass tufts & low shrubs along the road shoulders (+105m behind to -155m ahead)
        for i in 0..<52 {
            let side: Double = (i % 2 == 0) ? -1.0 : 1.0
            let lateral = side * (5.1 + Double((i * 7) % 10) * 0.45)
            let zOffset = Double(i) * 5.0
            let shrub = makeRoadsideShrub(theme: theme, index: i)
            scene.rootNode.addChildNode(shrub)
            grassTufts.append((node: shrub, lateralOffset: lateral, zAnchorOffset: zOffset))
        }
    }

    private func rebuildVegetationForTheme(_ theme: VirtualWorldTheme) {
        for item in vegetationProps { item.node.removeFromParentNode() }
        for item in grassTufts { item.node.removeFromParentNode() }
        vegetationProps.removeAll()
        grassTufts.removeAll()
        buildVegetationAndGrass(for: theme)
    }

    private func makeRoadsideShrub(theme: VirtualWorldTheme, index: Int) -> SCNNode {
        let root = SCNNode()
        let mat = foliageMaterials[index % max(1, foliageMaterials.count)]
        if theme == .desertCanyon {
            // Small desert rock or scrub bush
            let rock = SCNSphere(radius: CGFloat(0.32 + Double(index % 3) * 0.14))
            rock.segmentCount = 8
            rock.materials = [index % 2 == 0 ? rockMaterial : mat]
            let n = SCNNode(geometry: rock)
            n.scale = SCNVector3(SCNFloat(1.3), SCNFloat(0.65), SCNFloat(1.1))
            n.position = SCNVector3(SCNFloat(0), SCNFloat(0.18), SCNFloat(0))
            root.addChildNode(n)
        } else {
            for j in 0..<2 {
                let tuft = SCNSphere(radius: CGFloat(0.42 + Double((index + j) % 3) * 0.16))
                tuft.materials = [mat]
                let n = SCNNode(geometry: tuft)
                n.scale = SCNVector3(SCNFloat(1.2), SCNFloat(0.75), SCNFloat(1.1))
                n.position = SCNVector3(SCNFloat(Double(j) * 0.35 - 0.15), SCNFloat(0.28), SCNFloat(Double(j) * 0.25))
                root.addChildNode(n)
            }
        }
        return root
    }

    private func makeDetailedTree(theme: VirtualWorldTheme, index: Int) -> SCNNode {
        let root = SCNNode()
        // Soft ground shadow under each tree
        if let shadowImg = ProceduralWorldTextures.groundShadowBlob() {
            let sp = SCNPlane(width: 4.4, height: 4.4)
            let sm = SCNMaterial()
            sm.diffuse.contents = shadowImg
            sm.isDoubleSided = true
            sm.writesToDepthBuffer = false
            sp.materials = [sm]
            let sn = SCNNode(geometry: sp)
            sn.eulerAngles = SCNVector3(SCNFloat(-Double.pi / 2), SCNFloat(0), SCNFloat(0))
            sn.position = SCNVector3(SCNFloat(0), SCNFloat(0.28), SCNFloat(0))
            root.addChildNode(sn)
        }

        switch theme {
        case .desertCanyon:
            if index % 3 == 0 {
                let h = CGFloat(3.8 + Double(index % 4) * 1.6)
                let mesa = SCNCylinder(radius: CGFloat(1.9 + Double(index % 3) * 0.8), height: h)
                mesa.radialSegmentCount = 8
                mesa.materials = [rockMaterial]
                let n = SCNNode(geometry: mesa)
                n.position = SCNVector3(SCNFloat(0), SCNFloat(h / 2.0), SCNFloat(0))
                root.addChildNode(n)
            } else {
                let cactusMat = foliageMaterials[0]
                let stem = SCNCapsule(capRadius: 0.26, height: 3.6)
                stem.materials = [cactusMat]
                let n = SCNNode(geometry: stem)
                n.position = SCNVector3(SCNFloat(0), SCNFloat(1.8), SCNFloat(0))
                root.addChildNode(n)
                let arm = SCNCapsule(capRadius: 0.17, height: 1.35)
                arm.materials = [cactusMat]
                let a = SCNNode(geometry: arm)
                a.position = SCNVector3(SCNFloat(0.45), SCNFloat(2.1), SCNFloat(0))
                a.eulerAngles = SCNVector3(SCNFloat(0), SCNFloat(0), SCNFloat(-0.45))
                root.addChildNode(a)
            }

        case .alpineCol:
            let trunk = SCNCylinder(radius: 0.26, height: 2.2)
            trunk.materials = [barkMaterial]
            let tNode = SCNNode(geometry: trunk)
            tNode.position = SCNVector3(SCNFloat(0), SCNFloat(1.1), SCNFloat(0))
            root.addChildNode(tNode)

            let pineMat = foliageMaterials[1]
            let tiers: [(y: Double, r: CGFloat, h: CGFloat)] = [
                (3.0, 2.2, 3.2),
                (5.0, 1.7, 2.8),
                (6.8, 1.1, 2.3)
            ]
            for tier in tiers {
                let cone = SCNCone(topRadius: 0.12, bottomRadius: tier.r, height: tier.h)
                cone.radialSegmentCount = 9
                cone.materials = [pineMat]
                let n = SCNNode(geometry: cone)
                n.position = SCNVector3(SCNFloat(0), SCNFloat(tier.y), SCNFloat(0))
                root.addChildNode(n)
            }

        case .coastalIsland, .sunsetVelodrome:
            let trunk = SCNCylinder(radius: 0.26, height: 2.7)
            trunk.materials = [barkMaterial]
            let tNode = SCNNode(geometry: trunk)
            tNode.position = SCNVector3(SCNFloat(0), SCNFloat(1.35), SCNFloat(0))
            root.addChildNode(tNode)

            if index % 4 == 3 {
                // Tall tapered cypress / pine
                let pineMat = foliageMaterials[1]
                for tier in 0..<3 {
                    let cone = SCNCone(topRadius: 0.1, bottomRadius: CGFloat(1.65 - Double(tier) * 0.40), height: 2.6)
                    cone.materials = [pineMat]
                    let n = SCNNode(geometry: cone)
                    n.position = SCNVector3(SCNFloat(0), SCNFloat(3.1 + Double(tier) * 1.45), SCNFloat(0))
                    root.addChildNode(n)
                }
            } else {
                // Multi-canopy broadleaf oak / park maple / birch
                let leafMat = foliageMaterials[(index % 6 == 5) ? 3 : (index % 3)]
                let puffs: [(x: Double, y: Double, z: Double, r: CGFloat)] = [
                    (0.0, 3.9, 0.0, 1.65),
                    (-0.95, 3.3, 0.45, 1.25),
                    (0.95, 3.4, -0.40, 1.30),
                    (0.15, 4.7, -0.20, 1.15)
                ]
                for p in puffs {
                    let sphere = SCNSphere(radius: p.r)
                    sphere.materials = [leafMat]
                    let n = SCNNode(geometry: sphere)
                    n.position = SCNVector3(SCNFloat(p.x), SCNFloat(p.y), SCNFloat(p.z))
                    root.addChildNode(n)
                }
            }
        }
        return root
    }

    private func buildIntervalGate() -> SCNNode {
        let root = SCNNode()
        let glowColor = PlatformColor(red: 0.12, green: 0.80, blue: 1.0, alpha: 0.92)
        gateMaterial.diffuse.contents = glowColor
        gateMaterial.emission.contents = glowColor

        gateCurtainMaterial.diffuse.contents = glowColor.withAlphaComponent(0.16)
        gateCurtainMaterial.emission.contents = glowColor.withAlphaComponent(0.22)
        gateCurtainMaterial.isDoubleSided = true

        for xPos: Double in [-4.3, 4.3] {
            let pillar = SCNBox(width: 0.40, height: 5.4, length: 0.40, chamferRadius: 0.08)
            pillar.materials = [gateMaterial]
            let n = SCNNode(geometry: pillar)
            n.position = SCNVector3(SCNFloat(xPos), SCNFloat(2.7), SCNFloat(0))
            root.addChildNode(n)
        }
        let bar = SCNBox(width: 9.1, height: 0.58, length: 0.44, chamferRadius: 0.10)
        bar.materials = [gateMaterial]
        let bNode = SCNNode(geometry: bar)
        bNode.position = SCNVector3(SCNFloat(0), SCNFloat(5.4), SCNFloat(0))
        root.addChildNode(bNode)

        let curtain = SCNPlane(width: 8.2, height: 5.0)
        curtain.materials = [gateCurtainMaterial]
        let cNode = SCNNode(geometry: curtain)
        cNode.position = SCNVector3(SCNFloat(0), SCNFloat(2.6), SCNFloat(0))
        root.addChildNode(cNode)
        return root
    }

    private func applyAtmosphere(theme: VirtualWorldTheme, lighting: VirtualLightingMode, zoneHex: String) {
        currentTheme = theme
        currentLighting = lighting

        skyDomeMaterial.diffuse.contents = ProceduralWorldTextures.skyGradient(theme: theme, lighting: lighting)

        let fogColor: PlatformColor
        switch lighting {
        case .daylight:
            switch theme {
            case .coastalIsland: fogColor = PlatformColor(red: 0.68, green: 0.82, blue: 0.94, alpha: 1)
            case .alpineCol:     fogColor = PlatformColor(red: 0.64, green: 0.76, blue: 0.88, alpha: 1)
            case .desertCanyon:  fogColor = PlatformColor(red: 0.90, green: 0.64, blue: 0.44, alpha: 1)
            case .sunsetVelodrome: fogColor = PlatformColor(red: 0.76, green: 0.50, blue: 0.42, alpha: 1)
            }
            sunNode.light?.intensity = 1480
            sunNode.light?.color = PlatformColor(red: 1.0, green: 0.96, blue: 0.88, alpha: 1)
            sunNode.eulerAngles = SCNVector3(SCNFloat(-0.68), SCNFloat(0.48), SCNFloat(0))
            ambientNode.light?.intensity = 560
            ambientNode.light?.color = PlatformColor(red: 0.78, green: 0.88, blue: 1.0, alpha: 1)
            cloudMaterial.diffuse.contents = PlatformColor(white: 1.0, alpha: 0.86)
            sunDiscMaterial.diffuse.contents = PlatformColor(red: 1.0, green: 0.97, blue: 0.86, alpha: 1)
            sunDiscNode.position = SCNVector3(SCNFloat(145), SCNFloat(155), SCNFloat(-360))
            edgeLineMaterial.emission.contents = PlatformColor.black

        case .goldenHour:
            fogColor = PlatformColor(red: 0.88, green: 0.54, blue: 0.34, alpha: 1)
            sunNode.light?.intensity = 1320
            sunNode.light?.color = PlatformColor(red: 1.0, green: 0.66, blue: 0.34, alpha: 1)
            sunNode.eulerAngles = SCNVector3(SCNFloat(-0.24), SCNFloat(0.72), SCNFloat(0))
            ambientNode.light?.intensity = 450
            ambientNode.light?.color = PlatformColor(red: 0.96, green: 0.64, blue: 0.48, alpha: 1)
            cloudMaterial.diffuse.contents = PlatformColor(red: 1.0, green: 0.78, blue: 0.56, alpha: 0.84)
            sunDiscMaterial.diffuse.contents = PlatformColor(red: 1.0, green: 0.74, blue: 0.34, alpha: 1)
            sunDiscNode.position = SCNVector3(SCNFloat(95), SCNFloat(52), SCNFloat(-370))
            edgeLineMaterial.emission.contents = PlatformColor.black
            lampBulbMaterial.diffuse.contents = PlatformColor(red: 1.0, green: 0.86, blue: 0.56, alpha: 1)
            lampBulbMaterial.emission.contents = PlatformColor(red: 1.0, green: 0.78, blue: 0.42, alpha: 1)

        case .eveningLights:
            fogColor = PlatformColor(red: 0.08, green: 0.12, blue: 0.24, alpha: 1)
            sunNode.light?.intensity = 460
            sunNode.light?.color = PlatformColor(red: 0.58, green: 0.72, blue: 1.0, alpha: 1)
            sunNode.eulerAngles = SCNVector3(SCNFloat(-0.55), SCNFloat(0.35), SCNFloat(0))
            ambientNode.light?.intensity = 310
            ambientNode.light?.color = PlatformColor(red: 0.26, green: 0.34, blue: 0.60, alpha: 1)
            cloudMaterial.diffuse.contents = PlatformColor(red: 0.32, green: 0.38, blue: 0.55, alpha: 0.62)
            sunDiscMaterial.diffuse.contents = PlatformColor(red: 0.86, green: 0.92, blue: 1.0, alpha: 1)
            sunDiscNode.position = SCNVector3(SCNFloat(-115), SCNFloat(135), SCNFloat(-360))
            edgeLineMaterial.emission.contents = PlatformColor(white: 0.28, alpha: 1)
            lampBulbMaterial.diffuse.contents = PlatformColor(red: 1.0, green: 0.88, blue: 0.58, alpha: 1)
            lampBulbMaterial.emission.contents = PlatformColor(red: 1.0, green: 0.80, blue: 0.42, alpha: 1)

        case .powerGlow:
            fogColor = PlatformColor(red: 0.08, green: 0.07, blue: 0.20, alpha: 1)
            sunNode.light?.intensity = 560
            sunNode.light?.color = PlatformColor(red: 0.68, green: 0.80, blue: 1.0, alpha: 1)
            ambientNode.light?.intensity = 330
            ambientNode.light?.color = PlatformColor(red: 0.28, green: 0.30, blue: 0.58, alpha: 1)
            cloudMaterial.diffuse.contents = PlatformColor(red: 0.40, green: 0.36, blue: 0.66, alpha: 0.62)
            sunDiscMaterial.diffuse.contents = PlatformColor(red: 0.80, green: 0.88, blue: 1.0, alpha: 1)
            sunDiscNode.position = SCNVector3(SCNFloat(-95), SCNFloat(125), SCNFloat(-360))
            let zCol = colorFromHex(zoneHex)
            edgeLineMaterial.emission.contents = zCol
            lampBulbMaterial.diffuse.contents = zCol
            lampBulbMaterial.emission.contents = zCol
        }

        scene.background.contents = fogColor
        scene.fogColor = fogColor
        scene.fogStartDistance = 135
        scene.fogEndDistance = 360
    }

    private func colorFromHex(_ hex: String) -> PlatformColor {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var rgb: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&rgb)
        let r = CGFloat((rgb >> 16) & 0xFF) / 255.0
        let g = CGFloat((rgb >> 8) & 0xFF) / 255.0
        let b = CGFloat(rgb & 0xFF) / 255.0
        return PlatformColor(red: r, green: g, blue: b, alpha: 1.0)
    }
}
