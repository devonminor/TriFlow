import SwiftUI
import SceneKit
import TriCore

/// Native Metal-backed 3D Virtual World powered by Apple SceneKit (shared across iOS & macOS).
/// Renders a procedural 3D road that pitches dynamically with the live route gradient,
/// scrolling lane markers & scenery synchronized to rider speed, and glowing zone-colored interval gates.
public struct VirtualWorldSceneView: View {
    public let theme: VirtualWorldTheme
    public let speedMPS: Double
    public let gradePercent: Double
    public let distanceMeters: Double
    public let powerZoneHex: String
    public let showUpcomingGate: Bool

    public init(
        theme: VirtualWorldTheme,
        speedMPS: Double,
        gradePercent: Double,
        distanceMeters: Double,
        powerZoneHex: String,
        showUpcomingGate: Bool = false
    ) {
        self.theme = theme
        self.speedMPS = speedMPS
        self.gradePercent = gradePercent
        self.distanceMeters = distanceMeters
        self.powerZoneHex = powerZoneHex
        self.showUpcomingGate = showUpcomingGate
    }

    public var body: some View {
        SceneKitWorldRepresentable(
            theme: theme,
            speedMPS: speedMPS,
            gradePercent: gradePercent,
            distanceMeters: distanceMeters,
            powerZoneHex: powerZoneHex,
            showUpcomingGate: showUpcomingGate
        )
    }
}

#if os(iOS)
private struct SceneKitWorldRepresentable: UIViewRepresentable {
    let theme: VirtualWorldTheme
    let speedMPS: Double
    let gradePercent: Double
    let distanceMeters: Double
    let powerZoneHex: String
    let showUpcomingGate: Bool

    func makeCoordinator() -> VirtualWorldCoordinator { VirtualWorldCoordinator() }

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        context.coordinator.configure(view: view, theme: theme)
        return view
    }

    func updateUIView(_ uiView: SCNView, context: Context) {
        context.coordinator.update(
            theme: theme,
            speedMPS: speedMPS,
            gradePercent: gradePercent,
            distanceMeters: distanceMeters,
            zoneHex: powerZoneHex,
            showGate: showUpcomingGate
        )
    }
}
#elseif os(macOS)
private struct SceneKitWorldRepresentable: NSViewRepresentable {
    let theme: VirtualWorldTheme
    let speedMPS: Double
    let gradePercent: Double
    let distanceMeters: Double
    let powerZoneHex: String
    let showUpcomingGate: Bool

    func makeCoordinator() -> VirtualWorldCoordinator { VirtualWorldCoordinator() }

    func makeNSView(context: Context) -> SCNView {
        let view = SCNView()
        context.coordinator.configure(view: view, theme: theme)
        return view
    }

    func updateNSView(_ nsView: SCNView, context: Context) {
        context.coordinator.update(
            theme: theme,
            speedMPS: speedMPS,
            gradePercent: gradePercent,
            distanceMeters: distanceMeters,
            zoneHex: powerZoneHex,
            showGate: showUpcomingGate
        )
    }
}
#endif

private final class VirtualWorldCoordinator {
    private let scene = SCNScene()
    private let worldPivot = SCNNode()
    private var dashNodes: [SCNNode] = []
    private var sceneryNodes: [SCNNode] = []
    private var gateNode: SCNNode?
    private var groundNode: SCNNode?
    private var currentTheme: VirtualWorldTheme?

    #if os(iOS)
    private typealias PlatformColor = UIColor
    #else
    private typealias PlatformColor = NSColor
    #endif

    func configure(view: SCNView, theme: VirtualWorldTheme) {
        view.scene = scene
        view.antialiasingMode = .multisampling4X
        view.allowsCameraControl = false
        view.isPlaying = true

        // Camera behind rider looking down the road
        let cameraNode = SCNNode()
        cameraNode.camera = SCNCamera()
        cameraNode.camera?.zFar = 400
        cameraNode.camera?.fieldOfView = 58
        cameraNode.position = SCNVector3(0, 3.2, 7.5)
        cameraNode.eulerAngles = SCNVector3(-0.14, 0, 0)
        scene.rootNode.addChildNode(cameraNode)

        // Sunlight + ambient light
        let sun = SCNNode()
        sun.light = SCNLight()
        sun.light?.type = .directional
        sun.light?.intensity = 1200
        sun.eulerAngles = SCNVector3(-0.7, 0.4, 0)
        scene.rootNode.addChildNode(sun)

        let ambient = SCNNode()
        ambient.light = SCNLight()
        ambient.light?.type = .ambient
        ambient.light?.intensity = 450
        scene.rootNode.addChildNode(ambient)

        scene.rootNode.addChildNode(worldPivot)

        // Ground plane
        let groundGeo = SCNBox(width: 400, height: 0.4, length: 400, chamferRadius: 0)
        let ground = SCNNode(geometry: groundGeo)
        ground.position = SCNVector3(0, -0.25, -160)
        worldPivot.addChildNode(ground)
        groundNode = ground

        // Asphalt road ribbon
        let roadGeo = SCNBox(width: 8.4, height: 0.08, length: 360, chamferRadius: 0)
        roadGeo.firstMaterial?.diffuse.contents = PlatformColor(white: 0.17, alpha: 1)
        let road = SCNNode(geometry: roadGeo)
        road.position = SCNVector3(0, 0.0, -160)
        worldPivot.addChildNode(road)

        // Road shoulder edge lines
        for xPos: Float in [-3.9, 3.9] {
            let lineGeo = SCNBox(width: 0.14, height: 0.09, length: 360, chamferRadius: 0)
            lineGeo.firstMaterial?.diffuse.contents = PlatformColor(white: 0.88, alpha: 0.9)
            let line = SCNNode(geometry: lineGeo)
            line.position = SCNVector3(xPos, 0.01, -160)
            worldPivot.addChildNode(line)
        }

        // Center dashed stripes (recycled infinitely with rider distance)
        for i in 0..<24 {
            let dashGeo = SCNBox(width: 0.16, height: 0.1, length: 4.0, chamferRadius: 0)
            dashGeo.firstMaterial?.diffuse.contents = PlatformColor(red: 1.0, green: 0.82, blue: 0.15, alpha: 1.0)
            let dash = SCNNode(geometry: dashGeo)
            dash.position = SCNVector3(0, 0.02, Float(-i * 14))
            worldPivot.addChildNode(dash)
            dashNodes.append(dash)
        }

        // Roadside trees / canyon pillars (recycled infinitely)
        for i in 0..<30 {
            let side: Float = (i % 2 == 0) ? -1.0 : 1.0
            let offsetX = side * (8.5 + Float((i * 7) % 14))
            let obj = makeSceneryProp(index: i)
            obj.position = SCNVector3(offsetX, 0, Float(-i * 11))
            worldPivot.addChildNode(obj)
            sceneryNodes.append(obj)
        }

        // Glowing Interval Gate Arch (inspired by REZVIVO / Zwift)
        let arch = makeIntervalGate()
        arch.position = SCNVector3(0, 0, -90)
        arch.isHidden = true
        worldPivot.addChildNode(arch)
        gateNode = arch

        // Stylized minimalist cyclist marker in foreground
        let bikeNode = makeRiderSilhouette()
        bikeNode.position = SCNVector3(0, 0.05, 1.0)
        scene.rootNode.addChildNode(bikeNode)

        applyTheme(theme)
    }

    func update(
        theme: VirtualWorldTheme,
        speedMPS: Double,
        gradePercent: Double,
        distanceMeters: Double,
        zoneHex: String,
        showGate: Bool
    ) {
        if currentTheme != theme {
            applyTheme(theme)
        }

        // Pitch world gently to visually feel climbs & descents
        let pitchRadians = Float(atan(max(-10, min(16, gradePercent)) / 100.0)) * 0.85
        SCNTransaction.begin()
        SCNTransaction.animationDuration = 0.45
        worldPivot.eulerAngles = SCNVector3(pitchRadians, 0, 0)
        SCNTransaction.commit()

        // Advance lane dashes and roadside props based on rider distance
        let scroll = SCNFloat(distanceMeters.truncatingRemainder(dividingBy: 14.0))
        for (i, dash) in dashNodes.enumerated() {
            dash.position.z = SCNFloat(-i * 14) + scroll
        }

        let propScroll = SCNFloat(distanceMeters.truncatingRemainder(dividingBy: 330.0))
        for (i, prop) in sceneryNodes.enumerated() {
            var z = SCNFloat(-i * 11) + propScroll
            if z > 15 { z -= 330 }
            prop.position.z = z
        }

        if let gateNode {
            gateNode.isHidden = !showGate
            if showGate {
                let gateZ = -SCNFloat(90.0 - distanceMeters.truncatingRemainder(dividingBy: 90.0))
                gateNode.position.z = gateZ
            }
        }
    }

    private func applyTheme(_ theme: VirtualWorldTheme) {
        currentTheme = theme
        let skyColor: PlatformColor
        let groundColor: PlatformColor

        switch theme {
        case .coastalIsland:
            skyColor = PlatformColor(red: 0.16, green: 0.46, blue: 0.78, alpha: 1)
            groundColor = PlatformColor(red: 0.18, green: 0.45, blue: 0.24, alpha: 1)
        case .alpineCol:
            skyColor = PlatformColor(red: 0.12, green: 0.25, blue: 0.48, alpha: 1)
            groundColor = PlatformColor(red: 0.30, green: 0.37, blue: 0.32, alpha: 1)
        case .desertCanyon:
            skyColor = PlatformColor(red: 0.78, green: 0.44, blue: 0.25, alpha: 1)
            groundColor = PlatformColor(red: 0.62, green: 0.34, blue: 0.20, alpha: 1)
        case .sunsetVelodrome:
            skyColor = PlatformColor(red: 0.15, green: 0.12, blue: 0.28, alpha: 1)
            groundColor = PlatformColor(red: 0.22, green: 0.20, blue: 0.26, alpha: 1)
        }

        scene.background.contents = skyColor
        scene.fogColor = skyColor
        scene.fogStartDistance = 90
        scene.fogEndDistance = 280
        groundNode?.geometry?.firstMaterial?.diffuse.contents = groundColor
    }

    private func makeSceneryProp(index: Int) -> SCNNode {
        let root = SCNNode()
        let trunkGeo = SCNCylinder(radius: 0.28, height: 2.2)
        trunkGeo.firstMaterial?.diffuse.contents = PlatformColor(red: 0.36, green: 0.24, blue: 0.14, alpha: 1)
        let trunk = SCNNode(geometry: trunkGeo)
        trunk.position = SCNVector3(0, 1.1, 0)
        root.addChildNode(trunk)

        let crownHeight: CGFloat = CGFloat(3.5 + Double(index % 4))
        let crownGeo = SCNCone(topRadius: 0.1, bottomRadius: 1.6, height: crownHeight)
        crownGeo.firstMaterial?.diffuse.contents = PlatformColor(red: 0.12, green: 0.42, blue: 0.20, alpha: 1)
        let crown = SCNNode(geometry: crownGeo)
        crown.position = SCNVector3(0, Float(2.0 + crownHeight / 2.0), 0)
        root.addChildNode(crown)
        return root
    }

    private func makeIntervalGate() -> SCNNode {
        let root = SCNNode()
        let glowColor = PlatformColor(red: 0.15, green: 0.78, blue: 1.0, alpha: 0.9)

        for xPos: Float in [-4.5, 4.5] {
            let pillarGeo = SCNBox(width: 0.4, height: 5.5, length: 0.4, chamferRadius: 0.08)
            pillarGeo.firstMaterial?.diffuse.contents = glowColor
            pillarGeo.firstMaterial?.emission.contents = glowColor
            let pillar = SCNNode(geometry: pillarGeo)
            pillar.position = SCNVector3(xPos, 2.75, 0)
            root.addChildNode(pillar)
        }

        let barGeo = SCNBox(width: 9.4, height: 0.55, length: 0.45, chamferRadius: 0.08)
        barGeo.firstMaterial?.diffuse.contents = glowColor
        barGeo.firstMaterial?.emission.contents = glowColor
        let bar = SCNNode(geometry: barGeo)
        bar.position = SCNVector3(0, 5.5, 0)
        root.addChildNode(bar)
        return root
    }

    private func makeRiderSilhouette() -> SCNNode {
        let root = SCNNode()
        let wheelGeo = SCNTorus(ringRadius: 0.36, pipeRadius: 0.045)
        wheelGeo.firstMaterial?.diffuse.contents = PlatformColor(white: 0.12, alpha: 1)

        let rearWheel = SCNNode(geometry: wheelGeo)
        rearWheel.eulerAngles = SCNVector3(0, 0, Float.pi / 2)
        rearWheel.position = SCNVector3(0, 0.38, 0.55)
        root.addChildNode(rearWheel)

        let frontWheel = SCNNode(geometry: wheelGeo)
        frontWheel.eulerAngles = SCNVector3(0, 0, Float.pi / 2)
        frontWheel.position = SCNVector3(0, 0.38, -0.55)
        root.addChildNode(frontWheel)

        let frameGeo = SCNBox(width: 0.12, height: 0.52, length: 1.05, chamferRadius: 0.04)
        frameGeo.firstMaterial?.diffuse.contents = PlatformColor(red: 0.1, green: 0.65, blue: 1.0, alpha: 1)
        let frame = SCNNode(geometry: frameGeo)
        frame.position = SCNVector3(0, 0.72, 0)
        root.addChildNode(frame)

        let torsoGeo = SCNCapsule(capRadius: 0.22, height: 0.85)
        torsoGeo.firstMaterial?.diffuse.contents = PlatformColor(red: 0.95, green: 0.35, blue: 0.18, alpha: 1)
        let torso = SCNNode(geometry: torsoGeo)
        torso.eulerAngles = SCNVector3(-0.55, 0, 0)
        torso.position = SCNVector3(0, 1.32, 0.05)
        root.addChildNode(torso)

        let helmetGeo = SCNSphere(radius: 0.16)
        helmetGeo.firstMaterial?.diffuse.contents = PlatformColor.white
        let helmet = SCNNode(geometry: helmetGeo)
        helmet.position = SCNVector3(0, 1.72, -0.22)
        root.addChildNode(helmet)
        return root
    }
}
