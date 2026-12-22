import Foundation

/// Lightweight BLE frame decoder & handshake helper for Zwift Click v1/v2 controllers.
/// Note: Newer Zwift Click v2 firmware enforces a 24h asymmetric unlock via the Zwift app;
/// for 100% lock-free shifting on Click v2, users can also bridge via OpenBikeControl (`BikeControl`).
public struct ZwiftClickDecoder: Sendable {
    public static let rideOnHandshake = Data("RideOn".utf8)
    public static let activationFrames: [Data] = [
        Data("RideOn".utf8) + Data([0x02, 0x03]),
        Data([0x00, 0x08, 0x00]),
        Data([0x00, 0x08, 0x10])
    ]

    // Active-low bitmap bits for Zwift Click / Play protobuf field 1
    private static let bitUp: UInt32 = 0x0002
    private static let bitDown: UInt32 = 0x0008
    private static let bitLeft: UInt32 = 0x0001
    private static let bitRight: UInt32 = 0x0004
    private static let bitA: UInt32 = 0x0010
    private static let bitZ: UInt32 = 0x0080
    private static let bitMinus: UInt32 = 0x0100
    private static let bitPlus: UInt32 = 0x1000

    private var previousPressedMask: UInt32 = 0

    public init() {}

    /// Decodes a `0x23` Zwift controller notification frame and emits edge-triggered button-down actions.
    public mutating func decodeNotification(_ data: Data, isERGMode: Bool) -> [ControllerAction] {
        let bytes = [UInt8](data)
        guard bytes.count >= 3, bytes[0] == 0x23 else { return [] }

        // Parse protobuf field 1 (key 0x08, varint) — active-low bitmap (0 = pressed)
        guard bytes[1] == 0x08 else { return [] }
        var bitmap: UInt32 = 0
        var shift: UInt32 = 0
        var idx = 2
        while idx < bytes.count && shift < 32 {
            let b = bytes[idx]
            bitmap |= UInt32(b & 0x7F) << shift
            idx += 1
            if (b & 0x80) == 0 { break }
            shift += 7
        }

        // Convert active-low bits in known mask into active-high pressed mask
        let knownBits: UInt32 = Self.bitUp | Self.bitDown | Self.bitLeft | Self.bitRight
            | Self.bitA | Self.bitZ | Self.bitMinus | Self.bitPlus
        let pressedMask = (~bitmap) & knownBits
        let newlyPressed = pressedMask & ~previousPressedMask
        previousPressedMask = pressedMask

        guard newlyPressed != 0 else { return [] }

        var actions: [ControllerAction] = []
        if (newlyPressed & Self.bitPlus) != 0 {
            actions.append(isERGMode ? .increaseIntensity : .shiftUp)
        }
        if (newlyPressed & Self.bitMinus) != 0 {
            actions.append(isERGMode ? .decreaseIntensity : .shiftDown)
        }
        if (newlyPressed & Self.bitUp) != 0 { actions.append(.increaseIntensity) }
        if (newlyPressed & Self.bitDown) != 0 { actions.append(.decreaseIntensity) }
        if (newlyPressed & Self.bitRight) != 0 { actions.append(.nextInterval) }
        if (newlyPressed & Self.bitLeft) != 0 { actions.append(.previousInterval) }
        if (newlyPressed & Self.bitA) != 0 { actions.append(.pauseOrResume) }
        if (newlyPressed & Self.bitZ) != 0 { actions.append(.toggleERGMode) }
        return actions
    }
}
