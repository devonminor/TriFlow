import Foundation

/// Decoded BLE Heart Rate Measurement (`0x2A37`) from a Polar H10 chest strap (or any standard BLE HRM).
public struct HeartRateMeasurement: Equatable, Sendable {
    public var bpm: Int
    public var sensorContactDetected: Bool?
    /// Raw RR intervals in milliseconds (resolution 1/1024 s) for HRV / RMSSD / DFA α1.
    public var rrIntervalsMs: [Double]

    public init(bpm: Int, sensorContactDetected: Bool? = nil, rrIntervalsMs: [Double] = []) {
        self.bpm = bpm
        self.sensorContactDetected = sensorContactDetected
        self.rrIntervalsMs = rrIntervalsMs
    }
}

/// Decoder for Bluetooth SIG Heart Rate Service (`0x180D` / `0x2A37`) + HRV RMSSD helper.
public enum HeartRateCodec {
    public static func decode(_ data: Data) -> HeartRateMeasurement? {
        guard data.count >= 2 else { return nil }
        let bytes = [UInt8](data)
        let flags = bytes[0]
        let is16BitHR = (flags & 0x01) != 0
        let contactSupported = (flags & 0x04) != 0
        let contactDetected = (flags & 0x02) != 0
        let energyPresent = (flags & 0x08) != 0
        let rrPresent = (flags & 0x10) != 0

        var offset = 1
        let bpm: Int
        if is16BitHR {
            guard offset + 2 <= bytes.count else { return nil }
            bpm = Int(UInt16(bytes[offset]) | (UInt16(bytes[offset + 1]) << 8))
            offset += 2
        } else {
            bpm = Int(bytes[offset])
            offset += 1
        }

        if energyPresent {
            offset += 2
        }

        var rrIntervals: [Double] = []
        if rrPresent {
            while offset + 2 <= bytes.count {
                let rawRR = UInt16(bytes[offset]) | (UInt16(bytes[offset + 1]) << 8)
                offset += 2
                // Spec: RR-interval resolution is 1/1024 seconds -> convert to ms
                let ms = (Double(rawRR) / 1024.0) * 1000.0
                if ms >= 250 && ms <= 2500 {
                    rrIntervals.append(ms)
                }
            }
        }

        return HeartRateMeasurement(
            bpm: bpm,
            sensorContactDetected: contactSupported ? contactDetected : nil,
            rrIntervalsMs: rrIntervals
        )
    }

    /// Computes RMSSD (Root Mean Square of Successive Differences, in ms) from Polar H10 RR intervals.
    public static func computeRMSSD(rrIntervalsMs: [Double]) -> Double? {
        guard rrIntervalsMs.count >= 2 else { return nil }
        var sumSquares = 0.0
        var count = 0
        for i in 1..<rrIntervalsMs.count {
            let diff = rrIntervalsMs[i] - rrIntervalsMs[i - 1]
            // Artifact filter: ignore ectopic jumps > 250ms
            if abs(diff) < 250.0 {
                sumSquares += diff * diff
                count += 1
            }
        }
        guard count > 0 else { return nil }
        return sqrt(sumSquares / Double(count))
    }
}
