import Foundation

/// Decoded snapshot from Bluetooth SIG FTMS Indoor Bike Data characteristic (`0x2AD2`).
public struct FTMSIndoorBikeData: Equatable, Sendable {
    public var instantaneousSpeedMPS: Double?
    public var instantaneousCadenceRPM: Double?
    public var totalDistanceMeters: Double?
    public var resistanceLevel: Int16?
    public var instantaneousPowerWatts: Int?
    public var heartRateBPM: Int?

    public init(
        instantaneousSpeedMPS: Double? = nil,
        instantaneousCadenceRPM: Double? = nil,
        totalDistanceMeters: Double? = nil,
        resistanceLevel: Int16? = nil,
        instantaneousPowerWatts: Int? = nil,
        heartRateBPM: Int? = nil
    ) {
        self.instantaneousSpeedMPS = instantaneousSpeedMPS
        self.instantaneousCadenceRPM = instantaneousCadenceRPM
        self.totalDistanceMeters = totalDistanceMeters
        self.resistanceLevel = resistanceLevel
        self.instantaneousPowerWatts = instantaneousPowerWatts
        self.heartRateBPM = heartRateBPM
    }
}

/// Decoded FTMS Control Point (`0x2AD9`) indication response (`0x80`).
public struct FTMSControlResponse: Equatable, Sendable {
    public enum ResultCode: UInt8, Sendable {
        case success = 0x01
        case opCodeNotSupported = 0x02
        case invalidParameter = 0x03
        case operationFailed = 0x04
        case controlNotPermitted = 0x05
    }

    public var requestOpCode: UInt8
    public var resultCode: ResultCode
}

/// Pure-Swift Bluetooth SIG FTMS v1.0 binary encoder & decoder for Wahoo KICKR CORE II and all FTMS trainers.
public enum FTMSCodec {
    // MARK: - Control Point OpCodes (`0x2AD9`)
    public enum OpCode: UInt8, Sendable {
        case requestControl = 0x00
        case reset = 0x01
        case setTargetResistanceLevel = 0x04
        case setTargetPower = 0x05
        case startOrResume = 0x07
        case stopOrPause = 0x08
        case setIndoorBikeSimulationParameters = 0x11
        case setWheelCircumference = 0x12
        case responseCode = 0x80
    }

    // MARK: - Command Encoders

    /// Request trainer control (must be sent and acknowledged before ERG/SIM commands).
    public static func encodeRequestControl() -> Data {
        Data([OpCode.requestControl.rawValue])
    }

    /// Start or resume training session on the FTMS trainer.
    public static func encodeStartOrResume() -> Data {
        Data([OpCode.startOrResume.rawValue])
    }

    /// Stop (`0x01`) or pause (`0x02`) the trainer, releasing ERG hold.
    public static func encodeStopOrPause(stop: Bool) -> Data {
        Data([OpCode.stopOrPause.rawValue, stop ? 0x01 : 0x02])
    }

    /// ERG Mode: Set Target Power in watts (`sint16`, 1 W resolution, clamped to KICKR CORE II 0...1800 W).
    public static func encodeSetTargetPower(watts: Int) -> Data {
        let clamped = Int16(max(0, min(1800, watts)))
        var le = clamped.littleEndian
        var data = Data([OpCode.setTargetPower.rawValue])
        withUnsafeBytes(of: &le) { data.append(contentsOf: $0) }
        return data
    }

    /// Resistance / Free-Ride Mode: Set Target Resistance Level (`uint8`, 0.1 unit resolution; 0...100% -> 0...100).
    public static func encodeSetTargetResistance(percent: Double) -> Data {
        let clamped = UInt8(max(0, min(100, (percent).rounded())))
        return Data([OpCode.setTargetResistanceLevel.rawValue, clamped])
    }

    /// SIM Mode: Set Indoor Bike Simulation Parameters (`0x11`).
    /// - Parameters:
    ///   - windSpeedMPS: Headwind (+)/tailwind (-) in m/s (`sint16`, 0.001 m/s resolution).
    ///   - gradePercent: Road gradient in % (`sint16`, 0.01% resolution; KICKR CORE II supports -10% to +16%).
    ///   - crr: Coefficient of rolling resistance (`uint8`, 0.0001 resolution; road tire default 0.0040 -> 40).
    ///   - cw: Wind resistance coefficient kg/m (`uint8`, 0.01 resolution; road cyclist default 0.51 -> 51).
    public static func encodeIndoorBikeSimulation(
        windSpeedMPS: Double = 0.0,
        gradePercent: Double,
        crr: Double = 0.0040,
        cw: Double = 0.51
    ) -> Data {
        let clampedGrade = max(-10.0, min(16.0, gradePercent))
        let windRaw = Int16(max(-32768, min(32767, Int((windSpeedMPS * 1000.0).rounded()))))
        let gradeRaw = Int16(max(-32768, min(32767, Int((clampedGrade * 100.0).rounded()))))
        let crrRaw = UInt8(max(0, min(255, Int((crr * 10000.0).rounded()))))
        let cwRaw = UInt8(max(0, min(255, Int((cw * 100.0).rounded()))))

        var windLE = windRaw.littleEndian
        var gradeLE = gradeRaw.littleEndian

        var data = Data([OpCode.setIndoorBikeSimulationParameters.rawValue])
        withUnsafeBytes(of: &windLE) { data.append(contentsOf: $0) }
        withUnsafeBytes(of: &gradeLE) { data.append(contentsOf: $0) }
        data.append(crrRaw)
        data.append(cwRaw)
        return data
    }

    // MARK: - Telemetry Decoders

    /// Decodes FTMS Indoor Bike Data (`0x2AD2`) according to Bluetooth SIG FTMS v1.0 Section 4.9.
    public static func decodeIndoorBikeData(_ data: Data) -> FTMSIndoorBikeData? {
        guard data.count >= 2 else { return nil }
        let bytes = [UInt8](data)
        let flags = UInt16(bytes[0]) | (UInt16(bytes[1]) << 8)
        var offset = 2
        var result = FTMSIndoorBikeData()

        // Bit 0: More Data (0 = Instantaneous Speed IS present; uint16, 0.01 km/h)
        if (flags & (1 << 0)) == 0 {
            guard offset + 2 <= bytes.count else { return result }
            let rawSpeed = UInt16(bytes[offset]) | (UInt16(bytes[offset + 1]) << 8)
            offset += 2
            let kmh = Double(rawSpeed) * 0.01
            result.instantaneousSpeedMPS = kmh / 3.6
        }

        // Bit 1: Average Speed present (uint16)
        if (flags & (1 << 1)) != 0 {
            guard offset + 2 <= bytes.count else { return result }
            offset += 2
        }

        // Bit 2: Instantaneous Cadence present (uint16, 0.5 rpm)
        if (flags & (1 << 2)) != 0 {
            guard offset + 2 <= bytes.count else { return result }
            let rawCadence = UInt16(bytes[offset]) | (UInt16(bytes[offset + 1]) << 8)
            offset += 2
            result.instantaneousCadenceRPM = Double(rawCadence) * 0.5
        }

        // Bit 3: Average Cadence present (uint16)
        if (flags & (1 << 3)) != 0 {
            guard offset + 2 <= bytes.count else { return result }
            offset += 2
        }

        // Bit 4: Total Distance present (uint24, meters)
        if (flags & (1 << 4)) != 0 {
            guard offset + 3 <= bytes.count else { return result }
            let dist = UInt32(bytes[offset])
                | (UInt32(bytes[offset + 1]) << 8)
                | (UInt32(bytes[offset + 2]) << 16)
            offset += 3
            result.totalDistanceMeters = Double(dist)
        }

        // Bit 5: Resistance Level present (sint16)
        if (flags & (1 << 5)) != 0 {
            guard offset + 2 <= bytes.count else { return result }
            let rawRes = Int16(bitPattern: UInt16(bytes[offset]) | (UInt16(bytes[offset + 1]) << 8))
            offset += 2
            result.resistanceLevel = rawRes
        }

        // Bit 6: Instantaneous Power present (sint16, 1 W)
        if (flags & (1 << 6)) != 0 {
            guard offset + 2 <= bytes.count else { return result }
            let rawPower = Int16(bitPattern: UInt16(bytes[offset]) | (UInt16(bytes[offset + 1]) << 8))
            offset += 2
            result.instantaneousPowerWatts = max(0, Int(rawPower))
        }

        // Bit 7: Average Power present (sint16)
        if (flags & (1 << 7)) != 0 {
            guard offset + 2 <= bytes.count else { return result }
            offset += 2
        }

        // Bit 8: Expended Energy present (Total uint16 + PerHour uint16 + PerMin uint8 = 5 bytes)
        if (flags & (1 << 8)) != 0 {
            guard offset + 5 <= bytes.count else { return result }
            offset += 5
        }

        // Bit 9: Heart Rate present (uint8, bpm — e.g., via KICKR Bridge)
        if (flags & (1 << 9)) != 0 {
            guard offset + 1 <= bytes.count else { return result }
            let hr = Int(bytes[offset])
            offset += 1
            if hr > 0 { result.heartRateBPM = hr }
        }

        return result
    }

    /// Decodes Cycling Power Measurement (`0x2A63`) as a fallback power meter stream.
    public static func decodeCyclingPowerMeasurement(_ data: Data) -> Int? {
        guard data.count >= 4 else { return nil }
        let bytes = [UInt8](data)
        let rawPower = Int16(bitPattern: UInt16(bytes[2]) | (UInt16(bytes[3]) << 8))
        return max(0, Int(rawPower))
    }

    /// Decodes FTMS Control Point indication (`0x2AD9`).
    public static func decodeControlPointResponse(_ data: Data) -> FTMSControlResponse? {
        guard data.count >= 3, data[0] == OpCode.responseCode.rawValue else { return nil }
        let opCode = data[1]
        guard let result = FTMSControlResponse.ResultCode(rawValue: data[2]) else { return nil }
        return FTMSControlResponse(requestOpCode: opCode, resultCode: result)
    }
}
