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

    // MARK: - Spotify PKCE & Curated Runna / Cycling Library Tests

    func testSpotifyPKCEAndCuratedRunnaCyclingPicks() {
        let verifier = "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk"
        let challenge = SpotifyPlaybackService.codeChallenge(for: verifier)
        // RFC 7636 S256 test vector
        XCTAssertEqual(challenge, "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM")

        XCTAssertEqual(CuratedAudioPick.officialRunnaSpotifyUserID, "p8u4bg39u8ew4b58wtkpj73f8")
        let runna = CuratedAudioPick.curatedLibrary.filter { $0.category == .runna }
        let cycling = CuratedAudioPick.curatedLibrary.filter { $0.category == .cycling }
        XCTAssertEqual(runna.count, 16)
        XCTAssertEqual(cycling.count, 8)
        XCTAssertTrue(runna.allSatisfy { ($0.spotifyURI ?? "").hasPrefix("spotify:playlist:") })
        XCTAssertTrue(runna.allSatisfy { $0.webURL != nil })
        XCTAssertTrue(runna.contains { $0.title == "The Easy Run" && $0.spotifyURI == "spotify:playlist:4lwg1FaEJ0243HYjEnplvQ" })
        XCTAssertTrue(runna.contains { $0.title == "The Speed Run" && $0.spotifyURI == "spotify:playlist:3KlYVgP0NQ8hED1LlgAb34" })
        XCTAssertTrue(runna.contains { $0.title == "The Strength Session" && $0.spotifyURI == "spotify:playlist:1UhpLtfQmzq1qFBgZC0COk" })
        XCTAssertTrue(cycling.contains { $0.title.contains("Discovery") })
    }

    // MARK: - Heart Rate Zones & Active Calories Tests

    func testHeartRateZoneComputationAndActiveCalories() {
        // Max HR = 200 -> Z1 <120, Z2 120-139, Z3 140-159, Z4 160-179, Z5 >=180
        let samples: [(TimeInterval, Double)] = [
            (0, 110),   // Z1 (10s)
            (10, 130),  // Z2 (10s)
            (20, 150),  // Z3 (10s)
            (30, 170),  // Z4 (10s)
            (40, 188)   // Z5 (10s)
        ]
        let buckets = HeartRateZoneBucket.compute(from: samples, maxHR: 200)
        XCTAssertEqual(buckets.count, 5)
        for b in buckets {
            XCTAssertEqual(b.seconds, 10.0, accuracy: 0.01)
            XCTAssertEqual(b.fraction, 0.20, accuracy: 0.01)
        }

        let runKcal = MultiSportSession.estimatedActiveCalories(
            discipline: .running,
            durationSeconds: 3600,
            weightKg: 75.0,
            effortScore: 7
        )
        XCTAssertGreaterThan(runKcal, 550)
        XCTAssertLessThan(runKcal, 950)
    }

    // MARK: - Training Calendar, Multi-Reason Missed Days & External AI Schedule Import Tests

    func testExternalAISchedulePromptAndImport() throws {
        let settings = AthleteSettings(firstName: "Devon", lastName: "Minor", weightKg: 76.2, ftpWatts: 196, maxHeartRate: 189)
        let multiReasonDay = CalendarDayStatus(
            dayKey: "2026-12-26",
            reasons: [.sick, .vacation, .travelWork],
            note: "Head cold while traveling"
        )
        XCTAssertEqual(multiReasonDay.reasons.count, 3)
        XCTAssertEqual(multiReasonDay.summaryLabel, "Sick + Vacation + Travel / Busy")

        // Verify Codable round-trip preserves all reasons and reasoning note
        let encoded = try JSONEncoder().encode(multiReasonDay)
        let decoded = try JSONDecoder().decode(CalendarDayStatus.self, from: encoded)
        XCTAssertEqual(decoded.reasons, [.sick, .vacation, .travelWork])
        XCTAssertEqual(decoded.note, "Head cold while traveling")

        let refDate = CalendarDayKey.date(from: "2026-12-23")!
        let prompt = AIScheduleImporter.buildExternalAIPrompt(
            settings: settings,
            startDate: refDate,
            horizonDays: 14,
            existingStatuses: [multiReasonDay],
            goalNote: "Build Olympic Tri threshold"
        )
        XCTAssertTrue(prompt.contains("196 W"))
        XCTAssertTrue(prompt.contains("2026-12-26: Sick + Vacation + Travel / Busy (Head cold while traveling)"))
        XCTAssertTrue(prompt.contains("Build Olympic Tri threshold"))

        let aiResponse = """
        Here is your 2-week triathlon plan around your Dec 26 off day!
        ```json
        {
          "source_ai": "Claude",
          "workouts": [
            {
              "date": "2026-12-24",
              "discipline": "cycling",
              "title": "Sweet Spot 2x15m",
              "duration_minutes": 50,
              "target_watts": 176,
              "intensity": "Z3-Z4",
              "notes": "Steady 88 rpm cadence"
            },
            {
              "date": "2026-12-25",
              "discipline": "running",
              "title": "Easy Aerobic 5K",
              "duration_minutes": 30,
              "intensity": "Z2"
            }
          ],
          "day_statuses": [
            {
              "date": "2026-12-27",
              "reasons": ["rest_day", "travel_work"],
              "note": "Post-travel recovery"
            }
          ]
        }
        ```
        """
        let imported = try AIScheduleImporter.parse(rawText: aiResponse)
        XCTAssertEqual(imported.sourceLabel, "Claude")
        XCTAssertEqual(imported.workouts.count, 2)
        XCTAssertEqual(imported.workouts[0].discipline, .cycling)
        XCTAssertEqual(imported.workouts[0].targetPowerWatts, 176)
        XCTAssertEqual(imported.dayStatuses.count, 1)
        XCTAssertEqual(imported.dayStatuses[0].reasons, [.restDay, .travelWork])

        let structured = imported.workouts[0].toStructuredCyclingWorkout(ftpWatts: 196)
        XCTAssertEqual(structured.title, "Sweet Spot 2x15m")
        XCTAssertEqual(structured.steps.count, 3)

        // Verify base64url deep-link import works too
        let compactJSON = #"{"source_ai":"ChatGPT","workouts":[{"date":"2026-12-28","discipline":"swim","title":"1800yd Endurance","duration_minutes":40}]}"#
        let b64 = Data(compactJSON.utf8)
            .base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        let url = URL(string: "triflow://schedule?data=\(b64)")!
        let fromLink = try AIScheduleImporter.parseDeepLink(url)
        XCTAssertEqual(fromLink.workouts.count, 1)
        XCTAssertEqual(fromLink.workouts[0].discipline, .swimming)
        XCTAssertEqual(fromLink.sourceLabel, "ChatGPT")
    }

    func testRecoverySupportDisciplinesAndRaceScheduling() throws {
        XCTAssertEqual(TrainingDiscipline.coreTriathlon.count, 4)
        XCTAssertEqual(TrainingDiscipline.supportDisciplines.count, 7)
        XCTAssertEqual(TrainingDiscipline.allCases.count, 11)
        XCTAssertTrue(TrainingDiscipline.supportDisciplines.contains(.walking))
        XCTAssertTrue(TrainingDiscipline.supportDisciplines.contains(.hiking))
        let legacyWalk = try JSONDecoder().decode(TrainingDiscipline.self, from: Data(#""walking_hiking""#.utf8))
        XCTAssertEqual(legacyWalk, .walking)

        var targets = WeeklyTrainingTargets()
        XCTAssertTrue(targets.isEnabled(.physicalTherapy))
        XCTAssertTrue(targets.isEnabled(.mobility))
        XCTAssertTrue(targets.isEnabled(.pilates))
        XCTAssertEqual(targets.totalActiveWeeklyGoal, 12) // 4 + 3 + 3 + 2 (support defaults to Track Only)

        targets.setTarget(2, for: .physicalTherapy)
        targets.setEnabled(false, for: .yoga)
        XCTAssertFalse(targets.isEnabled(.yoga))
        XCTAssertEqual(targets.totalActiveWeeklyGoal, 14)

        // Verify ScheduledRace countdown (e.g. April 25, 2027) and AI prompt integration
        let race = ScheduledRace(
            dayKey: "2027-04-25",
            name: "Spring Target Race",
            category: .olympicTri,
            priority: "A",
            location: "Brooklyn, NY",
            goalTime: "2:25:00"
        )
        let ref = CalendarDayKey.date(from: "2026-12-23")!
        XCTAssertEqual(race.daysUntil(from: ref), 123)

        var settings = AthleteSettings(firstName: "Devon", lastName: "Minor", ftpWatts: 196)
        settings.weeklyTargets = targets
        let prompt = AIScheduleImporter.buildExternalAIPrompt(
            settings: settings,
            startDate: ref,
            horizonDays: 14,
            existingStatuses: [],
            upcomingRaces: [race]
        )
        XCTAssertTrue(prompt.contains("2027-04-25"))
        XCTAssertTrue(prompt.contains("Spring Target Race"))
        XCTAssertTrue(prompt.contains("Physical Therapy"))
        XCTAssertTrue(prompt.contains("pilates"))

        let parsedSupport = try AIScheduleImporter.parse(rawText: #"{"workouts":[{"date":"2026-12-24","discipline":"physical_therapy","title":"Hip & Glute PT","duration_minutes":30},{"date":"2026-12-25","discipline":"pilates","title":"Core Reformer Pilates","duration_minutes":45}]}"#)
        XCTAssertEqual(parsedSupport.workouts.count, 2)
        XCTAssertEqual(parsedSupport.workouts[0].discipline, .physicalTherapy)
        XCTAssertEqual(parsedSupport.workouts[1].discipline, .pilates)
    }

    func testRunSwimIntervalParsingWeightMergeAndSpotifyVolumePolicy() throws {
        let json = """
        {
          "source_ai": "Claude",
          "workouts": [
            {
              "date": "2026-12-26",
              "discipline": "running",
              "title": "Threshold Cruise",
              "duration_minutes": 45,
              "indoor": false,
              "intervals": {
                "warmup": { "duration_minutes": 10, "hr_zone": 2 },
                "blocks": [
                  {
                    "iterations": 4,
                    "steps": [
                      { "kind": "work", "name": "Tempo", "duration_minutes": 5, "hr_zone": 4 },
                      { "kind": "recovery", "name": "Jog", "duration_minutes": 2, "hr_zone": 2 }
                    ]
                  }
                ],
                "cooldown": { "duration_minutes": 7 }
              }
            },
            {
              "date": "2026-12-27",
              "discipline": "swimming",
              "title": "Pool 100s",
              "duration_minutes": 40,
              "indoor": true,
              "distance_yards": 1800,
              "intervals": {
                "warmup": { "distance_yards": 400 },
                "blocks": [
                  {
                    "iterations": 10,
                    "steps": [
                      { "kind": "work", "distance_yards": 100 },
                      { "kind": "recovery", "duration_seconds": 20 }
                    ]
                  }
                ],
                "cooldown": { "distance_yards": 400 }
              }
            }
          ]
        }
        """
        let imported = try AIScheduleImporter.parse(rawText: json)
        XCTAssertEqual(imported.workouts.count, 2)

        let run = imported.workouts[0]
        XCTAssertTrue(run.supportsAppleFitnessWatchSync)
        XCTAssertFalse(run.effectiveIsIndoor)
        XCTAssertEqual(run.intervalBlocks?.count, 3)
        XCTAssertNotNil(run.intervalSummary(unitSystem: .imperial))

        let swim = imported.workouts[1]
        XCTAssertTrue(swim.supportsAppleFitnessWatchSync)
        XCTAssertTrue(swim.effectiveIsIndoor)
        XCTAssertEqual(Int((swim.plannedDistanceMeters ?? 0).rounded()), 1646)
        XCTAssertEqual(swim.intervalBlocks?.count, 3)
        XCTAssertTrue(swim.intervalSummary(unitSystem: .imperial)?.contains("400 yd") == true)

        // Apple Health historical weight merge deduplicates identical timestamps & updates latest weight
        var athlete = AthleteSettings(weightKg: 78.0)
        let d1 = Date(timeIntervalSince1970: 1_700_000_000)
        let d2 = Date(timeIntervalSince1970: 1_710_000_000)
        let added1 = athlete.mergeAppleHealthWeights([
            MetricHistoryPoint(date: d1, value: 80.5),
            MetricHistoryPoint(date: d2, value: 76.2)
        ])
        XCTAssertEqual(added1, 2)
        let added2 = athlete.mergeAppleHealthWeights([
            MetricHistoryPoint(date: d1.addingTimeInterval(30), value: 80.5),
            MetricHistoryPoint(date: d2, value: 76.2)
        ])
        XCTAssertEqual(added2, 0)

        // Spotify remote volume API policy: false on iPhone/Smartphone, true on external Speaker/Computer
        let iphonePlayback = SpotifyPlaybackState(activeDeviceID: "dev1", activeDeviceName: "iPhone", activeDeviceType: "Smartphone", activeDeviceSupportsVolume: true)
        XCTAssertFalse(iphonePlayback.supportsRemoteVolumeAPI)
        let speakerPlayback = SpotifyPlaybackState(activeDeviceID: "dev2", activeDeviceName: "Sonos", activeDeviceType: "Speaker", activeDeviceSupportsVolume: true)
        XCTAssertTrue(speakerPlayback.supportsRemoteVolumeAPI)

        // AIWriteRecord Codable round-trip
        let rec = AIWriteRecord(
            source: "MCP • Claude",
            action: "schedule_workouts",
            summary: "Scheduled 2 workouts",
            beforeSnapshot: CalendarStateSnapshot(scheduledWorkouts: [], calendarDayStatuses: [:], scheduledRaces: [])
        )
        let encoded = try JSONEncoder().encode(rec)
        let decoded = try JSONDecoder().decode(AIWriteRecord.self, from: encoded)
        XCTAssertEqual(decoded.id, rec.id)
        XCTAssertEqual(decoded.summary, "Scheduled 2 workouts")
    }

    func testSplitRunningRaceCategoriesAndTargetPace() throws {
        // Verify 5K, 10K, Half Marathon, and Marathon are distinct selectable categories
        let all = RaceCategory.allCases
        XCTAssertTrue(all.contains(.run5K))
        XCTAssertTrue(all.contains(.run10K))
        XCTAssertTrue(all.contains(.halfMarathon))
        XCTAssertTrue(all.contains(.marathon))

        // Verify target pace math for imperial & metric
        XCTAssertEqual(RaceCategory.halfMarathon.targetPaceLabel(goalTime: "Sub 2:00:00", unitSystem: .imperial), "9:09 /mi")
        XCTAssertEqual(RaceCategory.halfMarathon.targetPaceLabel(goalTime: "2:00:00", unitSystem: .metric), "5:41 /km")
        XCTAssertEqual(RaceCategory.run5K.targetPaceLabel(goalTime: "25:00", unitSystem: .metric), "5:00 /km")
        XCTAssertEqual(RaceCategory.marathon.targetPaceLabel(goalTime: "3:30:00", unitSystem: .imperial), "8:01 /mi")

        // Backwards-compatible decoding for legacy combined running race label
        let legacyJSON = Data(#""Running Race (5K / 10K / Half / Marathon)""#.utf8)
        let decodedLegacy = try JSONDecoder().decode(RaceCategory.self, from: legacyJSON)
        XCTAssertEqual(decodedLegacy, .halfMarathon)

        // ScheduledRace default checklist and training phase label
        let race = ScheduledRace(
            dayKey: "2027-04-25",
            name: "NYCRuns Half Marathon",
            category: .halfMarathon,
            priority: "A",
            location: "Brooklyn, NY",
            goalTime: "Sub 2:00:00"
        )
        XCTAssertEqual(race.effectiveChecklist.count, RaceChecklistItem.defaultItems.count)
        let ref = CalendarDayKey.date(from: "2026-12-23")!
        XCTAssertEqual(race.trainingPhaseLabel(from: ref), "Base Build")
        let taperRef = CalendarDayKey.date(from: "2027-04-12")!
        XCTAssertEqual(race.trainingPhaseLabel(from: taperRef), "Taper")
    }

    @MainActor
    func testSmoothTrainerGradeAutoPauseIntervalGateAndRecoveryCheckpoint() throws {
        // 1. Trainer difficulty grade scaling: caps at ±8% when difficulty < 100%, ±15% at 100%
        XCTAssertEqual(VirtualShiftingEngine.scaledTrainerGrade(roadGradePercent: 12.0, trainerDifficulty: 0.5), 4.0, accuracy: 0.001)
        XCTAssertEqual(VirtualShiftingEngine.scaledTrainerGrade(roadGradePercent: 12.0, trainerDifficulty: 1.0), 12.0, accuracy: 0.001)
        XCTAssertEqual(VirtualShiftingEngine.scaledTrainerGrade(roadGradePercent: 22.0, trainerDifficulty: 1.0), 15.0, accuracy: 0.001)
        XCTAssertEqual(VirtualShiftingEngine.scaledTrainerGrade(roadGradePercent: 6.0, trainerDifficulty: 0.0), 0.0, accuracy: 0.001)

        // 2. Speed-aware exponential grade smoothing: climbs ramp more gently than cresting release
        let climbStep = VirtualShiftingEngine.smoothTrainerGrade(current: 0.0, target: 6.0, speedMPS: 10.0, dt: 0.5)
        let crestStep = VirtualShiftingEngine.smoothTrainerGrade(current: 6.0, target: 0.0, speedMPS: 10.0, dt: 0.5)
        XCTAssertGreaterThan(climbStep, 0.0)
        XCTAssertLessThan(climbStep, 3.0)
        XCTAssertLessThan(crestStep, 2.0)

        // 3. Context-aware auto-pause thresholds (5s hard work vs 15s warmup/recovery/free-ride)
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let cpURL = tempDir.appendingPathComponent("checkpoint.json")
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let sensors = SensorManager()
        let settings = AthleteSettings(ftpWatts: 200)
        let engine = RideSessionEngine(sensorManager: sensors, settings: settings, checkpointURL: cpURL)
        let workout = StructuredWorkout(
            title: "Test Intervals",
            steps: [
                WorkoutStep(kind: .warmup, name: "Warmup", durationSeconds: 60, startPowerFractionFTP: 0.50, endPowerFractionFTP: 0.65),
                WorkoutStep(kind: .intervalOn, name: "Threshold", durationSeconds: 120, startPowerFractionFTP: 0.95),
                WorkoutStep(kind: .intervalOff, name: "Recovery", durationSeconds: 60, startPowerFractionFTP: 0.55)
            ]
        )
        engine.activeWorkout = workout
        engine.currentStepIndex = 0
        XCTAssertEqual(engine.autoPauseThresholdSeconds(), 15)
        engine.currentStepIndex = 1
        XCTAssertEqual(engine.autoPauseThresholdSeconds(), 5)
        engine.currentStepIndex = 2
        XCTAssertEqual(engine.autoPauseThresholdSeconds(), 15)

        // 4. Distance-matched 15s upcoming interval gate
        engine.currentStepIndex = 0
        engine.stepElapsedSeconds = 20 // 40s left -> no gate yet
        XCTAssertNil(engine.computeUpcomingIntervalGate(speedMPS: 10.0))

        engine.stepElapsedSeconds = 50 // 10s left -> gate at 100m ahead colored to Threshold
        let gate = try XCTUnwrap(engine.computeUpcomingIntervalGate(speedMPS: 10.0))
        XCTAssertEqual(gate.secondsRemaining, 10.0, accuracy: 0.01)
        XCTAssertEqual(gate.distanceAheadMeters, 100.0, accuracy: 0.1)
        XCTAssertEqual(gate.nextStepName, "Threshold")
        XCTAssertFalse(gate.isFinishGate)

        engine.currentStepIndex = 2
        engine.stepElapsedSeconds = 52 // 8s left on final step -> Finish gate
        let finishGate = try XCTUnwrap(engine.computeUpcomingIntervalGate(speedMPS: 8.0))
        XCTAssertTrue(finishGate.isFinishGate)
        XCTAssertEqual(finishGate.distanceAheadMeters, 64.0, accuracy: 0.1)

        // 5. Crash recovery checkpoint save & restore across a fresh RideSessionEngine instance
        engine.isRiding = true
        engine.currentStepIndex = 1
        engine.stepElapsedSeconds = 45
        engine.virtualGear = 16
        engine.telemetry.elapsedSeconds = 105
        engine.telemetry.distanceMeters = 980.0
        engine.telemetry.elevationGainMeters = 18.5
        engine.saveRecoveryCheckpointNow()

        let restored = RideSessionEngine(sensorManager: SensorManager(), settings: settings, checkpointURL: cpURL)
        let loadedCP = try XCTUnwrap(restored.recoverableCheckpoint)
        XCTAssertEqual(loadedCP.elapsedSeconds, 105, accuracy: 0.1)
        XCTAssertEqual(loadedCP.distanceMeters, 980.0, accuracy: 0.1)
        XCTAssertEqual(loadedCP.currentStepIndex, 1)
        XCTAssertEqual(loadedCP.virtualGear, 16)

        XCTAssertTrue(restored.resumeFromCheckpoint())
        XCTAssertTrue(restored.isRiding)
        XCTAssertEqual(restored.currentStepIndex, 1)
        XCTAssertEqual(restored.virtualGear, 16)
        XCTAssertEqual(restored.telemetry.distanceMeters, 980.0, accuracy: 0.1)
        restored.discardRide()
        XCTAssertNil(restored.recoverableCheckpoint)

        // 6. Spoken text cue formatting & AthleteSettings backward-compatible AI Coach voice
        let cue1 = RouteCue(distanceMeters: 500, title: "Battle Pass Hill", message: "Steady 5% climb ahead")
        XCTAssertEqual(cue1.spokenText, "Battle Pass Hill. Steady 5% climb ahead")
        let cue2 = RouteCue(distanceMeters: 1000, title: "Grand Army Plaza", message: "Grand Army Plaza")
        XCTAssertEqual(cue2.spokenText, "Grand Army Plaza")
        let defaultSettings = AthleteSettings()
        XCTAssertTrue(defaultSettings.spokenTextCuesEnabled)
        XCTAssertEqual(defaultSettings.coachVoiceStyle, .coachAlex)
        XCTAssertTrue(CoachVoiceStyle.coachAlex.usesCloudNeuralVoice)
        XCTAssertFalse(CoachVoiceStyle.deviceOffline.usesCloudNeuralVoice)
        let legacyDecoded = try JSONDecoder().decode(AthleteSettings.self, from: Data(#"{"ftpWatts":196}"#.utf8))
        XCTAssertTrue(legacyDecoded.spokenTextCuesEnabled)
        XCTAssertEqual(legacyDecoded.coachVoiceStyle, .coachAlex)
        XCTAssertEqual(legacyDecoded.ftpWatts, 196)
        let customVoiceSettings = AthleteSettings(coachVoiceStyle: .coachMaya)
        let reencoded = try JSONEncoder().encode(customVoiceSettings)
        let redecoded = try JSONDecoder().decode(AthleteSettings.self, from: reencoded)
        XCTAssertEqual(redecoded.coachVoiceStyle, .coachMaya)
    }

    func testWidgetSnapshotAggregationAndRoundTrip() throws {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        // Wednesday, Dec 30, 2026
        let wednesday = try XCTUnwrap(CalendarDayKey.date(from: "2026-12-30", calendar: cal))
        let monday = try XCTUnwrap(CalendarDayKey.date(from: "2026-12-28", calendar: cal))
        let tuesday = try XCTUnwrap(CalendarDayKey.date(from: "2026-12-29", calendar: cal))
        let thursdayKey = "2026-12-31"
        let todayKey = "2026-12-30"

        let settings = AthleteSettings(
            unitSystem: .imperial,
            weeklyTargets: WeeklyTrainingTargets(
                strengthSessionsPerWeek: 4,
                swimSessionsPerWeek: 3,
                runSessionsPerWeek: 3,
                bikeSessionsPerWeek: 2,
                enabledSupportDisciplines: [.mobility, .pilates]
            )
        )

        let completed: [MultiSportSession] = [
            MultiSportSession(discipline: .cycling, title: "Sweet Spot", startDate: monday, durationSeconds: 3600),
            MultiSportSession(discipline: .running, title: "Easy 5K", startDate: tuesday, durationSeconds: 1800),
            MultiSportSession(discipline: .lifting, title: "Upper Body", startDate: tuesday, durationSeconds: 2700),
            MultiSportSession(discipline: .mobility, title: "Hip Flow", startDate: wednesday, durationSeconds: 1200)
        ]

        let scheduled: [ScheduledWorkout] = [
            ScheduledWorkout(dayKey: todayKey, discipline: .swimming, title: "Pool 1800 yd", plannedDurationMinutes: 40, isIndoor: true),
            ScheduledWorkout(dayKey: thursdayKey, discipline: .running, title: "Tempo 4 mi", plannedDurationMinutes: 35, isIndoor: false)
        ]

        let races: [ScheduledRace] = [
            ScheduledRace(dayKey: "2027-04-25", name: "NYCRuns Half Marathon", category: .halfMarathon, priority: "A", goalTime: "2:00:00")
        ]

        let weather = WorkoutWeatherInfo(
            temperatureCelsius: 10.0,
            conditionText: "Clear",
            conditionSymbol: "sun.max.fill"
        )

        let snap = WidgetSnapshot.build(
            settings: settings,
            completedSessions: completed,
            scheduledWorkouts: scheduled,
            dayStatuses: [thursdayKey: CalendarDayStatus(dayKey: thursdayKey, reasons: [.restDay])],
            scheduledRaces: races,
            todayWeather: weather,
            referenceDate: wednesday,
            calendar: cal
        )

        XCTAssertEqual(snap.coreDisciplines.count, 4)
        XCTAssertEqual(snap.coreDisciplines.first(where: { $0.discipline == .cycling })?.completed, 1)
        XCTAssertEqual(snap.coreDisciplines.first(where: { $0.discipline == .running })?.completed, 1)
        XCTAssertEqual(snap.coreDisciplines.first(where: { $0.discipline == .lifting })?.completed, 1)
        XCTAssertEqual(snap.supportSessionsCompleted, 1)
        XCTAssertEqual(snap.weeklyTotalCompleted, 4)
        XCTAssertEqual(snap.weeklyTotalGoal, 2) // 2 scheduled workouts this week
        XCTAssertEqual(snap.weekDays.count, 7)
        XCTAssertEqual(snap.weekDays[0].status, .completed) // Mon
        XCTAssertEqual(snap.weekDays[0].accentHex, TrainingDiscipline.cycling.accentHex)
        XCTAssertEqual(snap.weekDays[0].slices.count, 1)
        XCTAssertEqual(snap.weekDays[1].status, .completed) // Tue (2 completed sessions -> 2 filled halves)
        XCTAssertEqual(snap.weekDays[1].slices.count, 2)
        XCTAssertTrue(snap.weekDays[1].slices.allSatisfy(\.isCompleted))
        XCTAssertEqual(snap.weekDays[2].status, .completed) // Wed (1 completed + 1 scheduled incomplete -> 1/2 shaded)
        XCTAssertEqual(snap.weekDays[2].slices.count, 2)
        XCTAssertEqual(snap.weekDays[2].slices.filter(\.isCompleted).count, 1)
        XCTAssertEqual(snap.weekDays[3].status, .offDay)    // Thu (marked rest day)
        XCTAssertEqual(snap.workouts(on: wednesday, calendar: cal).first?.title, "Pool 1800 yd")
        XCTAssertEqual(snap.nextUpcomingWorkout(from: wednesday, excludeToday: true, calendar: cal)?.title, "Tempo 4 mi")
        XCTAssertEqual(snap.nextRace?.name, "NYCRuns Half Marathon")
        XCTAssertEqual(snap.nextRace?.daysUntil(from: wednesday, calendar: cal), 116)
        XCTAssertEqual(snap.nextRace?.formattedCountdown(format: .days, from: wednesday, calendar: cal), "116d")
        XCTAssertEqual(snap.nextRace?.formattedCountdown(format: .monthsAndDays, from: wednesday, calendar: cal), "3mo 26d")
        XCTAssertEqual(snap.nextRace?.targetPaceLabel, "9:09 /mi")

        // Multi-workout slices: thirds (1/3 done) & quarters (2/4 done)
        let friday = try XCTUnwrap(cal.date(byAdding: .day, value: 4, to: monday))
        let fridayKey = CalendarDayKey.key(for: friday, calendar: cal)
        let saturday = try XCTUnwrap(cal.date(byAdding: .day, value: 5, to: monday))
        let saturdayKey = CalendarDayKey.key(for: saturday, calendar: cal)
        let multiScheduled: [ScheduledWorkout] = [
            ScheduledWorkout(dayKey: fridayKey, discipline: .cycling, title: "Morning Bike", plannedDurationMinutes: 45, isIndoor: true),
            ScheduledWorkout(dayKey: fridayKey, discipline: .running, title: "Brick Run", plannedDurationMinutes: 25, isIndoor: false),
            ScheduledWorkout(dayKey: fridayKey, discipline: .lifting, title: "Core Strength", plannedDurationMinutes: 30, isIndoor: true),
            ScheduledWorkout(dayKey: saturdayKey, discipline: .swimming, title: "Pool", plannedDurationMinutes: 40, isCompleted: true, isIndoor: true),
            ScheduledWorkout(dayKey: saturdayKey, discipline: .cycling, title: "Endurance Ride", plannedDurationMinutes: 90, isIndoor: false),
            ScheduledWorkout(dayKey: saturdayKey, discipline: .running, title: "Easy Jog", plannedDurationMinutes: 30, isIndoor: false),
            ScheduledWorkout(dayKey: saturdayKey, discipline: .mobility, title: "Stretch", plannedDurationMinutes: 20, isIndoor: true)
        ]
        let multiCompleted: [MultiSportSession] = [
            MultiSportSession(discipline: .cycling, title: "Morning Bike", startDate: friday, durationSeconds: 2700),
            MultiSportSession(discipline: .running, title: "Easy Jog", startDate: saturday, durationSeconds: 1800)
        ]
        let multiSnap = WidgetSnapshot.build(
            settings: settings,
            completedSessions: multiCompleted,
            scheduledWorkouts: multiScheduled,
            dayStatuses: [:],
            scheduledRaces: [],
            todayWeather: nil,
            referenceDate: friday,
            calendar: cal
        )
        XCTAssertEqual(multiSnap.weeklyTotalGoal, 7)
        XCTAssertEqual(multiSnap.weeklyTotalCompleted, 3)
        XCTAssertEqual(multiSnap.weekDays[4].slices.count, 3) // Fri thirds
        XCTAssertEqual(multiSnap.weekDays[4].slices.filter(\.isCompleted).count, 1) // Only Cycling shaded
        XCTAssertEqual(multiSnap.weekDays[5].slices.count, 4) // Sat quarters
        XCTAssertEqual(multiSnap.weekDays[5].slices.filter(\.isCompleted).count, 2) // Pool + Easy Jog shaded

        // RaceCountdownFormat expanded & edge-case checks
        let dec28 = try XCTUnwrap(CalendarDayKey.date(from: "2026-12-28", calendar: cal))
        let apr25 = try XCTUnwrap(CalendarDayKey.date(from: "2027-04-25", calendar: cal))
        XCTAssertEqual(RaceCountdownFormat.days.formattedCompact(from: dec28, to: apr25, calendar: cal), "118d")
        XCTAssertEqual(RaceCountdownFormat.monthsAndDays.formattedCompact(from: dec28, to: apr25, calendar: cal), "3mo 28d")
        XCTAssertEqual(RaceCountdownFormat.monthsAndDays.formattedExpanded(from: dec28, to: apr25, calendar: cal).primary, "3m 28d")
        XCTAssertEqual(RaceCountdownFormat.days.formattedCompact(from: apr25, to: apr25, calendar: cal), "GO")

        // Codable round-trip
        let encoded = try JSONEncoder().encode(snap)
        let decoded = try JSONDecoder().decode(WidgetSnapshot.self, from: encoded)
        XCTAssertEqual(decoded, snap)
    }

    func testStravaWorkoutImportDecodingAndStreams() throws {
        let activitiesJSON = """
        [
          {
            "id": 12345678901,
            "name": "Prospect Park Tempo",
            "type": "Run",
            "sport_type": "Run",
            "start_date": "2026-12-28T13:00:00Z",
            "moving_time": 2400,
            "elapsed_time": 2460,
            "distance": 8046.7,
            "trainer": false,
            "average_heartrate": 162.4,
            "calories": 580,
            "perceived_exertion": 7.0,
            "start_latlng": [40.6602, -73.9690]
          },
          {
            "id": 12345678902,
            "name": "Zwift Sweet Spot",
            "type": "Ride",
            "sport_type": "VirtualRide",
            "start_date": "2026-12-27T15:00:00Z",
            "moving_time": 3600,
            "elapsed_time": 3600,
            "distance": 32500.0,
            "trainer": true,
            "average_watts": 215.3,
            "average_heartrate": 148.0,
            "kilojoules": 775.0,
            "start_latlng": []
          },
          {
            "id": 12345678903,
            "name": "YMCA Lap Swim",
            "type": "Swim",
            "sport_type": "Swim",
            "start_date": "2026-12-26T12:00:00Z",
            "moving_time": 1800,
            "distance": 1500.0,
            "trainer": false,
            "start_latlng": []
          },
          {
            "id": 12345678904,
            "name": "Core & Mobility",
            "type": "Yoga",
            "sport_type": "Yoga",
            "start_date": "2026-12-25T18:00:00Z",
            "moving_time": 1500,
            "trainer": true
          }
        ]
        """
        let sessions = try StravaSyncService.decodeActivities(from: Data(activitiesJSON.utf8))
        XCTAssertEqual(sessions.count, 4)

        let run = sessions[0]
        XCTAssertEqual(run.discipline, .running)
        XCTAssertEqual(run.title, "Prospect Park Tempo")
        XCTAssertEqual(run.source, "Strava")
        XCTAssertEqual(run.isIndoor, false)
        XCTAssertEqual(run.averageHeartRateBPM, 162)
        XCTAssertEqual(run.effortScore, 7)
        XCTAssertEqual(run.stravaActivityID, 12345678901)
        XCTAssertEqual(run.id, StravaSyncService.stableUUID(forActivityID: 12345678901))

        let ride = sessions[1]
        XCTAssertEqual(ride.discipline, .cycling)
        XCTAssertEqual(ride.isIndoor, true)
        XCTAssertEqual(ride.averagePowerWatts, 215)
        XCTAssertEqual(ride.activeCalories, 775.0)

        let swim = sessions[2]
        XCTAssertEqual(swim.discipline, .swimming)
        XCTAssertEqual(swim.isIndoor, true) // No GPS start -> pool swim

        let yoga = sessions[3]
        XCTAssertEqual(yoga.discipline, .mobility)
        XCTAssertEqual(yoga.isIndoor, true)

        // Verify deduplication with overlapping Apple Health run preserves stravaActivityID & merges metrics
        let healthDup = MultiSportSession(
            discipline: .running,
            title: "Outdoor Run",
            startDate: run.startDate.addingTimeInterval(30),
            durationSeconds: 2410,
            distanceMeters: 8050,
            activeCalories: 590,
            averageHeartRateBPM: 163,
            source: "Apple Health",
            isIndoor: false
        )
        let merged = MultiSportSession.deduplicated([healthDup, run])
        XCTAssertEqual(merged.count, 1)
        XCTAssertEqual(merged[0].stravaActivityID, 12345678901)
        XCTAssertTrue(merged[0].source.contains("Strava"))
        XCTAssertTrue(merged[0].source.contains("Apple Health"))

        // Verify Strava streams decoding
        let streamsJSON = """
        {
          "time": { "data": [0, 60, 120, 180] },
          "heartrate": { "data": [125, 145, 158, 162] },
          "watts": { "data": [180, 210, 225, 220] },
          "velocity_smooth": { "data": [3.1, 3.4, 3.6, 3.5] },
          "altitude": { "data": [20.0, 24.5, 29.0, 26.0] },
          "latlng": { "data": [[40.6602, -73.9690], [40.6612, -73.9680], [40.6625, -73.9675], [40.6635, -73.9668]] }
        }
        """
        let telemetry = StravaSyncService.decodeTelemetryStreams(from: Data(streamsJSON.utf8))
        XCTAssertEqual(telemetry.heartRatePoints.count, 4)
        XCTAssertEqual(telemetry.powerPoints.count, 4)
        XCTAssertEqual(telemetry.speedPoints.count, 4)
        XCTAssertEqual(telemetry.routeCoordinates.count, 4)
        XCTAssertEqual(telemetry.heartRatePoints.last?.elapsedMinutes, 3.0)
        XCTAssertEqual(telemetry.routeCoordinates.first?.latitude, 40.6602)
    }
}



