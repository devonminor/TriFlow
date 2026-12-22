import Foundation

/// Standard Bluetooth SIG and open cycling protocol UUID strings.
public enum BLEUUIDs {
    // MARK: - Fitness Machine Service (FTMS — Wahoo KICKR CORE II)
    public static let ftmsService = "1826"
    public static let ftmsFeature = "2ACC"
    public static let ftmsIndoorBikeData = "2AD2"
    public static let ftmsSupportedPowerRange = "2AD8"
    public static let ftmsControlPoint = "2AD9"
    public static let ftmsStatus = "2ADA"

    // MARK: - Cycling Power Service (CPS fallback / power meter)
    public static let cyclingPowerService = "1818"
    public static let cyclingPowerMeasurement = "2A63"

    // MARK: - Heart Rate Service (Polar H10)
    public static let heartRateService = "180D"
    public static let heartRateMeasurement = "2A37"

    // MARK: - Battery Service
    public static let batteryService = "180F"
    public static let batteryLevel = "2A19"

    // MARK: - OpenBikeControl (MIT Open Standard — BLE shifters & BikeControl bridge)
    public static let openBikeControlService = "D273F680-D548-419D-B9D1-FA0472345229"
    public static let openBikeControlButtonState = "D273F681-D548-419D-B9D1-FA0472345229"
    public static let openBikeControlHaptic = "D273F682-D548-419D-B9D1-FA0472345229"
    public static let openBikeControlAppInfo = "D273F683-D548-419D-B9D1-FA0472345229"

    // MARK: - Zwift Click / Play / Ride Controller Service
    public static let zwiftServiceLegacy = "00000001-19CA-4651-86E5-FA29DCDD09D1"
    public static let zwiftServiceShort = "FC82"
    public static let zwiftAsyncChar = "00000002-19CA-4651-86E5-FA29DCDD09D1"
    public static let zwiftSyncRXChar = "00000003-19CA-4651-86E5-FA29DCDD09D1"
    public static let zwiftSyncTXChar = "00000004-19CA-4651-86E5-FA29DCDD09D1"
    public static let zwiftManufacturerID: UInt16 = 0x094A
}

/// Logical hardware role for paired BLE peripherals.
public enum SensorRole: String, Codable, CaseIterable, Identifiable, Sendable {
    case smartTrainer
    case heartRateStrap
    case shifterController

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .smartTrainer: return "Smart Trainer"
        case .heartRateStrap: return "Heart Rate Strap"
        case .shifterController: return "Shifter / Controller"
        }
    }
}

/// High-level controller action produced by OpenBikeControl, Zwift Click, keyboard, or touch paddles.
public enum ControllerAction: Equatable, Sendable {
    case shiftUp
    case shiftDown
    case setGear(Int)
    case increaseIntensity
    case decreaseIntensity
    case toggleERGMode
    case pauseOrResume
    case nextInterval
    case previousInterval
}
