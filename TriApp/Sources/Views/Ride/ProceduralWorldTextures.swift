import Foundation
import CoreGraphics
import SceneKit
import TriCore

/// Generates crisp, tileable procedural PBR textures (asphalt aggregate, grass/meadows, rock faces,
/// architectural building facades, shimmering lake water, wood bark, soft ground shadows, and sky dome gradients)
/// on-device via CoreGraphics so both iOS and macOS render rich, realistic surfaces with zero external image bloat.
public enum ProceduralWorldTextures {
    private final class TextureCache: @unchecked Sendable {
        private let lock = NSLock()
        private var storage: [String: CGImage] = [:]

        func get(_ key: String) -> CGImage? {
            lock.lock()
            defer { lock.unlock() }
            return storage[key]
        }

        func set(_ key: String, image: CGImage) {
            lock.lock()
            storage[key] = image
            lock.unlock()
        }
    }

    private static let cache = TextureCache()

    private static func cached(_ key: String, width: Int, height: Int, draw: (CGContext, Int, Int) -> Void) -> CGImage? {
        if let existing = cache.get(key) {
            return existing
        }

        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue
        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        ) else {
            return nil
        }

        draw(ctx, width, height)
        guard let img = ctx.makeImage() else { return nil }

        cache.set(key, image: img)
        return img
    }

    // Deterministic fast PRNG for clean repeatable surface grain
    private struct SeededRNG {
        var state: UInt64
        mutating func nextUnit() -> CGFloat {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return CGFloat((state >> 33) & 0xFFFF) / 65535.0
        }
    }

    // MARK: - Asphalt Road Texture

    public static func asphaltDiffuse() -> CGImage? {
        cached("asphalt_diffuse", width: 256, height: 256) { ctx, w, h in
            ctx.setFillColor(red: 0.16, green: 0.17, blue: 0.19, alpha: 1.0)
            ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))

            // Subtle worn tire tracks along left & right lanes
            for trackX in [CGFloat(w) * 0.28, CGFloat(w) * 0.72] {
                ctx.setFillColor(red: 0.12, green: 0.13, blue: 0.15, alpha: 0.45)
                ctx.fill(CGRect(x: trackX - 24, y: 0, width: 48, height: CGFloat(h)))
            }

            // Mineral aggregate speckle
            var rng = SeededRNG(state: 0xA5FA17)
            for _ in 0..<4200 {
                let x = rng.nextUnit() * CGFloat(w)
                let y = rng.nextUnit() * CGFloat(h)
                let lum = 0.10 + rng.nextUnit() * 0.18
                let size = 1.0 + rng.nextUnit() * 2.0
                ctx.setFillColor(red: lum, green: lum + 0.005, blue: lum + 0.012, alpha: 0.75)
                ctx.fill(CGRect(x: x, y: y, width: size, height: size))
            }

            // Subtle fine tar seam lines
            ctx.setStrokeColor(red: 0.09, green: 0.09, blue: 0.10, alpha: 0.45)
            ctx.setLineWidth(1.2)
            ctx.move(to: CGPoint(x: 0, y: 86))
            ctx.addLine(to: CGPoint(x: w, y: 92))
            ctx.strokePath()
        }
    }

    // MARK: - Grass / Meadow / Desert Ground Texture

    public static func terrainDiffuse(for theme: VirtualWorldTheme) -> CGImage? {
        cached("terrain_\(theme.rawValue)", width: 256, height: 256) { ctx, w, h in
            var rng = SeededRNG(state: UInt64(abs(theme.rawValue.hashValue)) ^ 0x9E3779B9)

            let base: (r: CGFloat, g: CGFloat, b: CGFloat)
            switch theme {
            case .coastalIsland: base = (0.16, 0.44, 0.21)
            case .alpineCol:     base = (0.20, 0.38, 0.22)
            case .desertCanyon:  base = (0.68, 0.37, 0.21)
            case .sunsetVelodrome: base = (0.17, 0.34, 0.20)
            }
            ctx.setFillColor(red: base.r, green: base.g, blue: base.b, alpha: 1.0)
            ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))

            // Organic mottled meadow / earth patches
            for _ in 0..<180 {
                let x = rng.nextUnit() * CGFloat(w)
                let y = rng.nextUnit() * CGFloat(h)
                let rad = 10.0 + rng.nextUnit() * 24.0
                let shift = (rng.nextUnit() - 0.5) * 0.12
                ctx.setFillColor(
                    red: max(0, min(1, base.r + shift)),
                    green: max(0, min(1, base.g + shift * 1.3)),
                    blue: max(0, min(1, base.b + shift * 0.6)),
                    alpha: 0.28
                )
                ctx.fillEllipse(in: CGRect(x: x - rad, y: y - rad, width: rad * 2, height: rad * 2))
            }

            // Crisp grass blades or desert pebbles
            let count = theme == .desertCanyon ? 1400 : 2800
            for _ in 0..<count {
                let x = rng.nextUnit() * CGFloat(w)
                let y = rng.nextUnit() * CGFloat(h)
                if theme == .desertCanyon {
                    let s = 1.5 + rng.nextUnit() * 3.0
                    let shade = 0.45 + rng.nextUnit() * 0.32
                    ctx.setFillColor(red: shade, green: shade * 0.55, blue: shade * 0.32, alpha: 0.65)
                    ctx.fillEllipse(in: CGRect(x: x, y: y, width: s, height: s * 0.7))
                } else {
                    let bladeH = 4.0 + rng.nextUnit() * 7.0
                    let bright = 0.08 + rng.nextUnit() * 0.22
                    ctx.setStrokeColor(red: base.r + bright * 0.6, green: min(1.0, base.g + bright), blue: base.b + bright * 0.2, alpha: 0.65)
                    ctx.setLineWidth(1.1)
                    ctx.move(to: CGPoint(x: x, y: y))
                    ctx.addLine(to: CGPoint(x: x + (rng.nextUnit() - 0.5) * 3.0, y: y - bladeH))
                    ctx.strokePath()
                }
            }

            // Subtle wildflowers on meadows
            if theme != .desertCanyon {
                for _ in 0..<32 {
                    let x = rng.nextUnit() * CGFloat(w)
                    let y = rng.nextUnit() * CGFloat(h)
                    let isYellow = rng.nextUnit() > 0.45
                    ctx.setFillColor(
                        red: isYellow ? 0.98 : 0.96,
                        green: isYellow ? 0.88 : 0.96,
                        blue: isYellow ? 0.32 : 0.92,
                        alpha: 0.72
                    )
                    ctx.fillEllipse(in: CGRect(x: x, y: y, width: 2.5, height: 2.5))
                }
            }
        }
    }

    // MARK: - Striated Rock & Cliff Texture

    public static func rockDiffuse(for theme: VirtualWorldTheme) -> CGImage? {
        cached("rock_\(theme.rawValue)", width: 256, height: 256) { ctx, w, h in
            let isRed = (theme == .desertCanyon)
            ctx.setFillColor(
                red: isRed ? 0.66 : 0.42,
                green: isRed ? 0.32 : 0.43,
                blue: isRed ? 0.20 : 0.46,
                alpha: 1.0
            )
            ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))

            var rng = SeededRNG(state: 0x570AE123)
            // Horizontal geological strata bands
            for y in stride(from: 0, to: h, by: 6) {
                let delta = (rng.nextUnit() - 0.5) * 0.18
                ctx.setFillColor(
                    red: max(0, min(1, (isRed ? 0.64 : 0.40) + delta)),
                    green: max(0, min(1, (isRed ? 0.31 : 0.42) + delta * 0.8)),
                    blue: max(0, min(1, (isRed ? 0.19 : 0.45) + delta * 0.8)),
                    alpha: 0.55
                )
                ctx.fill(CGRect(x: 0, y: CGFloat(y), width: CGFloat(w), height: 4.0 + rng.nextUnit() * 5.0))
            }

            // Cracks & mineral grit
            for _ in 0..<1800 {
                let x = rng.nextUnit() * CGFloat(w)
                let y = rng.nextUnit() * CGFloat(h)
                let s = 1.0 + rng.nextUnit() * 2.5
                let dark = rng.nextUnit() * 0.25
                ctx.setFillColor(red: dark, green: dark, blue: dark, alpha: 0.35)
                ctx.fill(CGRect(x: x, y: y, width: s, height: s))
            }
        }
    }

    // MARK: - Shimmering Lake / Ocean Water Texture

    public static func waterDiffuse() -> CGImage? {
        cached("water_diffuse", width: 256, height: 256) { ctx, w, h in
            ctx.setFillColor(red: 0.08, green: 0.38, blue: 0.62, alpha: 0.94)
            ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))

            var rng = SeededRNG(state: 0x1A4E55)
            // Soft deep water currents
            for _ in 0..<90 {
                let x = rng.nextUnit() * CGFloat(w)
                let y = rng.nextUnit() * CGFloat(h)
                let rw = 26.0 + rng.nextUnit() * 44.0
                let rh = 6.0 + rng.nextUnit() * 12.0
                ctx.setFillColor(red: 0.05, green: 0.28, blue: 0.50, alpha: 0.35)
                ctx.fillEllipse(in: CGRect(x: x - rw / 2, y: y - rh / 2, width: rw, height: rh))
            }

            // Sunlit ripple glints
            for _ in 0..<260 {
                let x = rng.nextUnit() * CGFloat(w)
                let y = rng.nextUnit() * CGFloat(h)
                let rw = 6.0 + rng.nextUnit() * 18.0
                ctx.setStrokeColor(red: 0.62, green: 0.88, blue: 1.0, alpha: 0.42)
                ctx.setLineWidth(1.4)
                ctx.move(to: CGPoint(x: x, y: y))
                ctx.addLine(to: CGPoint(x: x + rw, y: y + (rng.nextUnit() - 0.5) * 2.0))
                ctx.strokePath()
            }
        }
    }

    // MARK: - Architectural Building Facade Textures (Day & Glowing Night Windows)

    public static func buildingFacade(style: OSMBuildingStyle, nightMode: Bool) -> CGImage? {
        let key = "facade_\(style.rawValue)_\(nightMode ? "n" : "d")"
        return cached(key, width: 256, height: 256) { ctx, w, h in
            var rng = SeededRNG(state: UInt64(abs(key.hashValue)) ^ 0xB1D6123)

            // Wall base color
            switch style {
            case .brick:
                ctx.setFillColor(red: 0.54, green: 0.30, blue: 0.24, alpha: 1.0)
            case .glass:
                ctx.setFillColor(red: 0.22, green: 0.30, blue: 0.38, alpha: 1.0)
            case .stone:
                ctx.setFillColor(red: 0.68, green: 0.65, blue: 0.58, alpha: 1.0)
            case .chalet:
                ctx.setFillColor(red: 0.52, green: 0.36, blue: 0.23, alpha: 1.0)
            }
            ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))

            // Subtle masonry / horizontal clapboard lines
            for y in stride(from: 0, to: h, by: style == .chalet ? 8 : 12) {
                ctx.setFillColor(red: 0, green: 0, blue: 0, alpha: 0.08)
                ctx.fill(CGRect(x: 0, y: CGFloat(y), width: CGFloat(w), height: 1.5))
            }

            // Window grid (4 columns x 5 floors per tile)
            let cols = style == .glass ? 6 : 4
            let rows = 5
            let cellW = CGFloat(w) / CGFloat(cols)
            let cellH = CGFloat(h) / CGFloat(rows)
            let padX: CGFloat = style == .glass ? 3.5 : 10.0
            let padY: CGFloat = style == .glass ? 5.0 : 9.0

            for r in 0..<rows {
                for c in 0..<cols {
                    let wx = CGFloat(c) * cellW + padX
                    let wy = CGFloat(r) * cellH + padY
                    let ww = cellW - padX * 2
                    let wh = cellH - padY * 2

                    // Window frame/sill
                    ctx.setFillColor(red: 0.18, green: 0.19, blue: 0.22, alpha: 0.85)
                    ctx.fill(CGRect(x: wx - 2, y: wy - 2, width: ww + 4, height: wh + 4))

                    let lit = nightMode && rng.nextUnit() > 0.38
                    if lit {
                        let warm = 0.84 + rng.nextUnit() * 0.16
                        ctx.setFillColor(red: warm, green: warm * 0.84, blue: 0.50, alpha: 1.0)
                    } else if style == .glass {
                        ctx.setFillColor(red: 0.34, green: 0.54, blue: 0.72, alpha: 0.95)
                    } else {
                        ctx.setFillColor(red: 0.18, green: 0.27, blue: 0.38, alpha: 0.95)
                    }
                    ctx.fill(CGRect(x: wx, y: wy, width: ww, height: wh))

                    // Diagonal sky reflection highlight
                    if !lit {
                        ctx.setFillColor(red: 0.80, green: 0.90, blue: 1.0, alpha: 0.18)
                        ctx.fill(CGRect(x: wx + 2, y: wy + 2, width: ww * 0.45, height: wh * 0.45))
                    }
                }
            }
        }
    }

    // MARK: - Tree Bark & Dappled Leaf Canopy

    public static func barkDiffuse() -> CGImage? {
        cached("bark_diffuse", width: 128, height: 128) { ctx, w, h in
            ctx.setFillColor(red: 0.34, green: 0.24, blue: 0.15, alpha: 1.0)
            ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
            var rng = SeededRNG(state: 0xBA8411)
            for _ in 0..<240 {
                let x = rng.nextUnit() * CGFloat(w)
                let y = rng.nextUnit() * CGFloat(h)
                let bh = 12.0 + rng.nextUnit() * 28.0
                let shade = 0.14 + rng.nextUnit() * 0.18
                ctx.setFillColor(red: shade * 1.4, green: shade, blue: shade * 0.65, alpha: 0.65)
                ctx.fill(CGRect(x: x, y: y, width: 2.2, height: bh))
            }
        }
    }

    public static func foliageDiffuse(variant: Int) -> CGImage? {
        cached("foliage_\(variant)", width: 128, height: 128) { ctx, w, h in
            let palettes: [(CGFloat, CGFloat, CGFloat)] = [
                (0.14, 0.44, 0.20), // lush oak green
                (0.10, 0.34, 0.18), // deep pine spruce
                (0.24, 0.50, 0.20), // bright park birch
                (0.68, 0.36, 0.14)  // warm autumn maple accent
            ]
            let p = palettes[abs(variant) % palettes.count]
            ctx.setFillColor(red: p.0, green: p.1, blue: p.2, alpha: 1.0)
            ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))

            var rng = SeededRNG(state: UInt64(variant + 17) * 0x1F2E3D)
            for _ in 0..<420 {
                let x = rng.nextUnit() * CGFloat(w)
                let y = rng.nextUnit() * CGFloat(h)
                let rad = 3.0 + rng.nextUnit() * 7.0
                let delta = (rng.nextUnit() - 0.45) * 0.22
                ctx.setFillColor(
                    red: max(0, min(1, p.0 + delta * 0.7)),
                    green: max(0, min(1, p.1 + delta)),
                    blue: max(0, min(1, p.2 + delta * 0.4)),
                    alpha: 0.78
                )
                ctx.fillEllipse(in: CGRect(x: x - rad, y: y - rad, width: rad * 2, height: rad * 2))
            }
        }
    }

    // MARK: - Soft Radial Ground Shadow Blob

    public static func groundShadowBlob() -> CGImage? {
        cached("ground_shadow", width: 128, height: 128) { ctx, w, h in
            let colors = [
                CGColor(red: 0, green: 0, blue: 0, alpha: 0.52),
                CGColor(red: 0, green: 0, blue: 0, alpha: 0.18),
                CGColor(red: 0, green: 0, blue: 0, alpha: 0.0)
            ] as CFArray
            let locs: [CGFloat] = [0.0, 0.55, 1.0]
            if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: locs) {
                let center = CGPoint(x: CGFloat(w) / 2, y: CGFloat(h) / 2)
                ctx.drawRadialGradient(grad, startCenter: center, startRadius: 4, endCenter: center, endRadius: CGFloat(w) / 2, options: [])
            }
        }
    }

    // MARK: - Atmospheric Gradient Sky Texture

    public static func skyGradient(theme: VirtualWorldTheme, lighting: VirtualLightingMode) -> CGImage? {
        let key = "sky_\(theme.rawValue)_\(lighting.rawValue)"
        return cached(key, width: 64, height: 256) { ctx, w, h in
            let stops: [(CGFloat, CGFloat, CGFloat)]
            switch lighting {
            case .daylight:
                switch theme {
                case .coastalIsland:
                    stops = [(0.10, 0.36, 0.76), (0.34, 0.64, 0.92), (0.76, 0.88, 0.96)]
                case .alpineCol:
                    stops = [(0.08, 0.24, 0.58), (0.28, 0.52, 0.82), (0.72, 0.82, 0.92)]
                case .desertCanyon:
                    stops = [(0.18, 0.40, 0.70), (0.68, 0.56, 0.44), (0.94, 0.68, 0.44)]
                case .sunsetVelodrome:
                    stops = [(0.12, 0.20, 0.48), (0.48, 0.34, 0.52), (0.92, 0.56, 0.38)]
                }
            case .goldenHour:
                stops = [(0.14, 0.18, 0.42), (0.74, 0.36, 0.28), (0.98, 0.72, 0.36)]
            case .eveningLights:
                stops = [(0.02, 0.04, 0.11), (0.06, 0.10, 0.24), (0.14, 0.20, 0.36)]
            case .powerGlow:
                stops = [(0.03, 0.02, 0.10), (0.08, 0.06, 0.22), (0.16, 0.12, 0.34)]
            }

            let cgColors = stops.map { CGColor(red: $0.0, green: $0.1, blue: $0.2, alpha: 1.0) } as CFArray
            let locations: [CGFloat] = [0.0, 0.52, 1.0]
            if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: cgColors, locations: locations) {
                // CoreGraphics y=0 is bottom (horizon), y=h is top (zenith)
                ctx.drawLinearGradient(
                    grad,
                    start: CGPoint(x: 0, y: CGFloat(h)),
                    end: CGPoint(x: 0, y: 0),
                    options: []
                )
            }

            // Subtle twinkling stars in Evening / Power Glow skies
            if lighting == .eveningLights || lighting == .powerGlow {
                var rng = SeededRNG(state: 0x57A855)
                for _ in 0..<45 {
                    let x = rng.nextUnit() * CGFloat(w)
                    let y = CGFloat(h) * (0.52 + rng.nextUnit() * 0.46)
                    let a = 0.35 + rng.nextUnit() * 0.60
                    ctx.setFillColor(red: 1, green: 1, blue: 1, alpha: a)
                    ctx.fill(CGRect(x: x, y: y, width: 1.5, height: 1.5))
                }
            }
        }
    }
}
