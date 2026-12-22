import Foundation

/// Standards-compliant Garmin FIT 2.0 binary activity encoder (pure Swift, zero dependencies).
/// Produces `.fit` files accepted directly by Strava (`POST /api/v3/uploads`), Garmin Connect,
/// Intervals.icu, and OpenAthlete — including 1 Hz power, cadence, heart rate, altitude, speed,
/// GPS coordinates (when riding a Live/Virtual route), lap, session, and CRC-16 validation.
public enum FITEncoder {
    /// FIT epoch: 1989-12-31 00:00:00 UTC (631065600 seconds after Unix epoch).
    private static let fitEpochOffset: TimeInterval = 631_065_600.0
    private static let semicircleScale: Double = 2_147_483_648.0 / 180.0

    public static func encode(ride: RideRecord) -> Data {
        var body = Data()

        let startTS = fitTimestamp(ride.startDate)
        let endTS = fitTimestamp(ride.endDate)

        // Local Message 0: file_id (Global Mesg 0)
        appendDefinition(
            to: &body,
            localMesg: 0,
            globalMesg: 0,
            fields: [
                (0, 1, 0x00), // type (enum: 4 = activity)
                (1, 2, 0x84), // manufacturer (uint16: 255 = development)
                (2, 2, 0x84), // product (uint16)
                (3, 4, 0x8C), // serial_number (uint32z)
                (4, 4, 0x86)  // time_created (uint32)
            ]
        )
        body.append(0x00) // data header local 0
        body.append(4)    // activity
        appendUInt16(&body, 255)
        appendUInt16(&body, 1)
        appendUInt32(&body, 20260001)
        appendUInt32(&body, startTS)

        // Local Message 1: event (Global Mesg 21) — timer start
        appendDefinition(
            to: &body,
            localMesg: 1,
            globalMesg: 21,
            fields: [
                (253, 4, 0x86), // timestamp
                (0, 1, 0x00),   // event (0 = timer)
                (1, 1, 0x00)    // event_type (0 = start, 4 = stop_all)
            ]
        )
        body.append(0x01)
        appendUInt32(&body, startTS)
        body.append(0)
        body.append(0)

        // Local Message 2: record (Global Mesg 20) — 1 Hz stream
        appendDefinition(
            to: &body,
            localMesg: 2,
            globalMesg: 20,
            fields: [
                (253, 4, 0x86), // timestamp (uint32)
                (0, 4, 0x85),   // position_lat (sint32 semicircles)
                (1, 4, 0x85),   // position_long (sint32 semicircles)
                (5, 4, 0x86),   // distance (uint32, scale 100 -> cm)
                (2, 2, 0x84),   // altitude (uint16, scale 5, offset 500)
                (6, 2, 0x84),   // speed (uint16, scale 1000 -> mm/s)
                (7, 2, 0x84),   // power (uint16, watts)
                (3, 1, 0x02),   // heart_rate (uint8, bpm)
                (4, 1, 0x02)    // cadence (uint8, rpm)
            ]
        )

        for sample in ride.samples {
            body.append(0x02)
            appendUInt32(&body, fitTimestamp(sample.timestamp))
            if let lat = sample.latitude, let lon = sample.longitude {
                appendInt32(&body, Int32(max(-2_147_483_647, min(2_147_483_647, (lat * semicircleScale).rounded()))))
                appendInt32(&body, Int32(max(-2_147_483_647, min(2_147_483_647, (lon * semicircleScale).rounded()))))
            } else {
                appendInt32(&body, Int32.max) // invalid sentinel
                appendInt32(&body, Int32.max)
            }
            appendUInt32(&body, UInt32(max(0, (sample.distanceMeters * 100.0).rounded())))
            let altRaw = Int(((sample.altitudeMeters + 500.0) * 5.0).rounded())
            appendUInt16(&body, UInt16(max(0, min(65534, altRaw))))
            let speedRaw = Int((sample.speedMetersPerSecond * 1000.0).rounded())
            appendUInt16(&body, UInt16(max(0, min(65534, speedRaw))))
            appendUInt16(&body, UInt16(max(0, min(65534, sample.powerWatts))))
            if let hr = sample.chestHeartRateBPM ?? sample.watchHeartRateBPM {
                body.append(UInt8(max(0, min(254, hr))))
            } else {
                body.append(0xFF)
            }
            body.append(UInt8(max(0, min(254, Int(sample.cadenceRPM.rounded())))))
        }

        // Event: timer stop_all
        body.append(0x01)
        appendUInt32(&body, endTS)
        body.append(0)
        body.append(4)

        let elapsedMs = UInt32(max(1, Int((ride.stats.durationSeconds * 1000.0).rounded())))
        let distCm = UInt32(max(0, Int((ride.stats.distanceMeters * 100.0).rounded())))
        let ascent = UInt16(max(0, min(65534, Int(ride.stats.elevationGainMeters.rounded()))))
        let avgPower = UInt16(max(0, min(65534, ride.stats.averagePowerWatts)))
        let maxPower = UInt16(max(0, min(65534, ride.stats.maxPowerWatts)))
        let normPower = UInt16(max(0, min(65534, ride.stats.normalizedPowerWatts)))
        let totalCalories = UInt16(max(0, min(65534, Int(ride.stats.workKilojoules.rounded()))))
        let avgHR = UInt8(min(254, ride.stats.averageChestHeartRateBPM ?? ride.stats.averageWatchHeartRateBPM ?? 255))
        let maxHR = UInt8(min(254, ride.stats.maxChestHeartRateBPM ?? 255))
        let avgCad = UInt8(max(0, min(254, Int(ride.stats.averageCadenceRPM.rounded()))))

        // Local Message 3: lap (Global Mesg 19)
        appendDefinition(
            to: &body,
            localMesg: 3,
            globalMesg: 19,
            fields: [
                (253, 4, 0x86), // timestamp
                (2, 4, 0x86),   // start_time
                (7, 4, 0x86),   // total_elapsed_time (ms)
                (8, 4, 0x86),   // total_timer_time (ms)
                (9, 4, 0x86),   // total_distance (cm)
                (11, 2, 0x84),  // total_calories
                (19, 2, 0x84),  // avg_power
                (20, 2, 0x84),  // max_power
                (21, 2, 0x84),  // total_ascent
                (15, 1, 0x02),  // avg_heart_rate
                (16, 1, 0x02),  // max_heart_rate
                (17, 1, 0x02)   // avg_cadence
            ]
        )
        body.append(0x03)
        appendUInt32(&body, endTS)
        appendUInt32(&body, startTS)
        appendUInt32(&body, elapsedMs)
        appendUInt32(&body, elapsedMs)
        appendUInt32(&body, distCm)
        appendUInt16(&body, totalCalories)
        appendUInt16(&body, avgPower)
        appendUInt16(&body, maxPower)
        appendUInt16(&body, ascent)
        body.append(avgHR)
        body.append(maxHR)
        body.append(avgCad)

        // Local Message 4: session (Global Mesg 18)
        appendDefinition(
            to: &body,
            localMesg: 4,
            globalMesg: 18,
            fields: [
                (253, 4, 0x86), // timestamp
                (2, 4, 0x86),   // start_time
                (5, 1, 0x00),   // sport (2 = cycling)
                (6, 1, 0x00),   // sub_sport (58 = virtual_activity, 6 = indoor_cycling)
                (7, 4, 0x86),   // total_elapsed_time (ms)
                (8, 4, 0x86),   // total_timer_time (ms)
                (9, 4, 0x86),   // total_distance (cm)
                (11, 2, 0x84),  // total_calories
                (20, 2, 0x84),  // avg_power
                (21, 2, 0x84),  // max_power
                (34, 2, 0x84),  // normalized_power
                (22, 2, 0x84),  // total_ascent
                (16, 1, 0x02),  // avg_heart_rate
                (17, 1, 0x02),  // max_heart_rate
                (18, 1, 0x02),  // avg_cadence
                (26, 2, 0x84)   // num_laps
            ]
        )
        body.append(0x04)
        appendUInt32(&body, endTS)
        appendUInt32(&body, startTS)
        body.append(2) // cycling
        body.append(ride.worldMode == .dataOnly ? 6 : 58)
        appendUInt32(&body, elapsedMs)
        appendUInt32(&body, elapsedMs)
        appendUInt32(&body, distCm)
        appendUInt16(&body, totalCalories)
        appendUInt16(&body, avgPower)
        appendUInt16(&body, maxPower)
        appendUInt16(&body, normPower)
        appendUInt16(&body, ascent)
        body.append(avgHR)
        body.append(maxHR)
        body.append(avgCad)
        appendUInt16(&body, 1)

        // Local Message 5: activity (Global Mesg 34)
        appendDefinition(
            to: &body,
            localMesg: 5,
            globalMesg: 34,
            fields: [
                (253, 4, 0x86), // timestamp
                (0, 4, 0x86),   // total_timer_time (ms)
                (1, 2, 0x84),   // num_sessions
                (2, 1, 0x00),   // type (0 = manual)
                (3, 1, 0x00),   // event (26 = activity)
                (4, 1, 0x00)    // event_type (1 = stop)
            ]
        )
        body.append(0x05)
        appendUInt32(&body, endTS)
        appendUInt32(&body, elapsedMs)
        appendUInt16(&body, 1)
        body.append(0)
        body.append(26)
        body.append(1)

        // Build 14-byte FIT 2.0 header
        var header = Data()
        header.append(14)           // header size
        header.append(0x20)         // protocol version 2.0
        appendUInt16(&header, 2116) // profile version 21.16
        appendUInt32(&header, UInt32(body.count))
        header.append(contentsOf: ".FIT".utf8)
        let headerCRC = crc16(header)
        appendUInt16(&header, headerCRC)

        var file = Data()
        file.append(header)
        file.append(body)
        let fileCRC = crc16(file)
        appendUInt16(&file, fileCRC)
        return file
    }

    private static func fitTimestamp(_ date: Date) -> UInt32 {
        let sec = date.timeIntervalSince1970 - fitEpochOffset
        return UInt32(max(0, Int(sec.rounded())))
    }

    private static func appendDefinition(
        to data: inout Data,
        localMesg: UInt8,
        globalMesg: UInt16,
        fields: [(UInt8, UInt8, UInt8)]
    ) {
        data.append(0x40 | (localMesg & 0x0F))
        data.append(0x00) // reserved
        data.append(0x00) // little endian
        appendUInt16(&data, globalMesg)
        data.append(UInt8(fields.count))
        for f in fields {
            data.append(f.0)
            data.append(f.1)
            data.append(f.2)
        }
    }

    private static func appendUInt16(_ data: inout Data, _ value: UInt16) {
        var le = value.littleEndian
        withUnsafeBytes(of: &le) { data.append(contentsOf: $0) }
    }

    private static func appendUInt32(_ data: inout Data, _ value: UInt32) {
        var le = value.littleEndian
        withUnsafeBytes(of: &le) { data.append(contentsOf: $0) }
    }

    private static func appendInt32(_ data: inout Data, _ value: Int32) {
        var le = value.littleEndian
        withUnsafeBytes(of: &le) { data.append(contentsOf: $0) }
    }

    /// Standard Garmin FIT CRC-16 nibble lookup algorithm.
    public static func crc16(_ data: Data) -> UInt16 {
        let crcTable: [UInt16] = [
            0x0000, 0xCC01, 0xD801, 0x1400, 0xF001, 0x3C00, 0x2800, 0xE401,
            0xA001, 0x6C00, 0x7800, 0xB401, 0x5000, 0x9C01, 0x8801, 0x4400
        ]
        var crc: UInt16 = 0
        for byte in data {
            var tmp = crcTable[Int(crc & 0x0F)]
            crc = (crc >> 4) & 0x0FFF
            crc = crc ^ tmp ^ crcTable[Int(byte & 0x0F)]

            tmp = crcTable[Int(crc & 0x0F)]
            crc = (crc >> 4) & 0x0FFF
            crc = crc ^ tmp ^ crcTable[Int((byte >> 4) & 0x0F)]
        }
        return crc
    }
}
