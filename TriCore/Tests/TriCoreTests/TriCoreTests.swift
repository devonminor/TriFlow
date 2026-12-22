import XCTest
@testable import TriCore

final class TriCoreTests: XCTestCase {

    // MARK: - FTMS Codec Tests

    func testFTMSEncodeSetTargetPower180W() {
        let data = FTMSCodec.encodeSetTargetPower(watts: 180)
        // OpCode 0x05 + sint16 little-endian 180 (0x00B4 -> 0xB4, 0x00)
        XCTAssertEqual([UInt8](data), [0x05, 0xB4, 0x00])
    }

    func testFTMSEncodeSimulationClampsToKickrCore2Limits() {
        let climb = FTMSCodec.encodeIndoorBikeSimulation(windSpeedMPS: 0, gradePercent: 22.0)
        // Clamped to +16.00% -> 1600 -> 0x0640 -> [0x40, 0x06]
        let bytes = [UInt8](climb)
        XCTAssertEqual(bytes.count, 7)
        XCTAssertEqual(bytes[0], 0x11)
        XCTAssertEqual(bytes[3], 0x40)
        XCTAssertEqual(bytes[4], 0x06)
    }

    func testFTMSDecodeIndoorBikeData() {
        // Flags: bit 0 = 0 (speed present), bit 2 = 1 (cadence), bit 6 = 1 (power) -> 0x0044
        // Speed: 30.00 km/h -> 3000 -> 0x0BB8 -> [0xB8, 0x0B]
        // Cadence: 90.0 rpm -> 180 -> 0x00B4 -> [0xB4, 0x00]
        // Power: 180 W -> 0x00B4 -> [0xB4, 0x00]
        let packet = Data([0x44, 0x00, 0xB8, 0x0B, 0xB4, 0x00, 0xB4, 0x00])
        let decoded = FTMSCodec.decodeIndoorBikeData(packet)
        XCTAssertNotNil(decoded)
        XCTAssertEqual(decoded?.instantaneousPowerWatts, 180)
        XCTAssertEqual(decoded?.instantaneousCadenceRPM ?? 0, 90.0, accuracy: 0.01)
        XCTAssertEqual((decoded?.instantaneousSpeedMPS ?? 0) * 3.6, 30.0, accuracy: 0.05)
    }

    // MARK: - Polar H10 Heart Rate + RR Tests

    func testPolarH10HeartRateAndRRDecode() {
        // Flags: 0x10 (8-bit HR + RR present), HR = 152 bpm, RR = 405 (~395.5 ms) & 410 (~400.4 ms)
        let rr1: UInt16 = 405
        let rr2: UInt16 = 410
        let packet = Data([
            0x10, 152,
            UInt8(rr1 & 0xFF), UInt8(rr1 >> 8),
            UInt8(rr2 & 0xFF), UInt8(rr2 >> 8)
        ])
        let decoded = HeartRateCodec.decode(packet)
        XCTAssertEqual(decoded?.bpm, 152)
        XCTAssertEqual(decoded?.rrIntervalsMs.count, 2)
        let rmssd = HeartRateCodec.computeRMSSD(rrIntervalsMs: decoded?.rrIntervalsMs ?? [])
        XCTAssertNotNil(rmssd)
    }

    // MARK: - Virtual Shifting Physics Tests

    func testVirtualShiftingGearProgressionAndClimbPower() {
        let config = VirtualShiftingConfig()
        let g1 = VirtualShiftingEngine.gearRatio(for: 1, config: config)
        let g24 = VirtualShiftingEngine.gearRatio(for: 24, config: config)
        XCTAssertEqual(g1, config.minGearRatio, accuracy: 0.001)
        XCTAssertEqual(g24, config.maxGearRatio, accuracy: 0.001)

        let flatWatts = VirtualShiftingEngine.targetWattsForVirtualGear(
            cadenceRPM: 88, gear: 12, gradePercent: 0.0, riderMassKg: 77, bikeMassKg: 8.5, config: config
        )
        let climbWatts = VirtualShiftingEngine.targetWattsForVirtualGear(
            cadenceRPM: 88, gear: 12, gradePercent: 6.0, riderMassKg: 77, bikeMassKg: 8.5, config: config
        )
        let easierGearClimbWatts = VirtualShiftingEngine.targetWattsForVirtualGear(
            cadenceRPM: 88, gear: 5, gradePercent: 6.0, riderMassKg: 77, bikeMassKg: 8.5, config: config
        )
        XCTAssertGreaterThan(climbWatts, flatWatts)
        XCTAssertLessThan(easierGearClimbWatts, climbWatts)
    }

    // MARK: - OpenBikeControl Tests

    func testOpenBikeControlContextAwareDecoding() {
        // Multi-action press: Shift Up (0x01) + Increase Difficulty (0x30)
        let packet = Data([0x01, 0x01, 0x01, 0x30, 0x01])
        XCTAssertEqual(OpenBikeControlCodec.decodeButtonState(packet, isERGMode: false), [.shiftUp])
        XCTAssertEqual(OpenBikeControlCodec.decodeButtonState(packet, isERGMode: true), [.increaseIntensity])
    }

    // MARK: - ZWO Parser Round-Trip Tests

    func testZWOParseAndExport() throws {
        let xml = """
        <?xml version="1.0" encoding="UTF-8"?>
        <workout_file>
          <author>Coach</author>
          <name>Tri Sweet Spot</name>
          <description>2x10 sweet spot</description>
          <workout>
            <Warmup Duration="300" PowerLow="0.50" PowerHigh="0.75"/>
            <IntervalsT Repeat="2" OnDuration="600" OffDuration="180" OnPower="0.90" OffPower="0.55" Cadence="90"/>
            <Cooldown Duration="300" PowerLow="0.65" PowerHigh="0.45"/>
          </workout>
        </workout_file>
        """
        let workout = try ZWOParser.parse(xmlString: xml)
        XCTAssertEqual(workout.title, "Tri Sweet Spot")
        XCTAssertEqual(workout.steps.count, 6) // warmup + 2*(on+off) + cooldown
        XCTAssertEqual(workout.totalDurationSeconds, 2160)

        let exported = ZWOParser.exportXML(workout: workout, ftpWatts: 220)
        XCTAssertTrue(exported.contains("<name>Tri Sweet Spot</name>"))
    }

    // MARK: - FIT 2.0 Encoder & CRC-16 Tests

    func testFITEncoderHeaderAndCRC() {
        let now = Date()
        let samples = (0..<10).map { i in
            RideSample(
                elapsedSeconds: Double(i),
                timestamp: now.addingTimeInterval(Double(i)),
                powerWatts: 180,
                targetPowerWatts: 180,
                cadenceRPM: 88,
                speedMetersPerSecond: 9.2,
                distanceMeters: Double(i) * 9.2,
                altitudeMeters: 42.0,
                gradePercent: 1.2,
                chestHeartRateBPM: 148,
                watchHeartRateBPM: 146,
                latitude: 37.827,
                longitude: -122.499
            )
        }
        let stats = RideSummaryStats.compute(from: samples, ftpWatts: 220)
        let ride = RideRecord(
            title: "Test 180W ERG",
            startDate: now,
            endDate: now.addingTimeInterval(10),
            worldMode: .virtual3D,
            stats: stats,
            effortScore: 6,
            samples: samples
        )

        let fitData = FITEncoder.encode(ride: ride)
        XCTAssertGreaterThan(fitData.count, 60)
        XCTAssertEqual(fitData[0], 14) // 14-byte FIT header
        XCTAssertEqual(String(data: fitData.subdata(in: 8..<12), encoding: .ascii), ".FIT")

        // Verify trailing 2-byte CRC-16 matches computed CRC of file body+header
        let payloadWithoutCRC = fitData.prefix(fitData.count - 2)
        let expectedCRC = FITEncoder.crc16(payloadWithoutCRC)
        let actualCRC = UInt16(fitData[fitData.count - 2]) | (UInt16(fitData[fitData.count - 1]) << 8)
        XCTAssertEqual(actualCRC, expectedCRC)
    }

    // MARK: - Imperial Default Units, Height & Birthday Tests

    func testImperialDefaultsAndHeightConversion() {
        let settings = AthleteSettings()
        XCTAssertEqual(settings.unitSystem, .imperial)
        XCTAssertEqual(settings.unitSystem.formatDistance(meters: 1609.344), 1.0, accuracy: 0.001)

        let cm = UnitSystem.cm(feet: 5, inches: 10)
        XCTAssertEqual(cm, 177.8, accuracy: 0.01)
        let fi = UnitSystem.feetAndInches(fromCm: cm)
        XCTAssertEqual(fi.feet, 5)
        XCTAssertEqual(fi.inches, 10)
        XCTAssertEqual(UnitSystem.imperial.formatHeight(cm: cm), "5' 10\"")
    }

    func testBirthdayAgeComputation() {
        let cal = Calendar(identifier: .gregorian)
        let dob = cal.date(from: DateComponents(year: 2000, month: 6, day: 15))!
        let refNow = cal.date(from: DateComponents(year: 2026, month: 12, day: 22))!
        XCTAssertEqual(AthleteSettings.age(fromBirthday: dob, now: refNow), 26)
    }

    // MARK: - Road-Only Built-In Courses Tests

    func testProspectParkAndCentralParkRoadCourses() {
        guard let prospect = RouteCourse.builtInCourses.first(where: { $0.name.contains("Prospect Park") }) else {
            XCTFail("Missing Prospect Park Loop built-in course")
            return
        }
        XCTAssertTrue(prospect.isRealWorldGPX)
        let miles = UnitSystem.imperial.formatDistance(meters: prospect.totalDistanceMeters)
        XCTAssertGreaterThan(miles, 3.2)
        XCTAssertLessThan(miles, 3.8)
        XCTAssertGreaterThan(prospect.totalElevationGainMeters, 25.0)
        XCTAssertGreaterThan(prospect.points.count, 100)

        // Closed loop start & end coincide
        if let first = prospect.points.first, let last = prospect.points.last {
            XCTAssertEqual(first.latitude, last.latitude, accuracy: 0.0005)
            XCTAssertEqual(first.longitude, last.longitude, accuracy: 0.0005)
        }

        // Verify no track point enters Prospect Park Lake center bounding box
        for pt in prospect.points {
            let insideLakeCore = (pt.latitude > 40.6525 && pt.latitude < 40.6578 && pt.longitude > -73.9720 && pt.longitude < -73.9655)
            XCTAssertFalse(insideLakeCore, "Prospect Park road point entered Prospect Park Lake: \(pt.latitude), \(pt.longitude)")
        }

        guard let central = RouteCourse.builtInCourses.first(where: { $0.name.contains("Central Park") }) else {
            XCTFail("Missing Central Park Loop built-in course")
            return
        }
        let cpMiles = UnitSystem.imperial.formatDistance(meters: central.totalDistanceMeters)
        XCTAssertGreaterThan(cpMiles, 5.4)
        XCTAssertLessThan(cpMiles, 6.4)
        XCTAssertFalse(prospect.cues.isEmpty)
        XCTAssertNotNil(prospect.activeCue(atDistance: 30))
    }

    func testGPXTextCueParsingAndActiveLookup() throws {
        let gpxXML = """
        <?xml version="1.0" encoding="UTF-8"?>
        <gpx version="1.1" creator="TriFlowTests">
          <wpt lat="40.66155" lon="-73.96405">
            <name>Zoo Hill</name>
            <desc>Drop 2 gears and stay seated!</desc>
          </wpt>
          <trk>
            <name>Test Park</name>
            <trkseg>
              <trkpt lat="40.65885" lon="-73.96275"><ele>24</ele><name>Hill Base</name><desc>Get ready to climb</desc></trkpt>
              <trkpt lat="40.66155" lon="-73.96405"><ele>34</ele></trkpt>
              <trkpt lat="40.66405" lon="-73.96520"><ele>45</ele></trkpt>
            </trkseg>
          </trk>
        </gpx>
        """
        let course = try GPXRouteImporter.importGPX(data: Data(gpxXML.utf8))
        XCTAssertEqual(course.name, "Test Park")
        XCTAssertEqual(course.cues.count, 2)
        XCTAssertEqual(course.cues.first?.title, "Hill Base")
        XCTAssertEqual(course.cues.last?.title, "Zoo Hill")
        XCTAssertEqual(course.cues.last?.message, "Drop 2 gears and stay seated!")
        XCTAssertNotNil(course.activeCue(atDistance: course.cues.last?.distanceMeters ?? 0, loop: false))
    }

    func testWorkoutFileImporterERGAndMRC() throws {
        let mrc = """
        [COURSE HEADER]
        VERSION = 2
        UNITS = ENGLISH
        DESCRIPTION = Triathlon Tempo Progression
        FILE NAME = tempo_builder.mrc
        MINUTES PERCENT
        [END COURSE HEADER]
        [COURSE DATA]
        0.00\t50
        5.00\t75
        5.00\t88
        15.00\t88
        15.00\t65
        20.00\t45
        [END COURSE DATA]
        [COURSE TEXT]
        300\tSettle into aero position!\t10
        [END COURSE TEXT]
        """
        let workout = try WorkoutFileImporter.importWorkout(
            data: Data(mrc.utf8),
            fileName: "tempo_builder.mrc",
            athleteFTPWatts: 220
        )
        XCTAssertEqual(workout.title, "tempo_builder")
        XCTAssertEqual(workout.steps.count, 3)
        XCTAssertEqual(workout.steps[0].kind, .warmup)
        XCTAssertEqual(workout.steps[1].kind, .intervalOn)
        XCTAssertEqual(workout.steps[1].textCues.first?.message, "Settle into aero position!")
        XCTAssertEqual(workout.steps[2].kind, .cooldown)
        XCTAssertEqual(workout.totalDurationSeconds, 1200, accuracy: 1.0)
    }

    func testMultiSportSessionDeduplication() {
        let start = Date()
        let watchRide = MultiSportSession(
            discipline: .cycling,
            title: "Indoor Cycling",
            startDate: start,
            durationSeconds: 3600,
            distanceMeters: 28_000,
            averageHeartRateBPM: 146,
            effortScore: 7,
            source: "Apple Watch"
        )
        let stravaRide = MultiSportSession(
            discipline: .cycling,
            title: "Morning Prospect Park Ride",
            startDate: start.addingTimeInterval(45), // 45s offset
            durationSeconds: 3580,
            distanceMeters: 28_400,
            averagePowerWatts: 196,
            source: "Strava"
        )
        let separateRun = MultiSportSession(
            discipline: .running,
            title: "Brick Run",
            startDate: start.addingTimeInterval(4000),
            durationSeconds: 1800,
            distanceMeters: 5000,
            source: "Apple Watch"
        )

        let deduped = MultiSportSession.deduplicated([watchRide, stravaRide, separateRun])
        XCTAssertEqual(deduped.count, 2)
        let bike = deduped.first { $0.discipline == .cycling }
        XCTAssertEqual(bike?.averagePowerWatts, 196)
        XCTAssertEqual(bike?.averageHeartRateBPM, 146)
        XCTAssertEqual(bike?.effortScore, 7)
    }

    func testAthleteSettingsNameAndMetricHistory() throws {
        var settings = AthleteSettings(firstName: "Devon", lastName: "Minor", weightKg: 77.0, ftpWatts: 196)
        XCTAssertEqual(settings.fullName, "Devon Minor")
        XCTAssertEqual(settings.greetingName, "Devon")
        XCTAssertEqual(settings.ftpWatts, 196)
        XCTAssertEqual(settings.ftpHistoryWatts.count, 1)
        XCTAssertEqual(settings.weightHistoryKg.count, 1)

        settings.recordFTP(watts: 204, date: Date().addingTimeInterval(3600))
        settings.recordWeight(kilograms: 76.2, date: Date().addingTimeInterval(3600))
        XCTAssertEqual(settings.ftpWatts, 204)
        XCTAssertEqual(settings.ftpHistoryWatts.count, 2)
        XCTAssertEqual(settings.weightKg, 76.2, accuracy: 0.01)
        XCTAssertEqual(settings.weightHistoryKg.count, 2)

        let data = try JSONEncoder().encode(settings)
        let decoded = try JSONDecoder().decode(AthleteSettings.self, from: data)
        XCTAssertEqual(decoded.firstName, "Devon")
        XCTAssertEqual(decoded.lastName, "Minor")
        XCTAssertEqual(decoded.ftpWatts, 204)
        XCTAssertEqual(decoded.ftpHistoryWatts.count, 2)
    }
}


