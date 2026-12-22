import Foundation

/// MIT OpenBikeControl v1 BLE protocol encoder/decoder (`d273f680-d548-419d-b9d1-fa0472345229`).
/// Enables plug-and-play support for OpenBikeControl controllers and bridge apps (like BikeControl)
/// alongside zwo-trainer, OpenRadlr, and REZVIVO.
public enum OpenBikeControlCodec {
    public enum MessageType: UInt8 {
        case buttonState = 0x01
        case deviceStatus = 0x02
        case hapticFeedback = 0x03
        case appInformation = 0x04
    }

    /// Standard OpenBikeControl button IDs.
    public enum ButtonID: UInt8, CaseIterable, Sendable {
        case shiftUp = 0x01
        case shiftDown = 0x02
        case gearSet = 0x03
        case select = 0x14
        case increaseDifficulty = 0x30
        case decreaseDifficulty = 0x31
        case skipInterval = 0x32
        case pause = 0x33
        case resume = 0x34
        case previousInterval = 0x36
        case changeMode = 0x38
    }

    /// Encodes the App Information write (`0x04`) sent after connecting so controllers know TriFlow's capabilities.
    public static func encodeAppInfo(appID: String = "triflow", version: String = "1.0.0") -> Data {
        let idBytes = Array(appID.utf8.prefix(32))
        let verBytes = Array(version.utf8.prefix(32))
        let supportedButtons: [UInt8] = ButtonID.allCases.map(\.rawValue)

        var data = Data([MessageType.appInformation.rawValue, 0x01])
        data.append(UInt8(idBytes.count))
        data.append(contentsOf: idBytes)
        data.append(UInt8(verBytes.count))
        data.append(contentsOf: verBytes)
        data.append(UInt8(supportedButtons.count))
        data.append(contentsOf: supportedButtons)
        return data
    }

    /// Decodes a Button State notification (`0x01`) into prioritized TriFlow controller actions.
    /// Per OpenBikeControl spec: a single physical press may carry multiple actions (e.g. ShiftUp + IncreaseDifficulty);
    /// context (`isERGMode`) selects the single best action so one click never double-fires.
    public static func decodeButtonState(_ data: Data, isERGMode: Bool) -> [ControllerAction] {
        guard data.count >= 3, data[0] == MessageType.buttonState.rawValue else { return [] }
        let bytes = [UInt8](data)

        var pairs: [(UInt8, UInt8)] = []
        var idx = 1
        while idx + 1 < bytes.count {
            pairs.append((bytes[idx], bytes[idx + 1]))
            idx += 2
        }

        // Check for multi-action bundle first (same precedence strategy as zwo-trainer)
        let activeIDs = Set(pairs.filter { $0.1 != 0x00 }.map(\.0))
        if activeIDs.isEmpty { return [] }

        // Direct gear index (0x03): value 0x02...0xFF -> gear (value - 1)
        if let direct = pairs.first(where: { $0.0 == ButtonID.gearSet.rawValue && $0.1 >= 0x02 }) {
            return [.setGear(Int(direct.1) - 1)]
        }

        if isERGMode {
            if activeIDs.contains(ButtonID.increaseDifficulty.rawValue) || activeIDs.contains(ButtonID.shiftUp.rawValue) {
                return [.increaseIntensity]
            }
            if activeIDs.contains(ButtonID.decreaseDifficulty.rawValue) || activeIDs.contains(ButtonID.shiftDown.rawValue) {
                return [.decreaseIntensity]
            }
        } else {
            if activeIDs.contains(ButtonID.shiftUp.rawValue) { return [.shiftUp] }
            if activeIDs.contains(ButtonID.shiftDown.rawValue) { return [.shiftDown] }
            if activeIDs.contains(ButtonID.increaseDifficulty.rawValue) { return [.increaseIntensity] }
            if activeIDs.contains(ButtonID.decreaseDifficulty.rawValue) { return [.decreaseIntensity] }
        }

        var actions: [ControllerAction] = []
        if activeIDs.contains(ButtonID.changeMode.rawValue) { actions.append(.toggleERGMode) }
        if activeIDs.contains(ButtonID.pause.rawValue) || activeIDs.contains(ButtonID.resume.rawValue) || activeIDs.contains(ButtonID.select.rawValue) {
            actions.append(.pauseOrResume)
        }
        if activeIDs.contains(ButtonID.skipInterval.rawValue) { actions.append(.nextInterval) }
        if activeIDs.contains(ButtonID.previousInterval.rawValue) { actions.append(.previousInterval) }
        return actions
    }
}
