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
/// Features:
/// - True 60 FPS distance, cadence, and grade interpolation,
/// - 44 linked 3D road segments dynamically contoured to upcoming hills, descents, and bends,
/// - Broadcast camera director (Moto, Auto TV, Helicopter, Low Wheel, Front 3/4, Roadside Fly-By, Stationary Orbit),
/// - Distance-matched glowing 3D interval gates appearing 15s before interval transitions,
/// - Dynamic rider posture (out-of-the-saddle climbing/sprinting, aero descent tuck, idle rest),
/// - Toggleable AI pacer & companion cyclists + oncoming rider with real road physics,
/// - Time-of-day lighting (Daylight, Sunset, Evening Streetlights, and Power-Reactive Glow).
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

                    // Rider position dot at left edge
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
    let isRiding: Bool

    func makeCoordinator() -> VirtualWorldCoordinator { VirtualWorldCoordinator() }

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        context.coordinator.configure(view: view, theme: theme, route: route, lighting: lightingMode)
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
    let isRiding: Bool

    func makeCoordinator() -> VirtualWorldCoordinator { VirtualWorldCoordinator() }

    func makeNSView(context: Context) -> SCNView {
        let view = SCNView()
        context.coordinator.configure(view: view, theme: theme, route: route, lighting: lightingMode)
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
            isRiding: isRiding
        )
    }
}
#endif

/// 60 FPS `SCNSceneRendererDelegate` coordinator rendering contoured 3D elevation segments,
/// curves, climb chevrons, streetlights, distant mountain ridges, biome vegetation,
/// broadcast cameras, distance-matched interval gates, AI pacer cyclists, and a dynamic pedaling rider.
private final class VirtualWorldCoordinator: NSObject, SCNSceneRendererDelegate {
    private let scene = SCNScene()
    private let cameraNode = SCNNode()
    private let sunNode = SCNNode()
    private let ambientNode = SCNNode()
    private let bikeRoot = SCNNode()
    private let riderUpperBody = SCNNode()
    private let frontWheelNode = SCNNode()
    private let rearWheelNode = SCNNode()
    private let leftThighPivot = SCNNode()
    private let rightThighPivot = SCNNode()
    private let leftCalfPivot = SCNNode()
    private let rightCalfPivot = SCNNode()
    private let tailLightMaterial = SCNMaterial()
    private let edgeLineMaterial = SCNMaterial()
    private let lampBulbMaterial = SCNMaterial()

    private struct RoadSegmentNodes {
        let root: SCNNode
        let deck: SCNNode
        let dash: SCNNode
        let chevronLeft: SCNNode
        let chevronRight: SCNNode
        let leftBank: SCNNode
        let rightBank: SCNNode
        let leftPost: SCNNode
        let rightPost: SCNNode
        let streetLamp: SCNNode
    }

    private final class PacerBot {
        let root: SCNNode
        let frontWheel: SCNNode
        let rearWheel: SCNNode
        let leftLeg: SCNNode
        let rightLeg: SCNNode
        let upperBody: SCNNode
        let ftpFraction: Double
        let isOncoming: Bool
        var distanceMeters: Double
        var lateralOffset: Double
        var speedMPS: Double
        var wheelAngle: Double = 0
        var crankAngle: Double

        init(
            root: SCNNode,
            frontWheel: SCNNode,
            rearWheel: SCNNode,
            leftLeg: SCNNode,
            rightLeg: SCNNode,
            upperBody: SCNNode,
            ftpFraction: Double,
            isOncoming: Bool,
            distanceMeters: Double,
            lateralOffset: Double,
            initialPhase: Double
        ) {
            self.root = root
            self.frontWheel = frontWheel
            self.rearWheel = rearWheel
            self.leftLeg = leftLeg
            self.rightLeg = rightLeg
            self.upperBody = upperBody
            self.ftpFraction = ftpFraction
            self.isOncoming = isOncoming
            self.distanceMeters = distanceMeters
            self.lateralOffset = lateralOffset
            self.speedMPS = 8.5
            self.crankAngle = initialPhase
        }
    }

    private var segments: [RoadSegmentNodes] = []
    private var sceneryProps: [(node: SCNNode, lateralOffset: Double, zAnchorOffset: Double)] = []
    private var mountainNodes: [SCNNode] = []
    private var cloudNodes: [SCNNode] = []
    private var pacerBots: [PacerBot] = []
    private var gateNode: SCNNode?
    private var gateMaterial = SCNMaterial()
    private var gateCurtainMaterial = SCNMaterial()
    private var currentTheme: VirtualWorldTheme?
    private var currentLighting: VirtualLightingMode?

    // Thread-safe telemetry snapshot updated from SwiftUI, consumed at 60 FPS by SceneKit render thread
    private let lock = NSLock()
    private var activeRoute: RouteCourse = RouteCourse.builtInCourses[0]
    private var targetSpeedMPS: Double = 0
    private var targetCadenceRPM: Double = 0
    private var targetGradePercent: Double = 0
    private var targetDistanceMeters: Double = 0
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

    // Continuous 60 FPS interpolated state
    private var lastFrameTime: TimeInterval?
    private var visualDistance: Double = 0
    private var smoothedSpeed: Double = 0
    private var smoothedGrade: Double = 0
    private var smoothedCadence: Double = 0
    private var smoothedPowerRatio: Double = 0.65
    private var standFactor: Double = 0
    private var aeroFactor: Double = 0
    private var crankAngle: Double = 0
    private var wheelAngle: Double = 0
    private var orbitPhase: Double = 0
    private var roadsideZOffset: Double = -26.0
    private var broadcastShotIndex: Int = 0
    private var broadcastShotElapsed: Double = 0
    private var pacersSeeded: Bool = false
    private var roadSegmentLength: Double = 6.0
    private let segmentCount: Int = 44

    #if os(iOS)
    private typealias PlatformColor = UIColor
    #else
    private typealias PlatformColor = NSColor
    #endif

    func configure(view: SCNView, theme: VirtualWorldTheme, route: RouteCourse, lighting: VirtualLightingMode) {
        activeRoute = route
        pendingTheme = theme
        pendingLightingMode = lighting
        view.scene = scene
        view.delegate = self
        view.antialiasingMode = .multisampling4X
        view.allowsCameraControl = false
        view.isPlaying = true
        view.preferredFramesPerSecond = 60

        cameraNode.camera = SCNCamera()
        cameraNode.camera?.zNear = 0.2
        cameraNode.camera?.zFar = 580
        cameraNode.camera?.fieldOfView = 58
        cameraNode.position = SCNVector3(SCNFloat(0), SCNFloat(1.55), SCNFloat(3.8))
        cameraNode.eulerAngles = SCNVector3(SCNFloat(-0.24), SCNFloat(0), SCNFloat(0))
        scene.rootNode.addChildNode(cameraNode)

        sunNode.light = SCNLight()
        sunNode.light?.type = .directional
        sunNode.light?.intensity = 1350
        sunNode.light?.color = PlatformColor(red: 1.0, green: 0.96, blue: 0.88, alpha: 1)
        sunNode.eulerAngles = SCNVector3(SCNFloat(-0.68), SCNFloat(0.48), SCNFloat(0))
        scene.rootNode.addChildNode(sunNode)

        ambientNode.light = SCNLight()
        ambientNode.light?.type = .ambient
        ambientNode.light?.intensity = 520
        ambientNode.light?.color = PlatformColor(red: 0.72, green: 0.84, blue: 1.0, alpha: 1)
        scene.rootNode.addChildNode(ambientNode)

        buildRoadRibbon()
        buildMountainSkyline()
        buildClouds()
        buildSceneryProps(for: theme)

        let gate = buildIntervalGate()
        gate.isHidden = true
        scene.rootNode.addChildNode(gate)
        gateNode = gate

        buildArticulatedCyclist()
        bikeRoot.position = SCNVector3(SCNFloat(0), SCNFloat(0.08), SCNFloat(-3.8))
        scene.rootNode.addChildNode(bikeRoot)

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
        isRiding: Bool
    ) {
        lock.lock()
        activeRoute = route
        pendingTheme = theme
        targetSpeedMPS = speedMPS
        targetCadenceRPM = cadenceRPM
        targetGradePercent = gradePercent
        targetDistanceMeters = distanceMeters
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
        let theme = pendingTheme
        let tSpeed = targetIsRiding ? targetSpeedMPS : 0.0
        let tCadence = targetIsRiding ? targetCadenceRPM : 0.0
        let tGrade = targetGradePercent
        let tDist = targetDistanceMeters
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

        if currentTheme != theme {
            rebuildSceneryForTheme(theme)
        }
        if currentTheme != theme || currentLighting != lightMode {
            applyAtmosphere(theme: theme, lighting: lightMode, zoneHex: zoneHex)
        }

        // Smooth velocity, cadence, power ratio, and grade at 60 FPS
        let alpha = min(1.0, dt * 6.0)
        smoothedSpeed += (tSpeed - smoothedSpeed) * alpha
        smoothedCadence += (tCadence - smoothedCadence) * alpha
        smoothedGrade += (tGrade - smoothedGrade) * min(1.0, dt * 3.5)
        let powerRatio = Double(tPower) / Double(max(60, tFTP))
        smoothedPowerRatio += (powerRatio - smoothedPowerRatio) * min(1.0, dt * 4.0)

        // Advance visualDistance smoothly every frame & softly phase-lock to authoritative 1 Hz distance
        if riding {
            visualDistance += smoothedSpeed * dt
            let drift = tDist - visualDistance
            if abs(drift) > 40.0 {
                visualDistance = tDist
            } else {
                visualDistance += drift * min(1.0, dt * 1.8)
            }
        } else {
            visualDistance = tDist
        }

        // Dynamic Power-Reactive Glow mode updates emissive road edges & lamps in real time
        if lightMode == .powerGlow {
            let zCol = colorFromHex(zoneHex)
            let pulse = 0.65 + 0.35 * sin(crankAngle * 1.5)
            let reactive = zCol.withAlphaComponent(CGFloat(max(0.45, min(1.0, pulse))))
            edgeLineMaterial.emission.contents = reactive
            lampBulbMaterial.diffuse.contents = zCol
            lampBulbMaterial.emission.contents = reactive
        }

        // Update animated bike wheels, dynamic standing/aero rider posture, and pedaling legs
        animateCyclist(
            dt: dt,
            speed: smoothedSpeed,
            cadence: smoothedCadence,
            grade: smoothedGrade,
            powerRatio: smoothedPowerRatio,
            riding: riding,
            zoneHex: zoneHex
        )

        // Contour road segments, trees, interval gate, AI pacers, and broadcast camera
        updateContouredWorld(
            route: route,
            baseDistance: visualDistance,
            dt: dt,
            riding: riding,
            ftpWatts: tFTP,
            showGate: showGate,
            upcomingGate: upcomingGate,
            gateStamp: gateStamp,
            zoneHex: zoneHex,
            cameraMode: camMode,
            lightingMode: lightMode,
            showPacers: showPacers
        )

        // Gentle sky cloud drift
        for (idx, cloud) in cloudNodes.enumerated() {
            var x = Double(cloud.position.x) + dt * (0.8 + Double(idx % 3) * 0.35)
            if x > 140 { x = -140 }
            cloud.position.x = SCNFloat(x)
        }
    }

    private func updateContouredWorld(
        route: RouteCourse,
        baseDistance: Double,
        dt: Double,
        riding: Bool,
        ftpWatts: Int,
        showGate: Bool,
        upcomingGate: UpcomingIntervalGate?,
        gateStamp: TimeInterval,
        zoneHex: String,
        cameraMode: VirtualCameraMode,
        lightingMode: VirtualLightingMode,
        showPacers: Bool
    ) {
        let riderPoint = route.point(atDistance: baseDistance)
        let baseElev = riderPoint.elevationMeters
        let baseHeading = riderPoint.headingDegrees

        let elevExaggeration = 3.0
        let subOffset = baseDistance.truncatingRemainder(dividingBy: roadSegmentLength)
        let baseSegmentIndex = Int(floor(baseDistance / roadSegmentLength))

        var lateralX = 0.0
        var spinePoints: [(z: Double, x: Double, y: Double, pitch: Double, yaw: Double)] = []
        spinePoints.reserveCapacity(segmentCount)

        let showStreetLamps = (lightingMode == .eveningLights || lightingMode == .goldenHour || lightingMode == .powerGlow)

        for i in 0..<segmentCount {
            let distAlong = baseDistance + Double(i) * roadSegmentLength - subOffset
            let pt = route.point(atDistance: max(0, distAlong))
            let nextPt = route.point(atDistance: max(0, distAlong + roadSegmentLength))

            var dHeading = pt.headingDegrees - baseHeading
            while dHeading > 180 { dHeading -= 360 }
            while dHeading < -180 { dHeading += 360 }
            let curveRad = max(-0.55, min(0.55, dHeading * .pi / 180.0 * 0.45))

            let z = 2.0 - Double(i) * roadSegmentLength + subOffset
            let y = (pt.elevationMeters - baseElev) * elevExaggeration
            if i > 0 {
                lateralX += sin(curveRad) * roadSegmentLength * 0.72
            } else {
                lateralX = 0
            }

            let nextY = (nextPt.elevationMeters - baseElev) * elevExaggeration
            let segPitch = atan2(nextY - y, roadSegmentLength)
            let segYaw = -curveRad * 0.65

            let seg = segments[i]
            seg.root.position = SCNVector3(SCNFloat(lateralX), SCNFloat(y), SCNFloat(z))
            seg.root.eulerAngles = SCNVector3(SCNFloat(segPitch), SCNFloat(segYaw), SCNFloat(0))

            let worldIdx = baseSegmentIndex + i
            seg.dash.isHidden = (worldIdx % 2 != 0)

            let segGrade = pt.gradePercent
            let showChevron = (segGrade >= 2.2) && (worldIdx % 2 == 0)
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

            let showPost = (worldIdx % 3 == 0)
            seg.leftPost.isHidden = !showPost
            seg.rightPost.isHidden = !showPost
            seg.streetLamp.isHidden = !(showStreetLamps && (worldIdx % 6 == 0))

            spinePoints.append((z: z, x: lateralX, y: y, pitch: segPitch, yaw: segYaw))
        }

        // Helper to interpolate continuous road spine (x, y, pitch, yaw) at any forward distance
        let maxSpineIdx = max(0, spinePoints.count - 1)
        func sampleRoadPose(aheadDist: Double) -> (x: Double, y: Double, z: Double, pitch: Double, yaw: Double) {
            let clampedAhead = max(-4.0, min(Double(segmentCount - 2) * roadSegmentLength, aheadDist))
            let pt = route.point(atDistance: max(0.0, baseDistance + clampedAhead))
            let exactY = (pt.elevationMeters - baseElev) * elevExaggeration
            let exactIdx = max(0.0, min(Double(maxSpineIdx), (clampedAhead + subOffset) / roadSegmentLength))
            let i0 = Int(floor(exactIdx))
            let i1 = min(maxSpineIdx, i0 + 1)
            let frac = exactIdx - Double(i0)
            let x = spinePoints[i0].x + (spinePoints[i1].x - spinePoints[i0].x) * frac
            let pitch = spinePoints[i0].pitch + (spinePoints[i1].pitch - spinePoints[i0].pitch) * frac
            let yaw = spinePoints[i0].yaw + (spinePoints[i1].yaw - spinePoints[i0].yaw) * frac
            let z = 2.0 - clampedAhead
            return (x, exactY, z, pitch, yaw)
        }

        // Anchor bike height continuously to exact road elevation at bikeZ = -3.8 (5.8m ahead of z=+2.0)
        let bikePose = sampleRoadPose(aheadDist: 5.8)
        let bikeY = bikePose.y
        bikeRoot.position = SCNVector3(SCNFloat(bikePose.x), SCNFloat(bikeY + 0.06), SCNFloat(-3.8))

        // Update Broadcast Camera System
        let riderPitch = atan(max(-0.18, min(0.32, smoothedGrade / 100.0 * elevExaggeration)))
        updateBroadcastCamera(
            mode: cameraMode,
            riding: riding,
            dt: dt,
            bikeX: bikePose.x,
            bikeY: bikeY,
            riderPitch: riderPitch
        )

        // Position roadside scenery continuously onto exact route terrain height (never floating or bouncing)
        let propLoopLen = 240.0
        for item in sceneryProps {
            var relDist = (item.zAnchorOffset - baseDistance).truncatingRemainder(dividingBy: propLoopLen)
            if relDist < 0 { relDist += propLoopLen }
            let wrappedZ = 8.0 - relDist
            let aheadDist = max(0.0, 2.0 - wrappedZ)
            let pose = sampleRoadPose(aheadDist: aheadDist)
            item.node.position = SCNVector3(
                SCNFloat(pose.x + item.lateralOffset),
                SCNFloat(pose.y - 0.26),
                SCNFloat(wrappedZ)
            )
        }

        // Update AI Pacer & Companion Cyclists
        updatePacerBots(
            route: route,
            baseDistance: baseDistance,
            dt: dt,
            riding: riding,
            ftpWatts: ftpWatts,
            showPacers: showPacers,
            sampleRoadPose: sampleRoadPose
        )

        // Distant mountain skyline
        for (idx, m) in mountainNodes.enumerated() {
            let baseY = 22.0 + Double(idx % 3) * 8.0 + (riderPitch * 32.0)
            m.position.y = SCNFloat(baseY)
        }

        // Update Distance-Matched 3D Glowing Interval Gate (appears 15s before interval transition!)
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
            } else if showGate && upcomingGate == nil {
                // Keep gate hidden between transitions (only appears in the 15s lead window!)
                gateNode.isHidden = true
            } else {
                gateNode.isHidden = true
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
        // Stationary slow-orbit shot when paused/pre-ride in Auto TV mode (prevents static frozen feel)
        if !riding && mode == .autoBroadcast {
            orbitPhase += dt * 0.24
            let angle = 0.42 + sin(orbitPhase) * 0.45
            let radius = 6.4
            let cx = bikeX + sin(angle) * radius
            let cz = -3.8 + cos(angle) * radius
            let cy = bikeY + 1.65
            cameraNode.position = SCNVector3(SCNFloat(cx), SCNFloat(cy), SCNFloat(cz))
            cameraNode.look(at: SCNVector3(SCNFloat(bikeX), SCNFloat(bikeY + 0.85), SCNFloat(-4.2)))
            return
        }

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

        switch effectiveMode {
        case .motoChase, .autoBroadcast:
            let camHeight = bikeY + 1.55 - riderPitch * 0.45
            let camPitch = -0.24 + riderPitch * 0.18
            cameraNode.position = SCNVector3(SCNFloat(bikeX), SCNFloat(camHeight), SCNFloat(3.8))
            cameraNode.eulerAngles = SCNVector3(SCNFloat(camPitch), SCNFloat(0), SCNFloat(0))

        case .helicopter:
            let camPos = SCNVector3(SCNFloat(bikeX + 6.5), SCNFloat(bikeY + 9.2), SCNFloat(7.5))
            cameraNode.position = camPos
            cameraNode.look(at: SCNVector3(SCNFloat(bikeX), SCNFloat(bikeY + 1.0), SCNFloat(-14.0)))

        case .lowWheel:
            let camPos = SCNVector3(SCNFloat(bikeX - 1.55), SCNFloat(bikeY + 0.62), SCNFloat(-1.1))
            cameraNode.position = camPos
            cameraNode.look(at: SCNVector3(SCNFloat(bikeX + 0.15), SCNFloat(bikeY + 0.95), SCNFloat(-8.5)))

        case .frontQuarter:
            let camPos = SCNVector3(SCNFloat(bikeX + 2.3), SCNFloat(bikeY + 1.45), SCNFloat(-8.2))
            cameraNode.position = camPos
            cameraNode.look(at: SCNVector3(SCNFloat(bikeX), SCNFloat(bikeY + 0.92), SCNFloat(-3.8)))

        case .roadside:
            if riding {
                roadsideZOffset += max(4.0, smoothedSpeed) * dt
                if roadsideZOffset > 7.5 {
                    roadsideZOffset = -32.0
                }
            } else {
                roadsideZOffset = -10.0
            }
            let camPos = SCNVector3(SCNFloat(bikeX + 4.4), SCNFloat(bikeY + 1.35), SCNFloat(roadsideZOffset))
            cameraNode.position = camPos
            cameraNode.look(at: SCNVector3(SCNFloat(bikeX), SCNFloat(bikeY + 0.95), SCNFloat(-3.8)))
        }
    }

    // MARK: - AI Pacer & Companion Cyclists

    private func buildPacerBots() {
        let specs: [(jersey: PlatformColor, frame: PlatformColor, ftpFrac: Double, oncoming: Bool, offsetDist: Double, laneX: Double)] = [
            // Endurance Pacer (emerald)
            (PlatformColor(red: 0.12, green: 0.78, blue: 0.46, alpha: 1), PlatformColor(white: 0.92, alpha: 1), 0.72, false, 14.0, 1.35),
            // Tempo Pacer (amber)
            (PlatformColor(red: 1.0, green: 0.62, blue: 0.12, alpha: 1), PlatformColor(red: 0.14, green: 0.18, blue: 0.28, alpha: 1), 0.86, false, -8.0, -1.35),
            // Threshold Attacker (magenta/crimson)
            (PlatformColor(red: 0.92, green: 0.22, blue: 0.52, alpha: 1), PlatformColor(red: 0.96, green: 0.84, blue: 0.22, alpha: 1), 1.02, false, 28.0, 0.95),
            // Oncoming cyclist in left lane (sky blue)
            (PlatformColor(red: 0.16, green: 0.68, blue: 0.98, alpha: 1), PlatformColor(white: 0.85, alpha: 1), 0.80, true, 95.0, -2.15)
        ]

        for (idx, spec) in specs.enumerated() {
            let bot = makePacerBot(
                jerseyColor: spec.jersey,
                frameColor: spec.frame,
                ftpFraction: spec.ftpFrac,
                isOncoming: spec.oncoming,
                initialDistance: spec.offsetDist,
                lateralOffset: spec.laneX,
                initialPhase: Double(idx) * 1.4
            )
            scene.rootNode.addChildNode(bot.root)
            pacerBots.append(bot)
        }
    }

    private func makePacerBot(
        jerseyColor: PlatformColor,
        frameColor: PlatformColor,
        ftpFraction: Double,
        isOncoming: Bool,
        initialDistance: Double,
        lateralOffset: Double,
        initialPhase: Double
    ) -> PacerBot {
        let root = SCNNode()
        let tireMat = SCNMaterial()
        tireMat.diffuse.contents = PlatformColor(white: 0.12, alpha: 1)
        let frameMat = SCNMaterial()
        frameMat.diffuse.contents = frameColor
        let jerseyMat = SCNMaterial()
        jerseyMat.diffuse.contents = jerseyColor
        let bibMat = SCNMaterial()
        bibMat.diffuse.contents = PlatformColor(red: 0.10, green: 0.13, blue: 0.20, alpha: 1)

        func makeWheel() -> SCNNode {
            let w = SCNNode()
            let rim = SCNTorus(ringRadius: 0.33, pipeRadius: 0.038)
            rim.materials = [tireMat]
            let rn = SCNNode(geometry: rim)
            rn.eulerAngles = SCNVector3(SCNFloat(0), SCNFloat(0), SCNFloat(Float.pi / 2))
            w.addChildNode(rn)
            return w
        }

        let rearWheel = makeWheel()
        rearWheel.position = SCNVector3(SCNFloat(0), SCNFloat(0.34), SCNFloat(0.54))
        root.addChildNode(rearWheel)

        let frontWheel = makeWheel()
        frontWheel.position = SCNVector3(SCNFloat(0), SCNFloat(0.34), SCNFloat(-0.54))
        root.addChildNode(frontWheel)

        let frameBar = SCNCylinder(radius: 0.024, height: 0.86)
        frameBar.materials = [frameMat]
        let fn = SCNNode(geometry: frameBar)
        fn.eulerAngles = SCNVector3(SCNFloat(Float.pi / 2), SCNFloat(0), SCNFloat(0))
        fn.position = SCNVector3(SCNFloat(0), SCNFloat(0.74), SCNFloat(0))
        root.addChildNode(fn)

        let upperBody = SCNNode()
        upperBody.position = SCNVector3(SCNFloat(0), SCNFloat(0.92), SCNFloat(0.22))
        upperBody.eulerAngles = SCNVector3(SCNFloat(-0.52), SCNFloat(0), SCNFloat(0))
        root.addChildNode(upperBody)

        let torso = SCNCapsule(capRadius: 0.18, height: 0.70)
        torso.materials = [jerseyMat]
        let tn = SCNNode(geometry: torso)
        tn.position = SCNVector3(SCNFloat(0), SCNFloat(0.32), SCNFloat(0))
        upperBody.addChildNode(tn)

        let helmet = SCNSphere(radius: 0.14)
        helmet.firstMaterial?.diffuse.contents = PlatformColor.white
        let hn = SCNNode(geometry: helmet)
        hn.position = SCNVector3(SCNFloat(0), SCNFloat(0.74), SCNFloat(-0.04))
        upperBody.addChildNode(hn)

        let leftLeg = SCNNode()
        leftLeg.position = SCNVector3(SCNFloat(-0.12), SCNFloat(0.86), SCNFloat(0.18))
        let rightLeg = SCNNode()
        rightLeg.position = SCNVector3(SCNFloat(0.12), SCNFloat(0.86), SCNFloat(0.18))
        for leg in [leftLeg, rightLeg] {
            let capsule = SCNCapsule(capRadius: 0.065, height: 0.62)
            capsule.materials = [bibMat]
            let ln = SCNNode(geometry: capsule)
            ln.position = SCNVector3(SCNFloat(0), SCNFloat(-0.30), SCNFloat(0))
            leg.addChildNode(ln)
            root.addChildNode(leg)
        }

        return PacerBot(
            root: root,
            frontWheel: frontWheel,
            rearWheel: rearWheel,
            leftLeg: leftLeg,
            rightLeg: rightLeg,
            upperBody: upperBody,
            ftpFraction: ftpFraction,
            isOncoming: isOncoming,
            distanceMeters: initialDistance,
            lateralOffset: lateralOffset,
            initialPhase: initialPhase
        )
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
                bot.root.isHidden = true
                continue
            }

            let botPoint = route.point(atDistance: max(0, bot.distanceMeters))
            if bot.isOncoming {
                if riding {
                    let oncomingSpeed = VirtualShiftingEngine.solveRoadSpeedMPS(
                        powerWatts: Double(ftpWatts) * bot.ftpFraction,
                        gradePercent: -botPoint.gradePercent,
                        totalMassKg: 78.0
                    )
                    bot.speedMPS = oncomingSpeed
                    bot.distanceMeters -= oncomingSpeed * dt
                }
                if bot.distanceMeters < baseDistance - 18.0 || bot.distanceMeters > baseDistance + 220.0 {
                    bot.distanceMeters = baseDistance + 175.0
                }
            } else {
                let gap = bot.distanceMeters - baseDistance
                // Companion wait/chase pacing: eases up when > 34m ahead, bridges smoothly when > 24m behind
                var powerScale = 1.0
                if !riding {
                    powerScale = 0.0
                } else if gap > 34.0 {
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
                if abs(bot.distanceMeters - baseDistance) > 120.0 {
                    bot.distanceMeters = baseDistance + (gap > 0 ? 45.0 : -18.0)
                }
            }

            let relAhead = (bot.distanceMeters - baseDistance) + 5.8
            if relAhead < -6.0 || relAhead > 210.0 {
                bot.root.isHidden = true
                continue
            }
            bot.root.isHidden = false

            let pose = sampleRoadPose(relAhead)
            bot.root.position = SCNVector3(
                SCNFloat(pose.x + bot.lateralOffset),
                SCNFloat(pose.y + 0.05),
                SCNFloat(pose.z)
            )
            let yaw = bot.isOncoming ? (pose.yaw + .pi) : pose.yaw
            let pitch = bot.isOncoming ? -pose.pitch : pose.pitch
            bot.root.eulerAngles = SCNVector3(SCNFloat(pitch), SCNFloat(yaw), SCNFloat(0))

            // Animate pacer wheels & legs
            bot.wheelAngle -= (bot.speedMPS * dt) / 0.33
            bot.frontWheel.eulerAngles.x = SCNFloat(bot.wheelAngle)
            bot.rearWheel.eulerAngles.x = SCNFloat(bot.wheelAngle)
            let pacerCadence = bot.speedMPS > 0.5 ? 82.0 : 0.0
            bot.crankAngle += (pacerCadence / 60.0) * 2.0 * .pi * dt
            bot.leftLeg.eulerAngles.x = SCNFloat(-0.22 + sin(bot.crankAngle) * 0.42)
            bot.rightLeg.eulerAngles.x = SCNFloat(-0.22 + sin(bot.crankAngle + .pi) * 0.42)
        }
    }

    // MARK: - Dynamic Cyclist Animation (Seated, Standing Climb/Sprint, Aero Tuck)

    private func animateCyclist(
        dt: Double,
        speed: Double,
        cadence: Double,
        grade: Double,
        powerRatio: Double,
        riding: Bool,
        zoneHex: String
    ) {
        let wheelRadius = 0.34
        wheelAngle -= (speed * dt) / wheelRadius
        frontWheelNode.eulerAngles.x = SCNFloat(wheelAngle)
        rearWheelNode.eulerAngles.x = SCNFloat(wheelAngle)

        let radPerSec = (cadence / 60.0) * 2.0 * .pi
        crankAngle += radPerSec * dt

        // Blend smoothly between seated, standing out of saddle, and aero descent tuck
        let shouldStand = riding && (powerRatio >= 1.12 || (grade >= 5.5 && cadence >= 25 && cadence <= 78))
        let shouldAero = riding && !shouldStand && grade <= -2.5 && speed >= 9.5
        standFactor += ((shouldStand ? 1.0 : 0.0) - standFactor) * min(1.0, dt * 3.5)
        aeroFactor += ((shouldAero ? 1.0 : 0.0) - aeroFactor) * min(1.0, dt * 3.0)

        let leftPhase = crankAngle
        let rightPhase = crankAngle + .pi
        let legExtendBias = standFactor * 0.16
        leftThighPivot.eulerAngles.x = SCNFloat(-0.42 + legExtendBias + sin(leftPhase) * 0.38)
        rightThighPivot.eulerAngles.x = SCNFloat(-0.42 + legExtendBias + sin(rightPhase) * 0.38)
        leftCalfPivot.eulerAngles.x = SCNFloat(0.55 - legExtendBias * 0.8 - cos(leftPhase) * 0.42)
        rightCalfPivot.eulerAngles.x = SCNFloat(0.55 - legExtendBias * 0.8 - cos(rightPhase) * 0.42)

        // Pitch bike on slopes + pronounced side-to-side rocking when standing out of the saddle
        let bikePitch = atan(max(-0.18, min(0.32, grade / 100.0 * 3.0)))
        let climbIntensity = max(0.0, min(1.0, (grade - 2.5) / 5.0))
        let swayRoll = sin(crankAngle) * (0.06 * climbIntensity + 0.14 * standFactor)
        bikeRoot.eulerAngles = SCNVector3(SCNFloat(bikePitch), SCNFloat(0), SCNFloat(swayRoll))

        // Adjust rider torso height & forward lean for standing vs aero tuck vs idle
        let torsoY = 0.96 + standFactor * 0.15 - aeroFactor * 0.06
        let torsoZ = 0.24 - standFactor * 0.12 - aeroFactor * 0.05
        let torsoLean: Double
        if !riding {
            torsoLean = -0.26
        } else {
            torsoLean = -0.48 - climbIntensity * 0.10 - aeroFactor * 0.34 + standFactor * 0.06
        }
        riderUpperBody.position = SCNVector3(SCNFloat(0), SCNFloat(torsoY), SCNFloat(torsoZ))
        riderUpperBody.eulerAngles = SCNVector3(SCNFloat(torsoLean), SCNFloat(0), SCNFloat(-swayRoll * 0.35))

        // Update rear power-zone tail light
        let zoneColor = colorFromHex(zoneHex)
        tailLightMaterial.diffuse.contents = zoneColor
        tailLightMaterial.emission.contents = zoneColor
    }

    // MARK: - Scene Construction

    private func buildRoadRibbon() {
        let roadMat = SCNMaterial()
        roadMat.diffuse.contents = PlatformColor(white: 0.16, alpha: 1)
        roadMat.roughness.contents = 0.85

        edgeLineMaterial.diffuse.contents = PlatformColor(white: 0.90, alpha: 0.92)

        let dashMat = SCNMaterial()
        dashMat.diffuse.contents = PlatformColor(red: 1.0, green: 0.82, blue: 0.15, alpha: 1.0)

        let postMat = SCNMaterial()
        postMat.diffuse.contents = PlatformColor(white: 0.88, alpha: 1)

        let poleMat = SCNMaterial()
        poleMat.diffuse.contents = PlatformColor(white: 0.28, alpha: 1)

        lampBulbMaterial.diffuse.contents = PlatformColor(red: 1.0, green: 0.86, blue: 0.56, alpha: 1)
        lampBulbMaterial.emission.contents = PlatformColor(red: 1.0, green: 0.78, blue: 0.42, alpha: 1)

        for idx in 0..<segmentCount {
            let root = SCNNode()

            let deckGeo = SCNBox(width: 7.8, height: 0.14, length: CGFloat(roadSegmentLength + 0.45), chamferRadius: 0)
            deckGeo.materials = [roadMat]
            let deck = SCNNode(geometry: deckGeo)
            deck.position = SCNVector3(SCNFloat(0), SCNFloat(-0.07), SCNFloat(-roadSegmentLength / 2.0))
            root.addChildNode(deck)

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

            let bankGeo = SCNBox(width: 55.0, height: 0.4, length: CGFloat(roadSegmentLength + 0.8), chamferRadius: 0)
            let leftBank = SCNNode(geometry: bankGeo)
            leftBank.position = SCNVector3(SCNFloat(-31.2), SCNFloat(-0.26), SCNFloat(-roadSegmentLength / 2.0))
            root.addChildNode(leftBank)

            let rightBank = SCNNode(geometry: bankGeo)
            rightBank.position = SCNVector3(SCNFloat(31.2), SCNFloat(-0.26), SCNFloat(-roadSegmentLength / 2.0))
            root.addChildNode(rightBank)

            let postGeo = SCNCylinder(radius: 0.07, height: 1.05)
            postGeo.materials = [postMat]
            let leftPost = SCNNode(geometry: postGeo)
            leftPost.position = SCNVector3(SCNFloat(-4.4), SCNFloat(0.50), SCNFloat(-roadSegmentLength / 2.0))
            root.addChildNode(leftPost)

            let rightPost = SCNNode(geometry: postGeo)
            rightPost.position = SCNVector3(SCNFloat(4.4), SCNFloat(0.50), SCNFloat(-roadSegmentLength / 2.0))
            root.addChildNode(rightPost)

            // Roadside overhanging streetlamp (alternating sides, shown in Sunset/Night/Power Glow modes)
            let lampRoot = SCNNode()
            let lampSide: Double = (idx % 2 == 0) ? -4.7 : 4.7
            let armDir: Double = (lampSide < 0) ? 1.0 : -1.0
            let poleGeo = SCNCylinder(radius: 0.09, height: 6.0)
            poleGeo.materials = [poleMat]
            let poleNode = SCNNode(geometry: poleGeo)
            poleNode.position = SCNVector3(SCNFloat(lampSide), SCNFloat(3.0), SCNFloat(-roadSegmentLength / 2.0))
            lampRoot.addChildNode(poleNode)

            let armGeo = SCNBox(width: 1.7, height: 0.09, length: 0.09, chamferRadius: 0.02)
            armGeo.materials = [poleMat]
            let armNode = SCNNode(geometry: armGeo)
            armNode.position = SCNVector3(SCNFloat(lampSide + armDir * 0.8), SCNFloat(5.95), SCNFloat(-roadSegmentLength / 2.0))
            lampRoot.addChildNode(armNode)

            let bulbGeo = SCNSphere(radius: 0.22)
            bulbGeo.materials = [lampBulbMaterial]
            let bulbNode = SCNNode(geometry: bulbGeo)
            bulbNode.position = SCNVector3(SCNFloat(lampSide + armDir * 1.55), SCNFloat(5.82), SCNFloat(-roadSegmentLength / 2.0))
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
                    leftPost: leftPost,
                    rightPost: rightPost,
                    streetLamp: lampRoot
                )
            )
        }
    }

    private func buildMountainSkyline() {
        let positions: [(x: Double, z: Double, r: CGFloat, h: CGFloat)] = [
            (-120, -290, 68, 72),
            (-48, -320, 82, 95),
            (32, -310, 74, 86),
            (115, -285, 65, 68),
            (-85, -260, 52, 48),
            (78, -265, 58, 54)
        ]
        for p in positions {
            let cone = SCNCone(topRadius: 3.5, bottomRadius: p.r, height: p.h)
            let node = SCNNode(geometry: cone)
            node.position = SCNVector3(SCNFloat(p.x), SCNFloat(-12), SCNFloat(p.z))
            scene.rootNode.addChildNode(node)
            mountainNodes.append(node)
        }
    }

    private func buildClouds() {
        let cloudMat = SCNMaterial()
        cloudMat.diffuse.contents = PlatformColor(white: 1.0, alpha: 0.78)
        for i in 0..<8 {
            let cluster = SCNNode()
            for j in 0..<3 {
                let puff = SCNSphere(radius: CGFloat(5.0 + Double((i + j) % 3) * 2.2))
                puff.materials = [cloudMat]
                let n = SCNNode(geometry: puff)
                n.position = SCNVector3(SCNFloat(j * 6 - 6), SCNFloat((j % 2) * 2), SCNFloat(0))
                n.scale = SCNVector3(SCNFloat(1.5), SCNFloat(0.55), SCNFloat(0.85))
                cluster.addChildNode(n)
            }
            cluster.position = SCNVector3(
                SCNFloat(-110 + i * 34),
                SCNFloat(36 + (i % 3) * 11),
                SCNFloat(-140 - (i % 4) * 35)
            )
            scene.rootNode.addChildNode(cluster)
            cloudNodes.append(cluster)
        }
    }

    private func buildSceneryProps(for theme: VirtualWorldTheme) {
        for i in 0..<34 {
            let side: Double = (i % 2 == 0) ? -1.0 : 1.0
            let lateral = side * (7.2 + Double((i * 11) % 16))
            let zOffset = Double(i) * 7.1
            let prop = makeBiomeProp(theme: theme, index: i)
            scene.rootNode.addChildNode(prop)
            sceneryProps.append((node: prop, lateralOffset: lateral, zAnchorOffset: zOffset))
        }
    }

    private func rebuildSceneryForTheme(_ theme: VirtualWorldTheme) {
        for item in sceneryProps {
            item.node.removeFromParentNode()
        }
        sceneryProps.removeAll()
        buildSceneryProps(for: theme)
    }

    private func makeBiomeProp(theme: VirtualWorldTheme, index: Int) -> SCNNode {
        let root = SCNNode()
        switch theme {
        case .desertCanyon:
            if index % 3 == 0 {
                let h = CGFloat(3.5 + Double(index % 4) * 1.4)
                let rock = SCNCylinder(radius: CGFloat(1.8 + Double(index % 3) * 0.7), height: h)
                rock.firstMaterial?.diffuse.contents = PlatformColor(red: 0.74, green: 0.36, blue: 0.22, alpha: 1)
                let n = SCNNode(geometry: rock)
                n.position = SCNVector3(SCNFloat(0), SCNFloat(h / 2.0), SCNFloat(0))
                root.addChildNode(n)
            } else {
                let stem = SCNCapsule(capRadius: 0.26, height: 3.4)
                stem.firstMaterial?.diffuse.contents = PlatformColor(red: 0.20, green: 0.54, blue: 0.26, alpha: 1)
                let n = SCNNode(geometry: stem)
                n.position = SCNVector3(SCNFloat(0), SCNFloat(1.7), SCNFloat(0))
                root.addChildNode(n)
                let arm = SCNCapsule(capRadius: 0.18, height: 1.3)
                arm.firstMaterial?.diffuse.contents = stem.firstMaterial?.diffuse.contents
                let a = SCNNode(geometry: arm)
                a.position = SCNVector3(SCNFloat(0.45), SCNFloat(2.0), SCNFloat(0))
                a.eulerAngles = SCNVector3(SCNFloat(0), SCNFloat(0), SCNFloat(-0.45))
                root.addChildNode(a)
            }
        case .alpineCol:
            let trunk = SCNCylinder(radius: 0.24, height: 2.0)
            trunk.firstMaterial?.diffuse.contents = PlatformColor(red: 0.34, green: 0.23, blue: 0.15, alpha: 1)
            let tNode = SCNNode(geometry: trunk)
            tNode.position = SCNVector3(SCNFloat(0), SCNFloat(1.0), SCNFloat(0))
            root.addChildNode(tNode)

            let low = SCNCone(topRadius: 0.25, bottomRadius: 1.9, height: 3.6)
            low.firstMaterial?.diffuse.contents = PlatformColor(red: 0.08, green: 0.34, blue: 0.22, alpha: 1)
            let lNode = SCNNode(geometry: low)
            lNode.position = SCNVector3(SCNFloat(0), SCNFloat(3.2), SCNFloat(0))
            root.addChildNode(lNode)

            let top = SCNCone(topRadius: 0.05, bottomRadius: 1.35, height: 2.8)
            top.firstMaterial?.diffuse.contents = PlatformColor(red: 0.12, green: 0.44, blue: 0.28, alpha: 1)
            let topNode = SCNNode(geometry: top)
            topNode.position = SCNVector3(SCNFloat(0), SCNFloat(5.2), SCNFloat(0))
            root.addChildNode(topNode)
        case .coastalIsland, .sunsetVelodrome:
            let trunk = SCNCylinder(radius: 0.24, height: 2.4)
            trunk.firstMaterial?.diffuse.contents = PlatformColor(red: 0.38, green: 0.26, blue: 0.16, alpha: 1)
            let tNode = SCNNode(geometry: trunk)
            tNode.position = SCNVector3(SCNFloat(0), SCNFloat(1.2), SCNFloat(0))
            root.addChildNode(tNode)

            if index % 2 == 0 {
                let canopy = SCNSphere(radius: CGFloat(1.65 + Double(index % 3) * 0.35))
                canopy.firstMaterial?.diffuse.contents = PlatformColor(red: 0.14, green: 0.52, blue: 0.26, alpha: 1)
                let cNode = SCNNode(geometry: canopy)
                cNode.position = SCNVector3(SCNFloat(0), SCNFloat(3.5), SCNFloat(0))
                root.addChildNode(cNode)
            } else {
                let cone = SCNCone(topRadius: 0.1, bottomRadius: 1.5, height: CGFloat(4.2 + Double(index % 3)))
                cone.firstMaterial?.diffuse.contents = PlatformColor(red: 0.10, green: 0.42, blue: 0.22, alpha: 1)
                let cNode = SCNNode(geometry: cone)
                cNode.position = SCNVector3(SCNFloat(0), SCNFloat(3.9), SCNFloat(0))
                root.addChildNode(cNode)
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

        // Subtle holographic portal curtain so approaching interval gate reads unmistakably
        let curtain = SCNPlane(width: 8.2, height: 5.0)
        curtain.materials = [gateCurtainMaterial]
        let cNode = SCNNode(geometry: curtain)
        cNode.position = SCNVector3(SCNFloat(0), SCNFloat(2.6), SCNFloat(0))
        root.addChildNode(cNode)
        return root
    }

    private func buildArticulatedCyclist() {
        let tireMat = SCNMaterial()
        tireMat.diffuse.contents = PlatformColor(white: 0.10, alpha: 1)
        let spokeMat = SCNMaterial()
        spokeMat.diffuse.contents = PlatformColor(white: 0.78, alpha: 0.85)
        let frameMat = SCNMaterial()
        frameMat.diffuse.contents = PlatformColor(red: 0.06, green: 0.78, blue: 0.96, alpha: 1)
        let jerseyMat = SCNMaterial()
        jerseyMat.diffuse.contents = PlatformColor(red: 1.0, green: 0.40, blue: 0.20, alpha: 1)
        let bibMat = SCNMaterial()
        bibMat.diffuse.contents = PlatformColor(red: 0.10, green: 0.14, blue: 0.22, alpha: 1)
        let skinMat = SCNMaterial()
        skinMat.diffuse.contents = PlatformColor(red: 0.88, green: 0.68, blue: 0.55, alpha: 1)

        func makeWheel() -> SCNNode {
            let wheel = SCNNode()
            let rim = SCNTorus(ringRadius: 0.34, pipeRadius: 0.042)
            rim.materials = [tireMat]
            let rimNode = SCNNode(geometry: rim)
            rimNode.eulerAngles = SCNVector3(SCNFloat(0), SCNFloat(0), SCNFloat(Float.pi / 2))
            wheel.addChildNode(rimNode)

            for s in 0..<4 {
                let spoke = SCNBox(width: 0.015, height: 0.64, length: 0.015, chamferRadius: 0)
                spoke.materials = [spokeMat]
                let sn = SCNNode(geometry: spoke)
                sn.eulerAngles = SCNVector3(SCNFloat(Float(s) * Float.pi / 4.0), SCNFloat(0), SCNFloat(0))
                wheel.addChildNode(sn)
            }
            return wheel
        }

        rearWheelNode.addChildNode(makeWheel())
        rearWheelNode.position = SCNVector3(SCNFloat(0), SCNFloat(0.35), SCNFloat(0.56))
        bikeRoot.addChildNode(rearWheelNode)

        frontWheelNode.addChildNode(makeWheel())
        frontWheelNode.position = SCNVector3(SCNFloat(0), SCNFloat(0.35), SCNFloat(-0.56))
        bikeRoot.addChildNode(frontWheelNode)

        let topTube = SCNCylinder(radius: 0.026, height: 0.88)
        topTube.materials = [frameMat]
        let ttNode = SCNNode(geometry: topTube)
        ttNode.eulerAngles = SCNVector3(SCNFloat(Float.pi / 2), SCNFloat(0), SCNFloat(0))
        ttNode.position = SCNVector3(SCNFloat(0), SCNFloat(0.78), SCNFloat(-0.02))
        bikeRoot.addChildNode(ttNode)

        let seatTube = SCNCylinder(radius: 0.026, height: 0.64)
        seatTube.materials = [frameMat]
        let stNode = SCNNode(geometry: seatTube)
        stNode.eulerAngles = SCNVector3(SCNFloat(0.24), SCNFloat(0), SCNFloat(0))
        stNode.position = SCNVector3(SCNFloat(0), SCNFloat(0.62), SCNFloat(0.22))
        bikeRoot.addChildNode(stNode)

        let downTube = SCNCylinder(radius: 0.028, height: 0.78)
        downTube.materials = [frameMat]
        let dtNode = SCNNode(geometry: downTube)
        dtNode.eulerAngles = SCNVector3(SCNFloat(-0.72), SCNFloat(0), SCNFloat(0))
        dtNode.position = SCNVector3(SCNFloat(0), SCNFloat(0.56), SCNFloat(-0.18))
        bikeRoot.addChildNode(dtNode)

        let bars = SCNCylinder(radius: 0.02, height: 0.46)
        bars.materials = [tireMat]
        let barNode = SCNNode(geometry: bars)
        barNode.eulerAngles = SCNVector3(SCNFloat(0), SCNFloat(0), SCNFloat(Float.pi / 2))
        barNode.position = SCNVector3(SCNFloat(0), SCNFloat(0.88), SCNFloat(-0.52))
        bikeRoot.addChildNode(barNode)

        let tailLight = SCNSphere(radius: 0.055)
        tailLight.materials = [tailLightMaterial]
        let tlNode = SCNNode(geometry: tailLight)
        tlNode.position = SCNVector3(SCNFloat(0), SCNFloat(0.86), SCNFloat(0.40))
        bikeRoot.addChildNode(tlNode)

        riderUpperBody.position = SCNVector3(SCNFloat(0), SCNFloat(0.96), SCNFloat(0.24))
        riderUpperBody.eulerAngles = SCNVector3(SCNFloat(-0.48), SCNFloat(0), SCNFloat(0))
        bikeRoot.addChildNode(riderUpperBody)

        let torso = SCNCapsule(capRadius: 0.19, height: 0.74)
        torso.materials = [jerseyMat]
        let torsoNode = SCNNode(geometry: torso)
        torsoNode.position = SCNVector3(SCNFloat(0), SCNFloat(0.34), SCNFloat(0))
        riderUpperBody.addChildNode(torsoNode)

        let helmet = SCNSphere(radius: 0.15)
        helmet.firstMaterial?.diffuse.contents = PlatformColor.white
        let helmetNode = SCNNode(geometry: helmet)
        helmetNode.scale = SCNVector3(SCNFloat(0.95), SCNFloat(0.88), SCNFloat(1.2))
        helmetNode.position = SCNVector3(SCNFloat(0), SCNFloat(0.78), SCNFloat(-0.05))
        riderUpperBody.addChildNode(helmetNode)

        func attachLeg(sideX: Double, thighPivot: SCNNode, calfPivot: SCNNode) {
            thighPivot.position = SCNVector3(SCNFloat(sideX), SCNFloat(0.90), SCNFloat(0.20))
            bikeRoot.addChildNode(thighPivot)

            let thigh = SCNCapsule(capRadius: 0.075, height: 0.42)
            thigh.materials = [bibMat]
            let thighNode = SCNNode(geometry: thigh)
            thighNode.position = SCNVector3(SCNFloat(0), SCNFloat(-0.18), SCNFloat(0))
            thighPivot.addChildNode(thighNode)

            calfPivot.position = SCNVector3(SCNFloat(0), SCNFloat(-0.36), SCNFloat(0))
            thighPivot.addChildNode(calfPivot)

            let calf = SCNCapsule(capRadius: 0.055, height: 0.38)
            calf.materials = [skinMat]
            let calfNode = SCNNode(geometry: calf)
            calfNode.position = SCNVector3(SCNFloat(0), SCNFloat(-0.17), SCNFloat(0))
            calfPivot.addChildNode(calfNode)
        }

        attachLeg(sideX: -0.13, thighPivot: leftThighPivot, calfPivot: leftCalfPivot)
        attachLeg(sideX: 0.13, thighPivot: rightThighPivot, calfPivot: rightCalfPivot)
    }

    private func applyAtmosphere(theme: VirtualWorldTheme, lighting: VirtualLightingMode, zoneHex: String) {
        currentTheme = theme
        currentLighting = lighting

        let baseSky: PlatformColor
        let bankColor: PlatformColor
        let mountainColor: PlatformColor

        switch theme {
        case .coastalIsland:
            baseSky = PlatformColor(red: 0.24, green: 0.58, blue: 0.90, alpha: 1)
            bankColor = PlatformColor(red: 0.18, green: 0.48, blue: 0.24, alpha: 1)
            mountainColor = PlatformColor(red: 0.20, green: 0.36, blue: 0.50, alpha: 1)
        case .alpineCol:
            baseSky = PlatformColor(red: 0.16, green: 0.34, blue: 0.62, alpha: 1)
            bankColor = PlatformColor(red: 0.24, green: 0.36, blue: 0.28, alpha: 1)
            mountainColor = PlatformColor(red: 0.68, green: 0.74, blue: 0.82, alpha: 1)
        case .desertCanyon:
            baseSky = PlatformColor(red: 0.86, green: 0.48, blue: 0.26, alpha: 1)
            bankColor = PlatformColor(red: 0.66, green: 0.35, blue: 0.20, alpha: 1)
            mountainColor = PlatformColor(red: 0.54, green: 0.25, blue: 0.18, alpha: 1)
        case .sunsetVelodrome:
            baseSky = PlatformColor(red: 0.18, green: 0.14, blue: 0.34, alpha: 1)
            bankColor = PlatformColor(red: 0.20, green: 0.18, blue: 0.28, alpha: 1)
            mountainColor = PlatformColor(red: 0.26, green: 0.18, blue: 0.38, alpha: 1)
        }

        let skyColor: PlatformColor
        switch lighting {
        case .daylight:
            skyColor = baseSky
            sunNode.light?.intensity = 1350
            sunNode.light?.color = PlatformColor(red: 1.0, green: 0.96, blue: 0.88, alpha: 1)
            sunNode.eulerAngles = SCNVector3(SCNFloat(-0.68), SCNFloat(0.48), SCNFloat(0))
            ambientNode.light?.intensity = 520
            ambientNode.light?.color = PlatformColor(red: 0.72, green: 0.84, blue: 1.0, alpha: 1)
            edgeLineMaterial.emission.contents = PlatformColor.black
        case .goldenHour:
            skyColor = PlatformColor(red: 0.76, green: 0.38, blue: 0.28, alpha: 1)
            sunNode.light?.intensity = 1250
            sunNode.light?.color = PlatformColor(red: 1.0, green: 0.68, blue: 0.36, alpha: 1)
            sunNode.eulerAngles = SCNVector3(SCNFloat(-0.26), SCNFloat(0.72), SCNFloat(0))
            ambientNode.light?.intensity = 420
            ambientNode.light?.color = PlatformColor(red: 0.95, green: 0.62, blue: 0.50, alpha: 1)
            edgeLineMaterial.emission.contents = PlatformColor.black
            lampBulbMaterial.diffuse.contents = PlatformColor(red: 1.0, green: 0.86, blue: 0.56, alpha: 1)
            lampBulbMaterial.emission.contents = PlatformColor(red: 1.0, green: 0.78, blue: 0.42, alpha: 1)
        case .eveningLights:
            skyColor = PlatformColor(red: 0.05, green: 0.08, blue: 0.18, alpha: 1)
            sunNode.light?.intensity = 420
            sunNode.light?.color = PlatformColor(red: 0.55, green: 0.68, blue: 1.0, alpha: 1)
            sunNode.eulerAngles = SCNVector3(SCNFloat(-0.55), SCNFloat(0.35), SCNFloat(0))
            ambientNode.light?.intensity = 280
            ambientNode.light?.color = PlatformColor(red: 0.24, green: 0.32, blue: 0.58, alpha: 1)
            edgeLineMaterial.emission.contents = PlatformColor(white: 0.30, alpha: 1)
            lampBulbMaterial.diffuse.contents = PlatformColor(red: 1.0, green: 0.88, blue: 0.58, alpha: 1)
            lampBulbMaterial.emission.contents = PlatformColor(red: 1.0, green: 0.80, blue: 0.42, alpha: 1)
        case .powerGlow:
            skyColor = PlatformColor(red: 0.05, green: 0.05, blue: 0.14, alpha: 1)
            sunNode.light?.intensity = 520
            sunNode.light?.color = PlatformColor(red: 0.66, green: 0.78, blue: 1.0, alpha: 1)
            ambientNode.light?.intensity = 300
            ambientNode.light?.color = PlatformColor(red: 0.26, green: 0.28, blue: 0.55, alpha: 1)
            let zCol = colorFromHex(zoneHex)
            edgeLineMaterial.emission.contents = zCol
            lampBulbMaterial.diffuse.contents = zCol
            lampBulbMaterial.emission.contents = zCol
        }

        scene.background.contents = skyColor
        scene.fogColor = skyColor
        scene.fogStartDistance = 120
        scene.fogEndDistance = 320

        let bankMat = SCNMaterial()
        bankMat.diffuse.contents = bankColor
        for seg in segments {
            seg.leftBank.geometry?.materials = [bankMat]
            seg.rightBank.geometry?.materials = [bankMat]
        }

        let mMat = SCNMaterial()
        mMat.diffuse.contents = mountainColor
        for m in mountainNodes {
            m.geometry?.materials = [mMat]
        }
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
