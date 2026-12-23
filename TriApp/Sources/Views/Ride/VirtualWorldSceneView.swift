import SwiftUI
import SceneKit
import TriCore

/// Smooth 60 FPS Metal-backed 3D Virtual World powered by Apple SceneKit (`SCNSceneRendererDelegate`).
/// Inspired by open-source 3D cycling engines (REZVIVO, VeloPopuli, Serpentine):
/// - True 60 FPS distance & cadence interpolation (zero 1 Hz blinking/jumping),
/// - 42 linked 3D road segments dynamically contoured to the route's upcoming elevation hills, descents, and bends,
/// - Painted road climb chevrons when grade >= +2.5% + flanking 3D terrain embankments & distant mountain skyline,
/// - Articulated 3D cyclist with spinning spoked wheels, cadence-synced pedaling legs, bike slope pitch, and climbing sway.
public struct VirtualWorldSceneView: View {
    public let route: RouteCourse
    public let theme: VirtualWorldTheme
    public let speedMPS: Double
    public let cadenceRPM: Double
    public let gradePercent: Double
    public let distanceMeters: Double
    public let powerZoneHex: String
    public let showUpcomingGate: Bool
    public let isRiding: Bool

    public init(
        route: RouteCourse = RouteCourse.builtInCourses[0],
        theme: VirtualWorldTheme,
        speedMPS: Double,
        cadenceRPM: Double = 85,
        gradePercent: Double,
        distanceMeters: Double,
        powerZoneHex: String,
        showUpcomingGate: Bool = false,
        isRiding: Bool = false
    ) {
        self.route = route
        self.theme = theme
        self.speedMPS = speedMPS
        self.cadenceRPM = cadenceRPM
        self.gradePercent = gradePercent
        self.distanceMeters = distanceMeters
        self.powerZoneHex = powerZoneHex
        self.showUpcomingGate = showUpcomingGate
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
            powerZoneHex: powerZoneHex,
            showUpcomingGate: showUpcomingGate,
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
    let powerZoneHex: String
    let showUpcomingGate: Bool
    let isRiding: Bool

    func makeCoordinator() -> VirtualWorldCoordinator { VirtualWorldCoordinator() }

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        context.coordinator.configure(view: view, theme: theme, route: route)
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
            zoneHex: powerZoneHex,
            showGate: showUpcomingGate,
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
    let powerZoneHex: String
    let showUpcomingGate: Bool
    let isRiding: Bool

    func makeCoordinator() -> VirtualWorldCoordinator { VirtualWorldCoordinator() }

    func makeNSView(context: Context) -> SCNView {
        let view = SCNView()
        context.coordinator.configure(view: view, theme: theme, route: route)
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
            zoneHex: powerZoneHex,
            showGate: showUpcomingGate,
            isRiding: isRiding
        )
    }
}
#endif

/// 60 FPS `SCNSceneRendererDelegate` coordinator rendering contoured 3D elevation segments,
/// curves, climb chevrons, distant mountain ridges, biome vegetation, and an animated pedaling cyclist.
private final class VirtualWorldCoordinator: NSObject, SCNSceneRendererDelegate {
    private let scene = SCNScene()
    private let cameraNode = SCNNode()
    private let bikeRoot = SCNNode()
    private let riderUpperBody = SCNNode()
    private let frontWheelNode = SCNNode()
    private let rearWheelNode = SCNNode()
    private let leftThighPivot = SCNNode()
    private let rightThighPivot = SCNNode()
    private let leftCalfPivot = SCNNode()
    private let rightCalfPivot = SCNNode()
    private let tailLightMaterial = SCNMaterial()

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
    }

    private var segments: [RoadSegmentNodes] = []
    private var sceneryProps: [(node: SCNNode, lateralOffset: Double, zAnchorOffset: Double)] = []
    private var mountainNodes: [SCNNode] = []
    private var cloudNodes: [SCNNode] = []
    private var gateNode: SCNNode?
    private var gateMaterial = SCNMaterial()
    private var currentTheme: VirtualWorldTheme?

    // Thread-safe telemetry snapshot updated from SwiftUI, consumed at 60 FPS by SceneKit render thread
    private let lock = NSLock()
    private var activeRoute: RouteCourse = RouteCourse.builtInCourses[0]
    private var targetSpeedMPS: Double = 0
    private var targetCadenceRPM: Double = 0
    private var targetGradePercent: Double = 0
    private var targetDistanceMeters: Double = 0
    private var targetIsRiding: Bool = false
    private var targetShowGate: Bool = false
    private var targetZoneHex: String = "#338CFF"
    private var pendingTheme: VirtualWorldTheme = .coastalIsland

    // Continuous 60 FPS interpolated state
    private var lastFrameTime: TimeInterval?
    private var visualDistance: Double = 0
    private var smoothedSpeed: Double = 0
    private var smoothedGrade: Double = 0
    private var smoothedCadence: Double = 0
    private var crankAngle: Double = 0
    private var wheelAngle: Double = 0
    private var roadSegmentLength: Double = 6.0
    private let segmentCount: Int = 44

    #if os(iOS)
    private typealias PlatformColor = UIColor
    #else
    private typealias PlatformColor = NSColor
    #endif

    func configure(view: SCNView, theme: VirtualWorldTheme, route: RouteCourse) {
        activeRoute = route
        pendingTheme = theme
        view.scene = scene
        view.delegate = self
        view.antialiasingMode = .multisampling4X
        view.allowsCameraControl = false
        view.isPlaying = true
        view.preferredFramesPerSecond = 60

        // Chase camera framed so the ENTIRE cyclist & wheels sit cleanly at 34%–46% from top
        // (completely ABOVE the bottom telemetry HUD) while steep climbs soar upward into the sky
        cameraNode.camera = SCNCamera()
        cameraNode.camera?.zNear = 0.2
        cameraNode.camera?.zFar = 580
        cameraNode.camera?.fieldOfView = 58
        cameraNode.position = SCNVector3(0, 1.55, 3.8)
        cameraNode.eulerAngles = SCNVector3(-0.24, 0, 0)
        scene.rootNode.addChildNode(cameraNode)

        // Warm directional sunlight + crisp hemisphere fill
        let sun = SCNNode()
        sun.light = SCNLight()
        sun.light?.type = .directional
        sun.light?.intensity = 1350
        sun.light?.color = PlatformColor(red: 1.0, green: 0.96, blue: 0.88, alpha: 1)
        sun.eulerAngles = SCNVector3(-0.68, 0.48, 0)
        scene.rootNode.addChildNode(sun)

        let ambient = SCNNode()
        ambient.light = SCNLight()
        ambient.light?.type = .ambient
        ambient.light?.intensity = 520
        ambient.light?.color = PlatformColor(red: 0.72, green: 0.84, blue: 1.0, alpha: 1)
        scene.rootNode.addChildNode(ambient)

        // Build 44 contoured road segments + flanking hillside terrain embankments
        buildRoadRibbon()

        // Build distant mountain ridge silhouettes for horizon parallax
        buildMountainSkyline()

        // Build drifting stylized sky clouds
        buildClouds()

        // Build biome-aware roadside vegetation & landmarks
        buildSceneryProps(for: theme)

        // Build glowing interval arch gate
        let gate = buildIntervalGate()
        gate.isHidden = true
        scene.rootNode.addChildNode(gate)
        gateNode = gate

        // Build articulated 3D bike + pedaling cyclist positioned cleanly in the visible upper viewport
        buildArticulatedCyclist()
        bikeRoot.position = SCNVector3(0, 0.08, -3.8)
        scene.rootNode.addChildNode(bikeRoot)

        applyTheme(theme)
    }

    func pushTelemetry(
        route: RouteCourse,
        theme: VirtualWorldTheme,
        speedMPS: Double,
        cadenceRPM: Double,
        gradePercent: Double,
        distanceMeters: Double,
        zoneHex: String,
        showGate: Bool,
        isRiding: Bool
    ) {
        lock.lock()
        activeRoute = route
        pendingTheme = theme
        targetSpeedMPS = speedMPS
        targetCadenceRPM = cadenceRPM
        targetGradePercent = gradePercent
        targetDistanceMeters = distanceMeters
        targetZoneHex = zoneHex
        targetShowGate = showGate
        targetIsRiding = isRiding
        lock.unlock()
    }

    // MARK: - 60 FPS Continuous Interpolation & Procedural Slope Rendering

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
        let showGate = targetShowGate
        let zoneHex = targetZoneHex
        let riding = targetIsRiding
        lock.unlock()

        if currentTheme != theme {
            applyTheme(theme)
            rebuildSceneryForTheme(theme)
        }

        // Smooth velocity, cadence, and grade at 60 FPS
        let alpha = min(1.0, dt * 6.0)
        smoothedSpeed += (tSpeed - smoothedSpeed) * alpha
        smoothedCadence += (tCadence - smoothedCadence) * alpha
        smoothedGrade += (tGrade - smoothedGrade) * min(1.0, dt * 3.5)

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

        // Update animated bike wheels, pedaling legs, pitch, and climbing sway
        animateCyclist(dt: dt, speed: smoothedSpeed, cadence: smoothedCadence, grade: smoothedGrade, zoneHex: zoneHex)

        // Contour all 44 road segments to the REAL upcoming elevation & curve profile!
        updateContouredRoadAndScenery(route: route, baseDistance: visualDistance, showGate: showGate, zoneHex: zoneHex)

        // Gentle sky cloud drift
        for (idx, cloud) in cloudNodes.enumerated() {
            var x = Double(cloud.position.x) + dt * (0.8 + Double(idx % 3) * 0.35)
            if x > 140 { x = -140 }
            cloud.position.x = SCNFloat(x)
        }
    }

    private func updateContouredRoadAndScenery(
        route: RouteCourse,
        baseDistance: Double,
        showGate: Bool,
        zoneHex: String
    ) {
        let riderPoint = route.point(atDistance: baseDistance)
        let baseElev = riderPoint.elevationMeters
        let baseHeading = riderPoint.headingDegrees

        // Vertical exaggeration (3.0x) makes 3%–10% climbs visually ramp steeply uphill toward the sky!
        let elevExaggeration = 3.0
        let subOffset = baseDistance.truncatingRemainder(dividingBy: roadSegmentLength)
        let baseSegmentIndex = Int(floor(baseDistance / roadSegmentLength))

        var lateralX = 0.0
        var prevX = 0.0
        var prevY = 0.0
        var prevZ = 2.0

        // Store road spine for positioning roadside trees & interval gate onto exact terrain height
        var spinePoints: [(z: Double, x: Double, y: Double, pitch: Double, yaw: Double)] = []
        spinePoints.reserveCapacity(segmentCount)

        for i in 0..<segmentCount {
            let distAlong = baseDistance + Double(i) * roadSegmentLength - subOffset
            let pt = route.point(atDistance: max(0, distAlong))
            let nextPt = route.point(atDistance: max(0, distAlong + roadSegmentLength))

            // Relative curve angle from rider's current heading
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
            seg.root.eulerAngles = SCNVector3(SCNFloat(segPitch), SCNFloat(segYaw), 0)

            // Alternate dashed center lines smoothly with world segment index
            let worldIdx = baseSegmentIndex + i
            seg.dash.isHidden = (worldIdx % 2 != 0)

            // Show bold glowing forward-pointing climb chevrons when grade >= +2.2%!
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

            // Roadside mile/guardrail posts every 3 segments for crisp speed sensation
            let showPost = (worldIdx % 3 == 0)
            seg.leftPost.isHidden = !showPost
            seg.rightPost.isHidden = !showPost

            spinePoints.append((z: z, x: lateralX, y: y, pitch: segPitch, yaw: segYaw))
            prevX = lateralX
            prevY = y
            prevZ = z
        }

        _ = (prevX, prevY, prevZ)

        // Anchor bike height continuously to exact road elevation at bikeZ = -3.8 (5.8m ahead of z=+2.0)
        // so wheels stay 100% flush on asphalt with zero sinking or popping across segment boundaries!
        let bikeRoadPt = route.point(atDistance: baseDistance + 5.8)
        let bikeY = (bikeRoadPt.elevationMeters - baseElev) * elevExaggeration
        bikeRoot.position.y = SCNFloat(bikeY + 0.06)

        // Keep entire cyclist + wheels at 34%–46% from top (100% ABOVE the bottom HUD)
        // while letting uphill slopes soar visibly into the sky & alpine peaks!
        let riderPitch = atan(max(-0.18, min(0.32, smoothedGrade / 100.0 * elevExaggeration)))
        let camHeight = bikeY + 1.55 - riderPitch * 0.45
        let camPitch = -0.24 + riderPitch * 0.18
        cameraNode.position = SCNVector3(0, SCNFloat(camHeight), 3.8)
        cameraNode.eulerAngles = SCNVector3(SCNFloat(camPitch), 0, 0)

        // Position roadside trees/buttes continuously onto exact route terrain height (zero segment snapping or bouncing!)
        let propLoopLen = 240.0
        let maxSpineIdx = max(0, spinePoints.count - 1)
        for item in sceneryProps {
            var relDist = (item.zAnchorOffset - baseDistance).truncatingRemainder(dividingBy: propLoopLen)
            if relDist < 0 { relDist += propLoopLen }
            let wrappedZ = 8.0 - relDist // continuously scrolls from -232.0 toward +8.0
            let aheadDist = max(0.0, 2.0 - wrappedZ)

            // Sample continuous elevation directly from the route (never quantized to 6m segments)
            let propPt = route.point(atDistance: max(0.0, baseDistance + aheadDist))
            let exactY = (propPt.elevationMeters - baseElev) * elevExaggeration

            // Smoothly interpolate lateral road curve X between adjacent spine points
            let exactIdx = max(0.0, min(Double(maxSpineIdx), (aheadDist + subOffset) / roadSegmentLength))
            let i0 = Int(floor(exactIdx))
            let i1 = min(maxSpineIdx, i0 + 1)
            let frac = exactIdx - Double(i0)
            let interpX = spinePoints[i0].x + (spinePoints[i1].x - spinePoints[i0].x) * frac

            // Embed trunk base firmly into the flush grass embankment so trees never float or bob
            item.node.position = SCNVector3(
                SCNFloat(interpX + item.lateralOffset),
                SCNFloat(exactY - 0.26),
                SCNFloat(wrappedZ)
            )
        }

        // Keep majestic distant mountain peaks visibly towering behind the climbing road!
        for (idx, m) in mountainNodes.enumerated() {
            let baseY = 22.0 + Double(idx % 3) * 8.0 + (riderPitch * 32.0)
            m.position.y = SCNFloat(baseY)
        }

        // Update glowing interval gate arch positioned smoothly on the contoured road!
        if let gateNode {
            gateNode.isHidden = !showGate
            if showGate {
                let gateSpacing = 120.0
                var distToGate = gateSpacing - baseDistance.truncatingRemainder(dividingBy: gateSpacing)
                if distToGate < 0 { distToGate += gateSpacing }
                let gateZ = 2.0 - distToGate
                let gatePt = route.point(atDistance: max(0.0, baseDistance + distToGate))
                let gateY = (gatePt.elevationMeters - baseElev) * elevExaggeration
                let exactIdx = max(0.0, min(Double(maxSpineIdx), (distToGate + subOffset) / roadSegmentLength))
                let i0 = Int(floor(exactIdx))
                let i1 = min(maxSpineIdx, i0 + 1)
                let frac = exactIdx - Double(i0)
                let gateX = spinePoints[i0].x + (spinePoints[i1].x - spinePoints[i0].x) * frac
                let gatePitch = spinePoints[i0].pitch + (spinePoints[i1].pitch - spinePoints[i0].pitch) * frac
                let gateYaw = spinePoints[i0].yaw + (spinePoints[i1].yaw - spinePoints[i0].yaw) * frac

                gateNode.position = SCNVector3(SCNFloat(gateX), SCNFloat(gateY), SCNFloat(gateZ))
                gateNode.eulerAngles = SCNVector3(SCNFloat(gatePitch), SCNFloat(gateYaw), 0)
                let zCol = colorFromHex(zoneHex)
                gateMaterial.diffuse.contents = zCol
                gateMaterial.emission.contents = zCol
            }
        }
    }

    private func animateCyclist(dt: Double, speed: Double, cadence: Double, grade: Double, zoneHex: String) {
        // Spin front & rear spoked wheels smoothly at 60 FPS
        let wheelRadius = 0.34
        wheelAngle -= (speed * dt) / wheelRadius
        frontWheelNode.eulerAngles.x = SCNFloat(wheelAngle)
        rearWheelNode.eulerAngles.x = SCNFloat(wheelAngle)

        // Smooth cadence-driven articulated pedaling legs
        let radPerSec = (cadence / 60.0) * 2.0 * .pi
        crankAngle += radPerSec * dt

        let leftPhase = crankAngle
        let rightPhase = crankAngle + .pi
        leftThighPivot.eulerAngles.x = SCNFloat(-0.42 + sin(leftPhase) * 0.38)
        rightThighPivot.eulerAngles.x = SCNFloat(-0.42 + sin(rightPhase) * 0.38)
        leftCalfPivot.eulerAngles.x = SCNFloat(0.55 - cos(leftPhase) * 0.42)
        rightCalfPivot.eulerAngles.x = SCNFloat(0.55 - cos(rightPhase) * 0.42)

        // Pitch bike visibly nose-up on climbs, nose-down on descents
        let bikePitch = atan(max(-0.18, min(0.32, grade / 100.0 * 3.0)))
        // Subtle climbing sway when pushing uphill (>= 3.5% grade)
        let climbIntensity = max(0.0, min(1.0, (grade - 2.5) / 5.0))
        let swayRoll = sin(crankAngle) * 0.09 * climbIntensity

        bikeRoot.eulerAngles = SCNVector3(SCNFloat(bikePitch), 0, SCNFloat(swayRoll))
        riderUpperBody.eulerAngles.x = SCNFloat(-0.48 - climbIntensity * 0.14)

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

        let edgeMat = SCNMaterial()
        edgeMat.diffuse.contents = PlatformColor(white: 0.90, alpha: 0.92)

        let dashMat = SCNMaterial()
        dashMat.diffuse.contents = PlatformColor(red: 1.0, green: 0.82, blue: 0.15, alpha: 1.0)

        let postMat = SCNMaterial()
        postMat.diffuse.contents = PlatformColor(white: 0.88, alpha: 1)

        for _ in 0..<segmentCount {
            let root = SCNNode()

            // Asphalt road slab (slightly overlapping length so curves have zero seams)
            let deckGeo = SCNBox(width: 7.8, height: 0.14, length: CGFloat(roadSegmentLength + 0.45), chamferRadius: 0)
            deckGeo.materials = [roadMat]
            let deck = SCNNode(geometry: deckGeo)
            deck.position = SCNVector3(0, -0.07, -SCNFloat(roadSegmentLength / 2.0))
            root.addChildNode(deck)

            // Crisp shoulder lines
            for side: SCNFloat in [-3.55, 3.55] {
                let lineGeo = SCNBox(width: 0.14, height: 0.02, length: CGFloat(roadSegmentLength + 0.35), chamferRadius: 0)
                lineGeo.materials = [edgeMat]
                let line = SCNNode(geometry: lineGeo)
                line.position = SCNVector3(side, 0.01, -SCNFloat(roadSegmentLength / 2.0))
                root.addChildNode(line)
            }

            // Center dashed stripe
            let dashGeo = SCNBox(width: 0.15, height: 0.025, length: 3.2, chamferRadius: 0)
            dashGeo.materials = [dashMat]
            let dash = SCNNode(geometry: dashGeo)
            dash.position = SCNVector3(0, 0.012, -SCNFloat(roadSegmentLength / 2.0))
            root.addChildNode(dash)

            // Painted road climb chevron (two angled bars forming a bold forward-pointing ^ uphill arrow)
            let chevMat = SCNMaterial()
            let chevGeo = SCNBox(width: 0.36, height: 0.035, length: 2.15, chamferRadius: 0.02)
            chevGeo.materials = [chevMat]
            let chevL = SCNNode(geometry: chevGeo)
            chevL.position = SCNVector3(-0.74, 0.025, -SCNFloat(roadSegmentLength / 2.0))
            chevL.eulerAngles = SCNVector3(0, -0.72, 0)
            chevL.isHidden = true
            root.addChildNode(chevL)

            let chevR = SCNNode(geometry: chevGeo)
            chevR.position = SCNVector3(0.74, 0.025, -SCNFloat(roadSegmentLength / 2.0))
            chevR.eulerAngles = SCNVector3(0, 0.72, 0)
            chevR.isHidden = true
            root.addChildNode(chevR)

            // Flanking 3D grass/terrain shoulders flush with asphalt so trees stay solidly rooted
            let bankGeo = SCNBox(width: 55.0, height: 0.4, length: CGFloat(roadSegmentLength + 0.8), chamferRadius: 0)
            let leftBank = SCNNode(geometry: bankGeo)
            leftBank.position = SCNVector3(-31.2, -0.26, -SCNFloat(roadSegmentLength / 2.0))
            root.addChildNode(leftBank)

            let rightBank = SCNNode(geometry: bankGeo)
            rightBank.position = SCNVector3(31.2, -0.26, -SCNFloat(roadSegmentLength / 2.0))
            root.addChildNode(rightBank)

            // Roadside speed/marker posts
            let postGeo = SCNCylinder(radius: 0.07, height: 1.05)
            postGeo.materials = [postMat]
            let leftPost = SCNNode(geometry: postGeo)
            leftPost.position = SCNVector3(-4.4, 0.50, -SCNFloat(roadSegmentLength / 2.0))
            root.addChildNode(leftPost)

            let rightPost = SCNNode(geometry: postGeo)
            rightPost.position = SCNVector3(4.4, 0.50, -SCNFloat(roadSegmentLength / 2.0))
            root.addChildNode(rightPost)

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
                    rightPost: rightPost
                )
            )
        }
    }

    private func buildMountainSkyline() {
        let positions: [(x: Float, z: Float, r: CGFloat, h: CGFloat)] = [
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
            node.position = SCNVector3(p.x, -12, p.z)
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
                n.position = SCNVector3(Float(j * 6 - 6), Float((j % 2) * 2), 0)
                n.scale = SCNVector3(1.5, 0.55, 0.85)
                cluster.addChildNode(n)
            }
            cluster.position = SCNVector3(
                Float(-110 + i * 34),
                Float(36 + (i % 3) * 11),
                Float(-140 - (i % 4) * 35)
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
                // Sandstone mesa rock
                let h = CGFloat(3.5 + Double(index % 4) * 1.4)
                let rock = SCNCylinder(radius: CGFloat(1.8 + Double(index % 3) * 0.7), height: h)
                rock.firstMaterial?.diffuse.contents = PlatformColor(red: 0.74, green: 0.36, blue: 0.22, alpha: 1)
                let n = SCNNode(geometry: rock)
                n.position = SCNVector3(0, Float(h / 2.0), 0)
                root.addChildNode(n)
            } else {
                // Stylized Saguaro cactus
                let stem = SCNCapsule(capRadius: 0.26, height: 3.4)
                stem.firstMaterial?.diffuse.contents = PlatformColor(red: 0.20, green: 0.54, blue: 0.26, alpha: 1)
                let n = SCNNode(geometry: stem)
                n.position = SCNVector3(0, 1.7, 0)
                root.addChildNode(n)
                let arm = SCNCapsule(capRadius: 0.18, height: 1.3)
                arm.firstMaterial?.diffuse.contents = stem.firstMaterial?.diffuse.contents
                let a = SCNNode(geometry: arm)
                a.position = SCNVector3(0.45, 2.0, 0)
                a.eulerAngles = SCNVector3(0, 0, -0.45)
                root.addChildNode(a)
            }
        case .alpineCol:
            // Two-tier snow-dusted alpine spruce
            let trunk = SCNCylinder(radius: 0.24, height: 2.0)
            trunk.firstMaterial?.diffuse.contents = PlatformColor(red: 0.34, green: 0.23, blue: 0.15, alpha: 1)
            let tNode = SCNNode(geometry: trunk)
            tNode.position = SCNVector3(0, 1.0, 0)
            root.addChildNode(tNode)

            let low = SCNCone(topRadius: 0.25, bottomRadius: 1.9, height: 3.6)
            low.firstMaterial?.diffuse.contents = PlatformColor(red: 0.08, green: 0.34, blue: 0.22, alpha: 1)
            let lNode = SCNNode(geometry: low)
            lNode.position = SCNVector3(0, 3.2, 0)
            root.addChildNode(lNode)

            let top = SCNCone(topRadius: 0.05, bottomRadius: 1.35, height: 2.8)
            top.firstMaterial?.diffuse.contents = PlatformColor(red: 0.12, green: 0.44, blue: 0.28, alpha: 1)
            let topNode = SCNNode(geometry: top)
            topNode.position = SCNVector3(0, 5.2, 0)
            root.addChildNode(topNode)
        case .coastalIsland, .sunsetVelodrome:
            // Lush park/coastal broadleaf & cypress mix
            let trunk = SCNCylinder(radius: 0.24, height: 2.4)
            trunk.firstMaterial?.diffuse.contents = PlatformColor(red: 0.38, green: 0.26, blue: 0.16, alpha: 1)
            let tNode = SCNNode(geometry: trunk)
            tNode.position = SCNVector3(0, 1.2, 0)
            root.addChildNode(tNode)

            if index % 2 == 0 {
                let canopy = SCNSphere(radius: CGFloat(1.65 + Double(index % 3) * 0.35))
                canopy.firstMaterial?.diffuse.contents = PlatformColor(red: 0.14, green: 0.52, blue: 0.26, alpha: 1)
                let cNode = SCNNode(geometry: canopy)
                cNode.position = SCNVector3(0, 3.5, 0)
                root.addChildNode(cNode)
            } else {
                let cone = SCNCone(topRadius: 0.1, bottomRadius: 1.5, height: CGFloat(4.2 + Double(index % 3)))
                cone.firstMaterial?.diffuse.contents = PlatformColor(red: 0.10, green: 0.42, blue: 0.22, alpha: 1)
                let cNode = SCNNode(geometry: cone)
                cNode.position = SCNVector3(0, 3.9, 0)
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

        for xPos: Float in [-4.3, 4.3] {
            let pillar = SCNBox(width: 0.36, height: 5.2, length: 0.36, chamferRadius: 0.08)
            pillar.materials = [gateMaterial]
            let n = SCNNode(geometry: pillar)
            n.position = SCNVector3(xPos, 2.6, 0)
            root.addChildNode(n)
        }
        let bar = SCNBox(width: 9.0, height: 0.5, length: 0.4, chamferRadius: 0.08)
        bar.materials = [gateMaterial]
        let bNode = SCNNode(geometry: bar)
        bNode.position = SCNVector3(0, 5.2, 0)
        root.addChildNode(bNode)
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
            rimNode.eulerAngles = SCNVector3(0, 0, Float.pi / 2)
            wheel.addChildNode(rimNode)

            // Visible spinning spokes so wheel rotation is obvious at 60 FPS
            for s in 0..<4 {
                let spoke = SCNBox(width: 0.015, height: 0.64, length: 0.015, chamferRadius: 0)
                spoke.materials = [spokeMat]
                let sn = SCNNode(geometry: spoke)
                sn.eulerAngles = SCNVector3(Float(s) * Float.pi / 4.0, 0, 0)
                wheel.addChildNode(sn)
            }
            return wheel
        }

        rearWheelNode.addChildNode(makeWheel())
        rearWheelNode.position = SCNVector3(0, 0.35, 0.56)
        bikeRoot.addChildNode(rearWheelNode)

        frontWheelNode.addChildNode(makeWheel())
        frontWheelNode.position = SCNVector3(0, 0.35, -0.56)
        bikeRoot.addChildNode(frontWheelNode)

        // Frame tubes + saddle + drop bars
        let topTube = SCNCylinder(radius: 0.026, height: 0.88)
        topTube.materials = [frameMat]
        let ttNode = SCNNode(geometry: topTube)
        ttNode.eulerAngles = SCNVector3(Float.pi / 2, 0, 0)
        ttNode.position = SCNVector3(0, 0.78, -0.02)
        bikeRoot.addChildNode(ttNode)

        let seatTube = SCNCylinder(radius: 0.026, height: 0.64)
        seatTube.materials = [frameMat]
        let stNode = SCNNode(geometry: seatTube)
        stNode.eulerAngles = SCNVector3(0.24, 0, 0)
        stNode.position = SCNVector3(0, 0.62, 0.22)
        bikeRoot.addChildNode(stNode)

        let downTube = SCNCylinder(radius: 0.028, height: 0.78)
        downTube.materials = [frameMat]
        let dtNode = SCNNode(geometry: downTube)
        dtNode.eulerAngles = SCNVector3(-0.72, 0, 0)
        dtNode.position = SCNVector3(0, 0.56, -0.18)
        bikeRoot.addChildNode(dtNode)

        // Drop handlebars
        let bars = SCNCylinder(radius: 0.02, height: 0.46)
        bars.materials = [tireMat]
        let barNode = SCNNode(geometry: bars)
        barNode.eulerAngles = SCNVector3(0, 0, Float.pi / 2)
        barNode.position = SCNVector3(0, 0.88, -0.52)
        bikeRoot.addChildNode(barNode)

        // Glowing power-zone rear tail light under saddle
        let tailLight = SCNSphere(radius: 0.055)
        tailLight.materials = [tailLightMaterial]
        let tlNode = SCNNode(geometry: tailLight)
        tlNode.position = SCNVector3(0, 0.86, 0.40)
        bikeRoot.addChildNode(tlNode)

        // Rider pelvis + upper torso + arms + helmet
        riderUpperBody.position = SCNVector3(0, 0.96, 0.24)
        riderUpperBody.eulerAngles = SCNVector3(-0.48, 0, 0)
        bikeRoot.addChildNode(riderUpperBody)

        let torso = SCNCapsule(capRadius: 0.19, height: 0.74)
        torso.materials = [jerseyMat]
        let torsoNode = SCNNode(geometry: torso)
        torsoNode.position = SCNVector3(0, 0.34, 0)
        riderUpperBody.addChildNode(torsoNode)

        let helmet = SCNSphere(radius: 0.15)
        helmet.firstMaterial?.diffuse.contents = PlatformColor.white
        let helmetNode = SCNNode(geometry: helmet)
        helmetNode.scale = SCNVector3(0.95, 0.88, 1.2)
        helmetNode.position = SCNVector3(0, 0.78, -0.05)
        riderUpperBody.addChildNode(helmetNode)

        // Left & Right articulated pedaling legs
        func attachLeg(sideX: Float, thighPivot: SCNNode, calfPivot: SCNNode) {
            thighPivot.position = SCNVector3(sideX, 0.90, 0.20)
            bikeRoot.addChildNode(thighPivot)

            let thigh = SCNCapsule(capRadius: 0.075, height: 0.42)
            thigh.materials = [bibMat]
            let thighNode = SCNNode(geometry: thigh)
            thighNode.position = SCNVector3(0, -0.18, 0)
            thighPivot.addChildNode(thighNode)

            calfPivot.position = SCNVector3(0, -0.36, 0)
            thighPivot.addChildNode(calfPivot)

            let calf = SCNCapsule(capRadius: 0.055, height: 0.38)
            calf.materials = [skinMat]
            let calfNode = SCNNode(geometry: calf)
            calfNode.position = SCNVector3(0, -0.17, 0)
            calfPivot.addChildNode(calfNode)
        }

        attachLeg(sideX: -0.13, thighPivot: leftThighPivot, calfPivot: leftCalfPivot)
        attachLeg(sideX: 0.13, thighPivot: rightThighPivot, calfPivot: rightCalfPivot)
    }

    private func applyTheme(_ theme: VirtualWorldTheme) {
        currentTheme = theme
        let skyColor: PlatformColor
        let bankColor: PlatformColor
        let mountainColor: PlatformColor

        switch theme {
        case .coastalIsland:
            skyColor = PlatformColor(red: 0.24, green: 0.58, blue: 0.90, alpha: 1)
            bankColor = PlatformColor(red: 0.18, green: 0.48, blue: 0.24, alpha: 1)
            mountainColor = PlatformColor(red: 0.20, green: 0.36, blue: 0.50, alpha: 1)
        case .alpineCol:
            skyColor = PlatformColor(red: 0.16, green: 0.34, blue: 0.62, alpha: 1)
            bankColor = PlatformColor(red: 0.24, green: 0.36, blue: 0.28, alpha: 1)
            mountainColor = PlatformColor(red: 0.68, green: 0.74, blue: 0.82, alpha: 1)
        case .desertCanyon:
            skyColor = PlatformColor(red: 0.86, green: 0.48, blue: 0.26, alpha: 1)
            bankColor = PlatformColor(red: 0.66, green: 0.35, blue: 0.20, alpha: 1)
            mountainColor = PlatformColor(red: 0.54, green: 0.25, blue: 0.18, alpha: 1)
        case .sunsetVelodrome:
            skyColor = PlatformColor(red: 0.18, green: 0.14, blue: 0.34, alpha: 1)
            bankColor = PlatformColor(red: 0.20, green: 0.18, blue: 0.28, alpha: 1)
            mountainColor = PlatformColor(red: 0.26, green: 0.18, blue: 0.38, alpha: 1)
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
