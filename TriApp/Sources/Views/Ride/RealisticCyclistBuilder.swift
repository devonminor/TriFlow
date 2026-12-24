import Foundation
import SceneKit

/// Parametric aero road bike + articulated cyclist with verified right-hand-rule 2-link IK
/// for both legs (knees forward, shoes locked to spinning pedals) and arms (elbows natural,
/// hands firmly gripping the handlebar hoods across seated, standing climb, and aero postures).
public enum RealisticCyclistBuilder {
    #if os(iOS)
    public typealias PlatformColor = UIColor
    #else
    public typealias PlatformColor = NSColor
    #endif

    public struct ColorScheme {
        public let frame: PlatformColor
        public let jerseyPrimary: PlatformColor
        public let jerseyAccent: PlatformColor
        public let helmet: PlatformColor
        public let shoe: PlatformColor

        public init(
            frame: PlatformColor,
            jerseyPrimary: PlatformColor,
            jerseyAccent: PlatformColor,
            helmet: PlatformColor,
            shoe: PlatformColor = PlatformColor(white: 0.94, alpha: 1)
        ) {
            self.frame = frame
            self.jerseyPrimary = jerseyPrimary
            self.jerseyAccent = jerseyAccent
            self.helmet = helmet
            self.shoe = shoe
        }

        public static let player = ColorScheme(
            frame: PlatformColor(red: 0.06, green: 0.78, blue: 0.96, alpha: 1),
            jerseyPrimary: PlatformColor(red: 0.98, green: 0.38, blue: 0.18, alpha: 1),
            jerseyAccent: PlatformColor(red: 0.08, green: 0.14, blue: 0.24, alpha: 1),
            helmet: PlatformColor(white: 0.96, alpha: 1)
        )
    }

    public final class CyclistRig {
        public let root = SCNNode()
        public let frontWheel = SCNNode()
        public let rearWheel = SCNNode()
        public let crankPivot = SCNNode()
        public let upperBody = SCNNode()
        public let headPivot = SCNNode()

        // Legs (2-link IK in rig.root coordinates)
        public let leftThighPivot = SCNNode()
        public let rightThighPivot = SCNNode()
        public let leftCalfPivot = SCNNode()
        public let rightCalfPivot = SCNNode()
        public let leftFootNode = SCNNode()
        public let rightFootNode = SCNNode()

        // Arms (2-link IK in rig.root coordinates, physically connected from shoulder -> elbow -> hand on hoods)
        public let leftShoulderPivot = SCNNode()
        public let rightShoulderPivot = SCNNode()
        public let leftElbowPivot = SCNNode()
        public let rightElbowPivot = SCNNode()

        public let tailLightMaterial = SCNMaterial()
        public let headLightMaterial = SCNMaterial()

        // Kinematic constants (meters, matching 700c road bike geometry)
        let bbPosition = (y: 0.30, z: 0.08)
        let hoodPosition = (y: 0.90, z: -0.54)
        let crankRadius = 0.175
        let thighLength = 0.42
        let calfLength = 0.41
        let upperArmLength = 0.31
        let forearmLength = 0.30
        let torsoLength = 0.49
    }

    /// Builds a complete multi-part aero road bike and articulated cyclist.
    public static func build(scheme: ColorScheme, includeHeadlight: Bool = true) -> CyclistRig {
        let rig = CyclistRig()

        let tireMat = SCNMaterial()
        tireMat.diffuse.contents = PlatformColor(white: 0.09, alpha: 1)
        tireMat.roughness.contents = 0.85

        let carbonMat = SCNMaterial()
        carbonMat.diffuse.contents = PlatformColor(white: 0.14, alpha: 1)
        carbonMat.metalness.contents = 0.35
        carbonMat.roughness.contents = 0.35

        let metalMat = SCNMaterial()
        metalMat.diffuse.contents = PlatformColor(white: 0.74, alpha: 1)
        metalMat.metalness.contents = 0.85
        metalMat.roughness.contents = 0.22

        let frameMat = SCNMaterial()
        frameMat.diffuse.contents = scheme.frame
        frameMat.metalness.contents = 0.30
        frameMat.roughness.contents = 0.26

        let jerseyMat = SCNMaterial()
        jerseyMat.diffuse.contents = scheme.jerseyPrimary
        jerseyMat.roughness.contents = 0.72

        let accentMat = SCNMaterial()
        accentMat.diffuse.contents = scheme.jerseyAccent
        accentMat.roughness.contents = 0.70

        let bibMat = SCNMaterial()
        bibMat.diffuse.contents = PlatformColor(red: 0.09, green: 0.11, blue: 0.16, alpha: 1)
        bibMat.roughness.contents = 0.78

        let skinMat = SCNMaterial()
        skinMat.diffuse.contents = PlatformColor(red: 0.86, green: 0.67, blue: 0.54, alpha: 1)
        skinMat.roughness.contents = 0.65

        let helmetMat = SCNMaterial()
        helmetMat.diffuse.contents = scheme.helmet
        helmetMat.roughness.contents = 0.28

        let shoeMat = SCNMaterial()
        shoeMat.diffuse.contents = scheme.shoe
        shoeMat.roughness.contents = 0.35

        // Soft contact shadow directly under bike tires
        if let shadowImg = ProceduralWorldTextures.groundShadowBlob() {
            let shadowPlane = SCNPlane(width: 0.95, height: 2.15)
            let sm = SCNMaterial()
            sm.diffuse.contents = shadowImg
            sm.isDoubleSided = true
            sm.writesToDepthBuffer = false
            shadowPlane.materials = [sm]
            let shadowNode = SCNNode(geometry: shadowPlane)
            shadowNode.eulerAngles = SCNVector3(SCNFloat(-Double.pi / 2), SCNFloat(0), SCNFloat(0))
            shadowNode.position = SCNVector3(SCNFloat(0), SCNFloat(0.015), SCNFloat(0))
            rig.root.addChildNode(shadowNode)
        }

        // Deep-section 50mm aero carbon wheels with disc brake rotors, hubs & spokes
        func makeAeroWheel() -> SCNNode {
            let wheel = SCNNode()

            let tire = SCNTorus(ringRadius: 0.34, pipeRadius: 0.026)
            tire.materials = [tireMat]
            let tireNode = SCNNode(geometry: tire)
            tireNode.eulerAngles = SCNVector3(SCNFloat(0), SCNFloat(0), SCNFloat(Double.pi / 2))
            wheel.addChildNode(tireNode)

            let deepRim = SCNTorus(ringRadius: 0.305, pipeRadius: 0.024)
            deepRim.materials = [carbonMat]
            let rimNode = SCNNode(geometry: deepRim)
            rimNode.eulerAngles = SCNVector3(SCNFloat(0), SCNFloat(0), SCNFloat(Double.pi / 2))
            wheel.addChildNode(rimNode)

            let hub = SCNCylinder(radius: 0.026, height: 0.09)
            hub.materials = [metalMat]
            let hubNode = SCNNode(geometry: hub)
            hubNode.eulerAngles = SCNVector3(SCNFloat(0), SCNFloat(0), SCNFloat(Double.pi / 2))
            wheel.addChildNode(hubNode)

            let rotor = SCNCylinder(radius: 0.08, height: 0.006)
            rotor.materials = [metalMat]
            let rotorNode = SCNNode(geometry: rotor)
            rotorNode.eulerAngles = SCNVector3(SCNFloat(0), SCNFloat(0), SCNFloat(Double.pi / 2))
            rotorNode.position = SCNVector3(SCNFloat(-0.036), SCNFloat(0), SCNFloat(0))
            wheel.addChildNode(rotorNode)

            for s in 0..<6 {
                let spoke = SCNBox(width: 0.008, height: 0.60, length: 0.008, chamferRadius: 0)
                spoke.materials = [metalMat]
                let sn = SCNNode(geometry: spoke)
                sn.eulerAngles = SCNVector3(SCNFloat(Double(s) * Double.pi / 6.0), SCNFloat(0), SCNFloat(0))
                wheel.addChildNode(sn)
            }
            return wheel
        }

        rig.rearWheel.addChildNode(makeAeroWheel())
        rig.rearWheel.position = SCNVector3(SCNFloat(0), SCNFloat(0.35), SCNFloat(0.55))
        rig.root.addChildNode(rig.rearWheel)

        rig.frontWheel.addChildNode(makeAeroWheel())
        rig.frontWheel.position = SCNVector3(SCNFloat(0), SCNFloat(0.35), SCNFloat(-0.55))
        rig.root.addChildNode(rig.frontWheel)

        func addTube(from a: (Double, Double, Double), to b: (Double, Double, Double), radius: CGFloat, material: SCNMaterial, parent: SCNNode) {
            let dx = b.0 - a.0, dy = b.1 - a.1, dz = b.2 - a.2
            let len = sqrt(dx * dx + dy * dy + dz * dz)
            guard len > 0.001 else { return }
            let cyl = SCNCylinder(radius: radius, height: CGFloat(len))
            cyl.materials = [material]
            let node = SCNNode(geometry: cyl)
            node.position = SCNVector3(SCNFloat((a.0 + b.0) / 2), SCNFloat((a.1 + b.1) / 2), SCNFloat((a.2 + b.2) / 2))
            let pitch = atan2(sqrt(dx * dx + dz * dz), dy)
            let yaw = atan2(dx, dz)
            node.eulerAngles = SCNVector3(SCNFloat(pitch), SCNFloat(yaw), SCNFloat(0))
            parent.addChildNode(node)
        }

        // Full realistic diamond road bike frame geometry
        let bb = (0.0, 0.30, 0.08)
        let seatCluster = (0.0, 0.78, 0.24)
        let headTop = (0.0, 0.80, -0.38)
        let headBot = (0.0, 0.66, -0.42)
        let rearAxleL = (-0.06, 0.35, 0.55)
        let rearAxleR = (0.06, 0.35, 0.55)
        let frontAxleL = (-0.055, 0.35, -0.55)
        let frontAxleR = (0.055, 0.35, -0.55)

        addTube(from: seatCluster, to: headTop, radius: 0.022, material: frameMat, parent: rig.root)
        addTube(from: bb, to: headBot, radius: 0.028, material: frameMat, parent: rig.root)
        addTube(from: bb, to: seatCluster, radius: 0.024, material: frameMat, parent: rig.root)
        addTube(from: headTop, to: headBot, radius: 0.026, material: frameMat, parent: rig.root)
        addTube(from: seatCluster, to: rearAxleL, radius: 0.012, material: frameMat, parent: rig.root)
        addTube(from: seatCluster, to: rearAxleR, radius: 0.012, material: frameMat, parent: rig.root)
        addTube(from: bb, to: rearAxleL, radius: 0.014, material: frameMat, parent: rig.root)
        addTube(from: bb, to: rearAxleR, radius: 0.014, material: frameMat, parent: rig.root)
        addTube(from: headBot, to: frontAxleL, radius: 0.015, material: carbonMat, parent: rig.root)
        addTube(from: headBot, to: frontAxleR, radius: 0.015, material: carbonMat, parent: rig.root)

        // Seatpost + sculpted aero saddle
        addTube(from: seatCluster, to: (0.0, 0.90, 0.28), radius: 0.015, material: carbonMat, parent: rig.root)
        let saddleGeo = SCNBox(width: 0.14, height: 0.036, length: 0.26, chamferRadius: 0.018)
        saddleGeo.materials = [carbonMat]
        let saddleNode = SCNNode(geometry: saddleGeo)
        saddleNode.position = SCNVector3(SCNFloat(0), SCNFloat(0.92), SCNFloat(0.28))
        rig.root.addChildNode(saddleNode)

        // Stem + curved drop handlebars + brake hoods
        addTube(from: headTop, to: (0.0, 0.87, -0.49), radius: 0.016, material: carbonMat, parent: rig.root)
        let topBar = SCNCylinder(radius: 0.015, height: 0.42)
        topBar.materials = [tireMat]
        let topBarNode = SCNNode(geometry: topBar)
        topBarNode.eulerAngles = SCNVector3(SCNFloat(0), SCNFloat(0), SCNFloat(Double.pi / 2))
        topBarNode.position = SCNVector3(SCNFloat(0), SCNFloat(0.87), SCNFloat(-0.49))
        rig.root.addChildNode(topBarNode)

        for side: Double in [-0.20, 0.20] {
            let hood = SCNCapsule(capRadius: 0.022, height: 0.11)
            hood.materials = [tireMat]
            let hNode = SCNNode(geometry: hood)
            hNode.eulerAngles = SCNVector3(SCNFloat(0.45), SCNFloat(0), SCNFloat(0))
            hNode.position = SCNVector3(SCNFloat(side), SCNFloat(0.90), SCNFloat(-0.55))
            rig.root.addChildNode(hNode)
            addTube(from: (side, 0.87, -0.50), to: (side, 0.76, -0.55), radius: 0.013, material: tireMat, parent: rig.root)
            addTube(from: (side, 0.76, -0.55), to: (side, 0.75, -0.44), radius: 0.013, material: tireMat, parent: rig.root)
        }

        // Water bottle on down tube
        let bottle = SCNCylinder(radius: 0.034, height: 0.18)
        bottle.firstMaterial?.diffuse.contents = PlatformColor(red: 0.90, green: 0.96, blue: 1.0, alpha: 0.95)
        let bNode = SCNNode(geometry: bottle)
        bNode.position = SCNVector3(SCNFloat(0), SCNFloat(0.54), SCNFloat(-0.14))
        bNode.eulerAngles = SCNVector3(SCNFloat(-0.82), SCNFloat(0), SCNFloat(0))
        rig.root.addChildNode(bNode)

        // Spinning crankset, chainring & crank arms
        rig.crankPivot.position = SCNVector3(SCNFloat(0), SCNFloat(bb.1), SCNFloat(bb.2))
        rig.root.addChildNode(rig.crankPivot)
        let chainring = SCNCylinder(radius: 0.105, height: 0.01)
        chainring.materials = [carbonMat]
        let crNode = SCNNode(geometry: chainring)
        crNode.eulerAngles = SCNVector3(SCNFloat(0), SCNFloat(0), SCNFloat(Double.pi / 2))
        crNode.position = SCNVector3(SCNFloat(0.055), SCNFloat(0), SCNFloat(0))
        rig.crankPivot.addChildNode(crNode)

        let leftCrank = SCNBox(width: 0.018, height: CGFloat(rig.crankRadius), length: 0.030, chamferRadius: 0.005)
        leftCrank.materials = [carbonMat]
        let lcNode = SCNNode(geometry: leftCrank)
        lcNode.position = SCNVector3(SCNFloat(-0.08), SCNFloat(-rig.crankRadius / 2), SCNFloat(0))
        rig.crankPivot.addChildNode(lcNode)

        let rightCrank = SCNBox(width: 0.018, height: CGFloat(rig.crankRadius), length: 0.030, chamferRadius: 0.005)
        rightCrank.materials = [carbonMat]
        let rcNode = SCNNode(geometry: rightCrank)
        rcNode.position = SCNVector3(SCNFloat(0.08), SCNFloat(rig.crankRadius / 2), SCNFloat(0))
        rig.crankPivot.addChildNode(rcNode)

        // Rear power-zone radar tail light
        let tailLight = SCNBox(width: 0.042, height: 0.085, length: 0.03, chamferRadius: 0.012)
        tailLight.materials = [rig.tailLightMaterial]
        let tlNode = SCNNode(geometry: tailLight)
        tlNode.position = SCNVector3(SCNFloat(0), SCNFloat(0.84), SCNFloat(0.32))
        rig.root.addChildNode(tlNode)

        // Front LED headlight
        if includeHeadlight {
            rig.headLightMaterial.diffuse.contents = PlatformColor(red: 1.0, green: 0.98, blue: 0.90, alpha: 1)
            rig.headLightMaterial.emission.contents = PlatformColor(red: 1.0, green: 0.96, blue: 0.85, alpha: 1)
            let hl = SCNSphere(radius: 0.032)
            hl.materials = [rig.headLightMaterial]
            let hlNode = SCNNode(geometry: hl)
            hlNode.position = SCNVector3(SCNFloat(0), SCNFloat(0.86), SCNFloat(-0.53))
            rig.root.addChildNode(hlNode)
        }

        // MARK: Articulated Cyclist Body
        rig.upperBody.position = SCNVector3(SCNFloat(0), SCNFloat(0.95), SCNFloat(0.24))
        rig.upperBody.eulerAngles = SCNVector3(SCNFloat(-0.68), SCNFloat(0), SCNFloat(0))
        rig.root.addChildNode(rig.upperBody)

        let pelvis = SCNSphere(radius: 0.15)
        pelvis.materials = [bibMat]
        let pNode = SCNNode(geometry: pelvis)
        pNode.scale = SCNVector3(SCNFloat(1.08), SCNFloat(0.75), SCNFloat(0.95))
        rig.upperBody.addChildNode(pNode)

        let torso = SCNCapsule(capRadius: 0.165, height: 0.56)
        torso.materials = [jerseyMat]
        let tNode = SCNNode(geometry: torso)
        tNode.scale = SCNVector3(SCNFloat(1.12), SCNFloat(1.0), SCNFloat(0.78))
        tNode.position = SCNVector3(SCNFloat(0), SCNFloat(0.28), SCNFloat(0))
        rig.upperBody.addChildNode(tNode)

        let band = SCNCylinder(radius: 0.172, height: 0.10)
        band.materials = [accentMat]
        let bandNode = SCNNode(geometry: band)
        bandNode.scale = SCNVector3(SCNFloat(1.10), SCNFloat(1.0), SCNFloat(0.79))
        bandNode.position = SCNVector3(SCNFloat(0), SCNFloat(0.32), SCNFloat(0))
        rig.upperBody.addChildNode(bandNode)

        let shoulders = SCNCapsule(capRadius: 0.085, height: 0.42)
        shoulders.materials = [jerseyMat]
        let shNode = SCNNode(geometry: shoulders)
        shNode.eulerAngles = SCNVector3(SCNFloat(0), SCNFloat(0), SCNFloat(Double.pi / 2))
        shNode.position = SCNVector3(SCNFloat(0), SCNFloat(rig.torsoLength), SCNFloat(0))
        rig.upperBody.addChildNode(shNode)

        // Neck + Head + Aero Helmet + Cycling Sunglasses
        rig.headPivot.position = SCNVector3(SCNFloat(0), SCNFloat(0.57), SCNFloat(-0.02))
        rig.upperBody.addChildNode(rig.headPivot)

        let neck = SCNCylinder(radius: 0.052, height: 0.10)
        neck.materials = [skinMat]
        let neckNode = SCNNode(geometry: neck)
        neckNode.position = SCNVector3(SCNFloat(0), SCNFloat(0.04), SCNFloat(0))
        rig.headPivot.addChildNode(neckNode)

        let head = SCNSphere(radius: 0.105)
        head.materials = [skinMat]
        let headNode = SCNNode(geometry: head)
        headNode.position = SCNVector3(SCNFloat(0), SCNFloat(0.14), SCNFloat(-0.02))
        rig.headPivot.addChildNode(headNode)

        let helmet = SCNSphere(radius: 0.122)
        helmet.materials = [helmetMat]
        let helmetNode = SCNNode(geometry: helmet)
        helmetNode.scale = SCNVector3(SCNFloat(0.96), SCNFloat(0.78), SCNFloat(1.26))
        helmetNode.position = SCNVector3(SCNFloat(0), SCNFloat(0.19), SCNFloat(-0.01))
        rig.headPivot.addChildNode(helmetNode)

        let shades = SCNBox(width: 0.155, height: 0.044, length: 0.055, chamferRadius: 0.014)
        shades.firstMaterial?.diffuse.contents = PlatformColor(red: 0.05, green: 0.10, blue: 0.18, alpha: 1)
        shades.firstMaterial?.metalness.contents = 0.9
        shades.firstMaterial?.roughness.contents = 0.12
        let shadesNode = SCNNode(geometry: shades)
        shadesNode.position = SCNVector3(SCNFloat(0), SCNFloat(0.145), SCNFloat(-0.10))
        rig.headPivot.addChildNode(shadesNode)

        // Physically connected 2-link IK Arms (parented to rig.root so shoulder -> elbow -> hand on hoods never detaches!)
        func attachArm(shoulderPivot: SCNNode, elbowPivot: SCNNode) {
            rig.root.addChildNode(shoulderPivot)

            // Shoulder cap
            let cap = SCNSphere(radius: 0.068)
            cap.materials = [jerseyMat]
            shoulderPivot.addChildNode(SCNNode(geometry: cap))

            // Upper arm (jersey sleeve + tricep)
            let upperArm = SCNCapsule(capRadius: 0.052, height: CGFloat(rig.upperArmLength))
            upperArm.materials = [jerseyMat]
            let uaNode = SCNNode(geometry: upperArm)
            uaNode.position = SCNVector3(SCNFloat(0), SCNFloat(-rig.upperArmLength / 2), SCNFloat(0))
            shoulderPivot.addChildNode(uaNode)

            // Elbow joint directly at bottom of upper arm
            elbowPivot.position = SCNVector3(SCNFloat(0), SCNFloat(-rig.upperArmLength), SCNFloat(0))
            shoulderPivot.addChildNode(elbowPivot)

            let elbowSphere = SCNSphere(radius: 0.046)
            elbowSphere.materials = [skinMat]
            elbowPivot.addChildNode(SCNNode(geometry: elbowSphere))

            // Forearm connected seamlessly to elbow
            let forearm = SCNCapsule(capRadius: 0.042, height: CGFloat(rig.forearmLength))
            forearm.materials = [skinMat]
            let faNode = SCNNode(geometry: forearm)
            faNode.position = SCNVector3(SCNFloat(0), SCNFloat(-rig.forearmLength / 2), SCNFloat(0))
            elbowPivot.addChildNode(faNode)

            // Gloved hand gripping brake hood right at bottom of forearm
            let glove = SCNSphere(radius: 0.046)
            glove.materials = [accentMat]
            let gNode = SCNNode(geometry: glove)
            gNode.position = SCNVector3(SCNFloat(0), SCNFloat(-rig.forearmLength), SCNFloat(0))
            elbowPivot.addChildNode(gNode)
        }
        attachArm(shoulderPivot: rig.leftShoulderPivot, elbowPivot: rig.leftElbowPivot)
        attachArm(shoulderPivot: rig.rightShoulderPivot, elbowPivot: rig.rightElbowPivot)

        // Articulated 2-link IK Legs + cycling shoes
        func attachLeg(sideX: Double, thighPivot: SCNNode, calfPivot: SCNNode, footNode: SCNNode) {
            thighPivot.position = SCNVector3(SCNFloat(sideX), SCNFloat(0.92), SCNFloat(0.22))
            rig.root.addChildNode(thighPivot)

            let hipBall = SCNSphere(radius: 0.075)
            hipBall.materials = [bibMat]
            thighPivot.addChildNode(SCNNode(geometry: hipBall))

            let thigh = SCNCapsule(capRadius: 0.072, height: CGFloat(rig.thighLength))
            thigh.materials = [bibMat]
            let thighNode = SCNNode(geometry: thigh)
            thighNode.position = SCNVector3(SCNFloat(0), SCNFloat(-rig.thighLength / 2), SCNFloat(0))
            thighPivot.addChildNode(thighNode)

            calfPivot.position = SCNVector3(SCNFloat(0), SCNFloat(-rig.thighLength), SCNFloat(0))
            thighPivot.addChildNode(calfPivot)

            let knee = SCNSphere(radius: 0.056)
            knee.materials = [skinMat]
            calfPivot.addChildNode(SCNNode(geometry: knee))

            let calf = SCNCapsule(capRadius: 0.050, height: CGFloat(rig.calfLength))
            calf.materials = [skinMat]
            let calfNode = SCNNode(geometry: calf)
            calfNode.position = SCNVector3(SCNFloat(0), SCNFloat(-rig.calfLength / 2), SCNFloat(0))
            calfPivot.addChildNode(calfNode)

            let sock = SCNCylinder(radius: 0.043, height: 0.13)
            sock.materials = [shoeMat]
            let sockNode = SCNNode(geometry: sock)
            sockNode.position = SCNVector3(SCNFloat(0), SCNFloat(-rig.calfLength + 0.07), SCNFloat(0))
            calfPivot.addChildNode(sockNode)

            footNode.position = SCNVector3(SCNFloat(0), SCNFloat(-rig.calfLength), SCNFloat(0))
            calfPivot.addChildNode(footNode)

            let shoe = SCNBox(width: 0.088, height: 0.062, length: 0.23, chamferRadius: 0.024)
            shoe.materials = [shoeMat]
            let shoeNode = SCNNode(geometry: shoe)
            shoeNode.position = SCNVector3(SCNFloat(0), SCNFloat(-0.02), SCNFloat(-0.055))
            footNode.addChildNode(shoeNode)
        }
        attachLeg(sideX: -0.125, thighPivot: rig.leftThighPivot, calfPivot: rig.leftCalfPivot, footNode: rig.leftFootNode)
        attachLeg(sideX: 0.125, thighPivot: rig.rightThighPivot, calfPivot: rig.rightCalfPivot, footNode: rig.rightFootNode)

        return rig
    }

    /// Updates wheels, crankset, anatomically exact 2-link IK legs (knees forward!) & arms (hands on hoods!).
    /// Verified SceneKit +X Right-Hand Rule:
    /// - Rotating a downward vector (0, -L, 0) by +theta around +X yields (0, -L cos(theta), -L sin(theta)) -> FORWARD (-Z)!
    /// - Rotating an upward vector (0, +L, 0) by -beta around +X yields (0, +L cos(beta), -L sin(beta)) -> LEANS FORWARD (-Z)!
    public static func animate(
        rig: CyclistRig,
        wheelAngle: Double,
        crankAngle: Double,
        gradePercent: Double,
        standFactor: Double,
        aeroFactor: Double,
        riding: Bool,
        zoneColor: PlatformColor
    ) {
        rig.frontWheel.eulerAngles.x = SCNFloat(wheelAngle)
        rig.rearWheel.eulerAngles.x = SCNFloat(wheelAngle)
        // Crank rotates forward at top (matching forward pedal stroke)
        rig.crankPivot.eulerAngles.x = SCNFloat(crankAngle)

        // Hip lifts forward & up when standing out of the saddle
        let hipY = 0.94 + standFactor * 0.13 - aeroFactor * 0.03
        let hipZ = 0.25 - standFactor * 0.10 - aeroFactor * 0.04

        let climbIntensity = max(0.0, min(1.0, (gradePercent - 2.5) / 5.0))
        let swayRoll = sin(crankAngle) * (0.04 * climbIntensity + 0.11 * standFactor)
        let bikePitch = atan(max(-0.18, min(0.32, gradePercent / 100.0 * 3.0)))
        rig.root.eulerAngles = SCNVector3(SCNFloat(bikePitch), SCNFloat(0), SCNFloat(swayRoll))

        // Natural cycling torso lean (negative X leans +Y torso forward toward -Z handlebars)
        let torsoLean: Double
        if !riding {
            torsoLean = -0.66
        } else {
            torsoLean = -0.72 - climbIntensity * 0.06 - aeroFactor * 0.30 + standFactor * 0.06
        }
        rig.upperBody.position = SCNVector3(SCNFloat(0), SCNFloat(hipY), SCNFloat(hipZ))
        rig.upperBody.eulerAngles = SCNVector3(SCNFloat(torsoLean), SCNFloat(0), SCNFloat(-swayRoll * 0.30))
        // Counter-pitch head upward (+X) so rider always looks ahead down the road
        rig.headPivot.eulerAngles = SCNVector3(SCNFloat(-torsoLean * 0.72), SCNFloat(0), SCNFloat(0))

        // Exact world shoulder position in rig.root coordinates (for gap-free 2-link arm IK!)
        // In upperBody space, shoulder is at (sideX, torsoLength, 0); rotating +Y by torsoLean (<0) moves it forward (-Z):
        let shoulderY = hipY + rig.torsoLength * cos(torsoLean)
        let shoulderZ = hipZ + rig.torsoLength * sin(torsoLean)

        func updateArmIK(sideX: Double, shoulderPivot: SCNNode, elbowPivot: SCNNode) {
            shoulderPivot.position = SCNVector3(SCNFloat(sideX), SCNFloat(shoulderY), SCNFloat(shoulderZ))
            let targetY = rig.hoodPosition.y - aeroFactor * 0.08
            let targetZ = rig.hoodPosition.z - aeroFactor * 0.02

            let dy = targetY - shoulderY
            let dz = targetZ - shoulderZ
            let l1 = rig.upperArmLength
            let l2 = rig.forearmLength
            let dist = max(0.16, min(l1 + l2 - 0.01, sqrt(dy * dy + dz * dz)))

            let cosElbow = max(-1.0, min(1.0, (l1 * l1 + l2 * l2 - dist * dist) / (2.0 * l1 * l2)))
            let elbowBend = Double.pi - acos(cosElbow) // > 0 bends forearm forward (-Z) toward hoods

            let cosShoulderOffset = max(-1.0, min(1.0, (l1 * l1 + dist * dist - l2 * l2) / (2.0 * l1 * dist)))
            let shoulderOffset = acos(cosShoulderOffset)

            // Angle from straight down (-Y) toward forward (-Z): positive = forward
            let targetAngleFromDown = atan2(-dz, -dy)
            // Elbow sits naturally slightly BELOW/BEHIND the shoulder-to-hood line:
            let upperArmAngle = targetAngleFromDown - shoulderOffset

            // Positive X rotation swings -Y forward (-Z)
            shoulderPivot.eulerAngles = SCNVector3(SCNFloat(upperArmAngle), SCNFloat(0), SCNFloat(0))
            elbowPivot.eulerAngles = SCNVector3(SCNFloat(elbowBend), SCNFloat(0), SCNFloat(0))
        }
        updateArmIK(sideX: -0.20, shoulderPivot: rig.leftShoulderPivot, elbowPivot: rig.leftElbowPivot)
        updateArmIK(sideX: 0.20, shoulderPivot: rig.rightShoulderPivot, elbowPivot: rig.rightElbowPivot)

        // Exact 2-link planar Leg IK in rig.root (Y, Z) plane — knees ALWAYS point forward (-Z) and shoes stay locked on pedals!
        func updateLegIK(sideX: Double, phase: Double, thighPivot: SCNNode, calfPivot: SCNNode, footNode: SCNNode) {
            let hipAnchorY = hipY - 0.02
            let hipAnchorZ = hipZ - 0.02
            thighPivot.position = SCNVector3(SCNFloat(sideX), SCNFloat(hipAnchorY), SCNFloat(hipAnchorZ))

            // Pedal coordinates match rig.crankPivot rotated by +crankAngle around +X
            let pedalY = rig.bbPosition.y - cos(phase) * rig.crankRadius
            let pedalZ = rig.bbPosition.z - sin(phase) * rig.crankRadius

            let dy = pedalY - hipAnchorY
            let dz = pedalZ - hipAnchorZ
            let l1 = rig.thighLength
            let l2 = rig.calfLength
            let dist = max(0.22, min(l1 + l2 - 0.015, sqrt(dy * dy + dz * dz)))

            let cosKnee = max(-1.0, min(1.0, (l1 * l1 + l2 * l2 - dist * dist) / (2.0 * l1 * l2)))
            let calfBend = Double.pi - acos(cosKnee) // > 0

            let cosHipOffset = max(-1.0, min(1.0, (l1 * l1 + dist * dist - l2 * l2) / (2.0 * l1 * dist)))
            let hipOffset = acos(cosHipOffset)

            // Angle from straight down (-Y) toward forward (-Z)
            let targetAngleFromDown = atan2(-dz, -dy)
            // Knee points FORWARD (-Z), so thigh angle is MORE positive than straight line to pedal!
            let thighForwardAngle = targetAngleFromDown + hipOffset

            // Positive X swings -Y forward (-Z); negative X bends calf backward (+Z) to the pedal!
            thighPivot.eulerAngles = SCNVector3(SCNFloat(thighForwardAngle), SCNFloat(0), SCNFloat(0))
            calfPivot.eulerAngles = SCNVector3(SCNFloat(-calfBend), SCNFloat(0), SCNFloat(0))
            // Keep cycling shoe horizontal on the pedal
            footNode.eulerAngles = SCNVector3(SCNFloat(-(thighForwardAngle - calfBend) + 0.08), SCNFloat(0), SCNFloat(0))
        }

        updateLegIK(sideX: -0.125, phase: crankAngle, thighPivot: rig.leftThighPivot, calfPivot: rig.leftCalfPivot, footNode: rig.leftFootNode)
        updateLegIK(sideX: 0.125, phase: crankAngle + .pi, thighPivot: rig.rightThighPivot, calfPivot: rig.rightCalfPivot, footNode: rig.rightFootNode)

        rig.tailLightMaterial.diffuse.contents = zoneColor
        rig.tailLightMaterial.emission.contents = zoneColor
    }
}
