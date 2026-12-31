import Foundation
#if canImport(AuthenticationServices) && !os(watchOS)
import AuthenticationServices
#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif
#endif

/// Direct Strava API v3 OAuth2, FIT Activity Uploader, and Multi-Sport Workout Importer (iOS + macOS).
/// Uses your personal Strava API app (Client ID & Secret from strava.com/settings/api),
/// stores tokens securely in Keychain, auto-refreshes expired access tokens,
/// uploads full binary `.fit` rides, and imports Strava activities + HR/Power/Pace/GPS streams.
@MainActor
public final class StravaSyncService: NSObject, ObservableObject {
    public enum StravaError: Error, LocalizedError {
        case missingCredentials
        case notConnected
        case missingReadScope
        case authCancelled
        case apiError(String)

        public var errorDescription: String? {
            switch self {
            case .missingCredentials:
                return "Enter your Strava API Client ID and Client Secret in Settings first (create a free personal API app at strava.com/settings/api)."
            case .notConnected:
                return "Connect your Strava account in Settings first."
            case .missingReadScope:
                return "Tap Reconnect Strava in Settings to grant activity read permission so TriFlow can import your Strava workouts."
            case .authCancelled:
                return "Strava sign-in was cancelled."
            case .apiError(let msg):
                return "Strava API error: \(msg)"
            }
        }
    }

    private enum Keys {
        static let clientID = "strava_client_id"
        static let clientSecret = "strava_client_secret"
        static let accessToken = "strava_access_token"
        static let refreshToken = "strava_refresh_token"
        static let expiresAt = "strava_expires_at"
        static let athleteName = "strava_athlete_name"
        static let grantedScope = "strava_granted_scope"
    }

    public static let callbackScheme = "triflow"
    public static let redirectURI = "triflow://strava-callback"
    public static let requestedScope = "activity:read_all,activity:write,read"
    #if canImport(AuthenticationServices) && !os(watchOS)
    public var presentationAnchorProvider: (() -> ASPresentationAnchor)?
    #endif

    @Published public var clientID: String = ""
    @Published public var clientSecret: String = ""
    @Published public var isConnected: Bool = false
    @Published public var hasActivityReadScope: Bool = false
    @Published public var connectedAthleteName: String?
    @Published public var isUploading: Bool = false
    @Published public var isImporting: Bool = false
    @Published public var lastStatusMessage: String?

    public override init() {
        super.init()
        self.clientID = KeychainStore.load(forKey: Keys.clientID) ?? ""
        self.clientSecret = KeychainStore.load(forKey: Keys.clientSecret) ?? ""
        self.connectedAthleteName = KeychainStore.load(forKey: Keys.athleteName)
        self.isConnected = KeychainStore.load(forKey: Keys.refreshToken) != nil
        let savedScope = KeychainStore.load(forKey: Keys.grantedScope) ?? ""
        self.hasActivityReadScope = savedScope.contains("activity:read")
    }

    public func saveCredentials(clientID: String, clientSecret: String) {
        let trimmedID = clientID.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedSecret = clientSecret.trimmingCharacters(in: .whitespacesAndNewlines)
        self.clientID = trimmedID
        self.clientSecret = trimmedSecret
        KeychainStore.save(trimmedID, forKey: Keys.clientID)
        KeychainStore.save(trimmedSecret, forKey: Keys.clientSecret)
    }

    public func disconnect() {
        KeychainStore.delete(forKey: Keys.accessToken)
        KeychainStore.delete(forKey: Keys.refreshToken)
        KeychainStore.delete(forKey: Keys.expiresAt)
        KeychainStore.delete(forKey: Keys.athleteName)
        KeychainStore.delete(forKey: Keys.grantedScope)
        isConnected = false
        hasActivityReadScope = false
        connectedAthleteName = nil
        lastStatusMessage = "Disconnected from Strava."
    }

    /// Launches native `ASWebAuthenticationSession` OAuth2 flow for Strava `activity:read_all,activity:write,read`.
    public func authorize() async throws {
        #if canImport(AuthenticationServices) && !os(watchOS)
        guard !clientID.isEmpty, !clientSecret.isEmpty else {
            throw StravaError.missingCredentials
        }

        var components = URLComponents(string: "https://www.strava.com/oauth/authorize")!
        components.queryItems = [
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "redirect_uri", value: Self.redirectURI),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "approval_prompt", value: (isConnected || !hasActivityReadScope) ? "force" : "auto"),
            URLQueryItem(name: "scope", value: Self.requestedScope)
        ]

        guard let authURL = components.url else {
            throw StravaError.apiError("Invalid OAuth URL.")
        }

        let callbackURL: URL = try await withCheckedThrowingContinuation { continuation in
            let session = ASWebAuthenticationSession(
                url: authURL,
                callbackURLScheme: Self.callbackScheme
            ) { url, error in
                if let error {
                    continuation.resume(throwing: error)
                } else if let url {
                    continuation.resume(returning: url)
                } else {
                    continuation.resume(throwing: StravaError.authCancelled)
                }
            }
            session.presentationContextProvider = self
            session.prefersEphemeralWebBrowserSession = false
            session.start()
        }

        guard let comps = URLComponents(url: callbackURL, resolvingAgainstBaseURL: false),
              let code = comps.queryItems?.first(where: { $0.name == "code" })?.value else {
            throw StravaError.authCancelled
        }

        let returnedScope = comps.queryItems?.first(where: { $0.name == "scope" })?.value ?? Self.requestedScope
        try await exchangeAuthorizationCode(code, grantedScope: returnedScope)
        #else
        throw StravaError.apiError("Strava authorization is available on iPhone and Mac.")
        #endif
    }

    // MARK: - Activity Import (Strava API v3)

    /// Fetches recent multi-sport workouts from Strava (`GET /api/v3/athlete/activities`)
    /// and converts them into TriFlow `MultiSportSession` records ready for automatic deduplication.
    public func fetchRecentActivities(
        days: Int = 60,
        maxPages: Int = 3,
        perPage: Int = 60
    ) async throws -> [MultiSportSession] {
        guard isConnected else { throw StravaError.notConnected }
        isImporting = true
        defer { isImporting = false }

        let token = try await validAccessToken()
        let clampedDays = max(1, min(365, days))
        let afterEpoch = Int(Date().addingTimeInterval(-Double(clampedDays) * 86400).timeIntervalSince1970)
        var imported: [MultiSportSession] = []

        for page in 1...max(1, maxPages) {
            var comps = URLComponents(string: "https://www.strava.com/api/v3/athlete/activities")!
            comps.queryItems = [
                URLQueryItem(name: "after", value: String(afterEpoch)),
                URLQueryItem(name: "per_page", value: String(min(200, max(1, perPage)))),
                URLQueryItem(name: "page", value: String(page))
            ]
            guard let url = comps.url else { break }

            var req = URLRequest(url: url)
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            req.timeoutInterval = 15

            let (data, response) = try await URLSession.shared.data(for: req)
            guard let http = response as? HTTPURLResponse else {
                throw StravaError.apiError("Invalid response from Strava.")
            }
            if http.statusCode == 401 || http.statusCode == 403 {
                hasActivityReadScope = false
                KeychainStore.delete(forKey: Keys.grantedScope)
                throw StravaError.missingReadScope
            }
            guard (200...299).contains(http.statusCode) else {
                let msg = String(data: data, encoding: .utf8) ?? "HTTP \(http.statusCode)"
                throw StravaError.apiError(msg)
            }

            let pageSessions = try Self.decodeActivities(from: data)
            imported.append(contentsOf: pageSessions)
            if pageSessions.count < perPage {
                break
            }
        }

        hasActivityReadScope = true
        lastStatusMessage = imported.isEmpty
            ? "No Strava workouts found in the last \(clampedDays) days."
            : "Imported \(imported.count) workout\(imported.count == 1 ? "" : "s") from Strava."
        return imported.sorted { $0.startDate > $1.startDate }
    }

    /// Fetches per-second time-series streams (Heart Rate, Power, Speed/Pace, GPS Route)
    /// for a Strava activity so tapping any Strava workout shows full charts, HR zones, and route maps.
    public func fetchActivityTelemetryDetail(activityID: Int64) async -> WorkoutTelemetryDetail {
        guard isConnected else { return WorkoutTelemetryDetail() }
        guard let token = try? await validAccessToken() else { return WorkoutTelemetryDetail() }

        var comps = URLComponents(string: "https://www.strava.com/api/v3/activities/\(activityID)/streams")!
        comps.queryItems = [
            URLQueryItem(name: "keys", value: "time,heartrate,watts,velocity_smooth,latlng,altitude"),
            URLQueryItem(name: "key_by_type", value: "true")
        ]
        guard let url = comps.url else { return WorkoutTelemetryDetail() }

        var req = URLRequest(url: url)
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.timeoutInterval = 15

        guard let (data, response) = try? await URLSession.shared.data(for: req),
              let http = response as? HTTPURLResponse,
              (200...299).contains(http.statusCode) else {
            return WorkoutTelemetryDetail()
        }

        return Self.decodeTelemetryStreams(from: data)
    }

    /// Decodes a Strava `/athlete/activities` JSON array into TriFlow `MultiSportSession` items.
    public nonisolated static func decodeActivities(from data: Data) throws -> [MultiSportSession] {
        let rawList = try JSONDecoder().decode([StravaSummaryActivity].self, from: data)
        let isoWithFraction = ISO8601DateFormatter()
        isoWithFraction.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let isoBasic = ISO8601DateFormatter()
        isoBasic.formatOptions = [.withInternetDateTime]

        return rawList.compactMap { item -> MultiSportSession? in
            let parsedDate = isoWithFraction.date(from: item.start_date)
                ?? isoBasic.date(from: item.start_date)
            guard let startDate = parsedDate else { return nil }

            let sportRaw = (item.sport_type ?? item.type ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard let (discipline, inferredIndoor) = mapSportType(
                sportRaw,
                trainerFlag: item.trainer ?? false,
                hasGPSStart: (item.start_latlng?.count ?? 0) >= 2
            ) else {
                return nil
            }

            let duration = TimeInterval(max(item.moving_time ?? 0, item.elapsed_time ?? 0))
            let effectiveDuration = item.moving_time.map { $0 > 0 ? TimeInterval($0) : duration } ?? duration
            guard effectiveDuration > 0 else { return nil }

            let distance: Double? = {
                guard let d = item.distance, d > 1 else { return nil }
                return d
            }()

            // Strava summary activities include `calories` on detailed fetches and `kilojoules` on rides
            // (for cycling mechanical work, 1 kJ ≈ 1 active kcal at ~24% gross metabolic efficiency).
            let activeCals: Double? = {
                if let c = item.calories, c > 0 { return c }
                if let kj = item.kilojoules, kj > 0 { return kj }
                return nil
            }()

            let avgWatts: Int? = {
                if let w = item.average_watts, w > 0 { return Int(w.rounded()) }
                if let np = item.weighted_average_watts, np > 0 { return Int(np.rounded()) }
                return nil
            }()

            let avgHR: Int? = {
                guard let hr = item.average_heartrate, hr > 0 else { return nil }
                return Int(hr.rounded())
            }()

            let effort: Int? = {
                guard let rpe = item.perceived_exertion, rpe >= 1 else { return nil }
                return max(1, min(10, Int(rpe.rounded())))
            }()

            let cleanTitle = item.name.trimmingCharacters(in: .whitespacesAndNewlines)
            return MultiSportSession(
                id: stableUUID(forActivityID: item.id),
                discipline: discipline,
                title: cleanTitle.isEmpty ? discipline.displayName : cleanTitle,
                startDate: startDate,
                durationSeconds: effectiveDuration,
                distanceMeters: distance,
                activeCalories: activeCals,
                averagePowerWatts: avgWatts,
                averageHeartRateBPM: avgHR,
                effortScore: effort,
                notes: "",
                source: "Strava",
                isIndoor: inferredIndoor,
                weather: nil,
                stravaActivityID: item.id
            )
        }
    }

    /// Decodes Strava `/activities/{id}/streams?key_by_type=true` JSON into a `WorkoutTelemetryDetail`.
    public nonisolated static func decodeTelemetryStreams(from data: Data) -> WorkoutTelemetryDetail {
        guard let streams = try? JSONDecoder().decode(StravaStreamSet.self, from: data) else {
            return WorkoutTelemetryDetail()
        }

        let times = streams.time?.data ?? []

        func buildSeries(_ values: [Double]?) -> [WorkoutSeriesPoint] {
            guard let values, !values.isEmpty else { return [] }
            let count = times.isEmpty ? values.count : min(times.count, values.count)
            guard count > 0 else { return [] }
            let step = max(1, count / 150)
            var result: [WorkoutSeriesPoint] = []
            result.reserveCapacity(min(count, 160))
            var idx = 0
            for i in stride(from: 0, to: count, by: step) {
                let elapsedMins = times.isEmpty ? Double(i) / 60.0 : max(0, times[i] / 60.0)
                result.append(WorkoutSeriesPoint(id: idx, elapsedMinutes: elapsedMins, value: values[i]))
                idx += 1
            }
            return result
        }

        let hrPoints = buildSeries(streams.heartrate?.data)
        let powerPoints = buildSeries(streams.watts?.data)
        let speedPoints = buildSeries(streams.velocity_smooth?.data)

        var routeCoords: [WorkoutRouteCoordinate] = []
        if let latlngs = streams.latlng?.data, !latlngs.isEmpty {
            let alts = streams.altitude?.data ?? []
            let step = max(1, latlngs.count / 250)
            routeCoords.reserveCapacity(min(latlngs.count, 260))
            for i in stride(from: 0, to: latlngs.count, by: step) {
                let pair = latlngs[i]
                guard pair.count >= 2 else { continue }
                let alt = i < alts.count ? alts[i] : 0
                routeCoords.append(WorkoutRouteCoordinate(latitude: pair[0], longitude: pair[1], altitudeMeters: alt))
            }
        }

        return WorkoutTelemetryDetail(
            heartRatePoints: hrPoints,
            powerPoints: powerPoints,
            speedPoints: speedPoints,
            routeCoordinates: routeCoords
        )
    }

    /// Maps Strava `sport_type` / `type` strings into TriFlow's `TrainingDiscipline` and indoor/outdoor flag.
    public nonisolated static func mapSportType(
        _ raw: String,
        trainerFlag: Bool,
        hasGPSStart: Bool
    ) -> (TrainingDiscipline, Bool)? {
        let key = raw.lowercased()
        switch key {
        case "virtualride":
            return (.cycling, true)
        case "ride", "gravelride", "mountainbikeride", "ebikeride", "emountainbikeride", "handcycle", "velomobile":
            return (.cycling, trainerFlag)
        case "virtualrun":
            return (.running, true)
        case "run", "trailrun":
            return (.running, trainerFlag)
        case "swim":
            return (.swimming, trainerFlag || !hasGPSStart)
        case "weighttraining", "crossfit", "workout", "highintensityintervaltraining":
            return (.lifting, true)
        case "walk":
            return (.walking, trainerFlag)
        case "hike":
            return (.hiking, false)
        case "yoga":
            return (.yoga, true)
        case "pilates":
            return (.pilates, true)
        default:
            if key.contains("ride") || key.contains("cycl") || key.contains("bike") {
                return (.cycling, trainerFlag || key.contains("virtual"))
            }
            if key.contains("run") {
                return (.running, trainerFlag || key.contains("virtual"))
            }
            if key.contains("swim") {
                return (.swimming, trainerFlag || !hasGPSStart)
            }
            if key.contains("walk") {
                return (.walking, trainerFlag)
            }
            if key.contains("hike") {
                return (.hiking, false)
            }
            if key.contains("yoga") {
                return (.yoga, true)
            }
            if key.contains("pilates") {
                return (.pilates, true)
            }
            if key.contains("stretch") || key.contains("mobility") {
                return (.mobility, true)
            }
            if key.contains("core") {
                return (.coreStability, true)
            }
            return nil
        }
    }

    /// Deterministic UUID derived from Strava's 64-bit activity ID so repeated imports never duplicate rows.
    public nonisolated static func stableUUID(forActivityID id: Int64) -> UUID {
        let hex = String(format: "%012llX", UInt64(bitPattern: id) & 0x0000_FFFF_FFFF_FFFF)
        return UUID(uuidString: "57415641-0000-4000-8000-\(hex)") ?? UUID()
    }

    /// Uploads a completed `RideRecord` as a binary `.fit` file to Strava API v3.
    public func uploadRide(_ ride: RideRecord) async throws -> Int64? {
        guard isConnected else { throw StravaError.notConnected }
        isUploading = true
        defer { isUploading = false }

        let token = try await validAccessToken()
        let fitData = FITEncoder.encode(ride: ride)

        let boundary = "Boundary-\(UUID().uuidString)"
        var request = URLRequest(url: URL(string: "https://www.strava.com/api/v3/uploads")!)
        request.httpMethod = "POST"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")

        var descriptionParts: [String] = []
        if !ride.notes.isEmpty { descriptionParts.append(ride.notes) }
        descriptionParts.append("Exertion: \(ride.effortScore)/10 • NP \(ride.stats.normalizedPowerWatts)W • TSS \(Int(ride.stats.trainingStressScore.rounded()))")
        if let chest = ride.stats.averageChestHeartRateBPM, let watch = ride.stats.averageWatchHeartRateBPM {
            descriptionParts.append("Polar H10 avg \(chest) bpm vs Apple Watch avg \(watch) bpm")
        }
        descriptionParts.append("Recorded with TriFlow")

        var body = Data()
        func appendField(name: String, value: String) {
            body.append(Data("--\(boundary)\r\n".utf8))
            body.append(Data("Content-Disposition: form-data; name=\"\(name)\"\r\n\r\n".utf8))
            body.append(Data("\(value)\r\n".utf8))
        }

        appendField(name: "data_type", value: "fit")
        appendField(name: "name", value: ride.title)
        appendField(name: "description", value: descriptionParts.joined(separator: "\n"))
        appendField(name: "trainer", value: "1")
        appendField(name: "sport_type", value: ride.worldMode == .dataOnly ? "Ride" : "VirtualRide")
        appendField(name: "external_id", value: "triflow-\(ride.id.uuidString).fit")

        body.append(Data("--\(boundary)\r\n".utf8))
        body.append(Data("Content-Disposition: form-data; name=\"file\"; filename=\"triflow-ride.fit\"\r\n".utf8))
        body.append(Data("Content-Type: application/octet-stream\r\n\r\n".utf8))
        body.append(fitData)
        body.append(Data("\r\n--\(boundary)--\r\n".utf8))

        request.httpBody = body

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            let msg = String(data: data, encoding: .utf8) ?? "Upload rejected"
            throw StravaError.apiError(msg)
        }

        let uploadResp = try JSONDecoder().decode(StravaUploadResponse.self, from: data)
        if let err = uploadResp.error, !err.isEmpty {
            throw StravaError.apiError(err)
        }

        // Poll briefly for Strava to finish processing the FIT file
        var activityID = uploadResp.activity_id
        if activityID == nil {
            for _ in 0..<5 {
                try? await Task.sleep(for: .seconds(2))
                if let polled = try? await pollUpload(id: uploadResp.id, token: token) {
                    if let err = polled.error, !err.isEmpty {
                        throw StravaError.apiError(err)
                    }
                    if let aid = polled.activity_id {
                        activityID = aid
                        break
                    }
                }
            }
        }

        lastStatusMessage = activityID != nil
            ? "Uploaded to Strava (Activity #\(activityID!))"
            : "Uploaded to Strava (processing...)"
        return activityID
    }

    // MARK: - Token Management

    private func exchangeAuthorizationCode(_ code: String, grantedScope: String) async throws {
        var req = URLRequest(url: URL(string: "https://www.strava.com/oauth/token")!)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let payload: [String: String] = [
            "client_id": clientID,
            "client_secret": clientSecret,
            "code": code,
            "grant_type": "authorization_code"
        ]
        req.httpBody = try JSONSerialization.data(withJSONObject: payload)

        let (data, response) = try await URLSession.shared.data(for: req)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw StravaError.apiError(String(data: data, encoding: .utf8) ?? "Token exchange failed")
        }

        let tokenResp = try JSONDecoder().decode(StravaTokenResponse.self, from: data)
        storeTokens(tokenResp, grantedScope: grantedScope)
    }

    private func validAccessToken() async throws -> String {
        if let token = KeychainStore.load(forKey: Keys.accessToken),
           let expStr = KeychainStore.load(forKey: Keys.expiresAt),
           let exp = TimeInterval(expStr),
           Date().timeIntervalSince1970 < exp - 120 {
            return token
        }

        guard let refreshToken = KeychainStore.load(forKey: Keys.refreshToken),
              !clientID.isEmpty, !clientSecret.isEmpty else {
            throw StravaError.notConnected
        }

        var req = URLRequest(url: URL(string: "https://www.strava.com/oauth/token")!)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let payload: [String: String] = [
            "client_id": clientID,
            "client_secret": clientSecret,
            "refresh_token": refreshToken,
            "grant_type": "refresh_token"
        ]
        req.httpBody = try JSONSerialization.data(withJSONObject: payload)

        let (data, response) = try await URLSession.shared.data(for: req)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw StravaError.apiError("Failed to refresh Strava token.")
        }

        let tokenResp = try JSONDecoder().decode(StravaTokenResponse.self, from: data)
        storeTokens(tokenResp, grantedScope: nil)
        return tokenResp.access_token
    }

    private func storeTokens(_ resp: StravaTokenResponse, grantedScope: String?) {
        KeychainStore.save(resp.access_token, forKey: Keys.accessToken)
        KeychainStore.save(resp.refresh_token, forKey: Keys.refreshToken)
        KeychainStore.save(String(resp.expires_at), forKey: Keys.expiresAt)
        if let grantedScope, !grantedScope.isEmpty {
            KeychainStore.save(grantedScope, forKey: Keys.grantedScope)
            hasActivityReadScope = grantedScope.contains("activity:read")
        }
        if let athlete = resp.athlete {
            let fullName = [athlete.firstname, athlete.lastname].compactMap { $0 }.joined(separator: " ")
            if !fullName.isEmpty {
                KeychainStore.save(fullName, forKey: Keys.athleteName)
                connectedAthleteName = fullName
            }
        }
        isConnected = true
        lastStatusMessage = "Connected to Strava"
    }

    private func pollUpload(id: Int64, token: String) async throws -> StravaUploadResponse {
        var req = URLRequest(url: URL(string: "https://www.strava.com/api/v3/uploads/\(id)")!)
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let (data, _) = try await URLSession.shared.data(for: req)
        return try JSONDecoder().decode(StravaUploadResponse.self, from: data)
    }
}

#if canImport(AuthenticationServices) && !os(watchOS)
extension StravaSyncService: ASWebAuthenticationPresentationContextProviding {
    nonisolated public func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        return MainActor.assumeIsolated {
            self.presentationAnchorProvider?() ?? ASPresentationAnchor()
        }
    }
}
#endif

private struct StravaTokenResponse: Decodable {
    struct Athlete: Decodable {
        let firstname: String?
        let lastname: String?
    }
    let access_token: String
    let refresh_token: String
    let expires_at: TimeInterval
    let athlete: Athlete?
}

private struct StravaUploadResponse: Decodable {
    let id: Int64
    let status: String?
    let error: String?
    let activity_id: Int64?
}

private struct StravaSummaryActivity: Decodable {
    let id: Int64
    let name: String
    let type: String?
    let sport_type: String?
    let start_date: String
    let moving_time: Int?
    let elapsed_time: Int?
    let distance: Double?
    let trainer: Bool?
    let average_watts: Double?
    let weighted_average_watts: Double?
    let average_heartrate: Double?
    let kilojoules: Double?
    let calories: Double?
    let perceived_exertion: Double?
    let start_latlng: [Double]?
}

private struct StravaStreamSet: Decodable {
    struct DoubleStream: Decodable {
        let data: [Double]
    }
    struct LatLngStream: Decodable {
        let data: [[Double]]
    }
    let time: DoubleStream?
    let heartrate: DoubleStream?
    let watts: DoubleStream?
    let velocity_smooth: DoubleStream?
    let altitude: DoubleStream?
    let latlng: LatLngStream?
}
