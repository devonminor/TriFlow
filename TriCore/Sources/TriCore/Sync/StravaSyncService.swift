import Foundation
#if canImport(AuthenticationServices) && !os(watchOS)
import AuthenticationServices
#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif
#endif

/// Direct Strava API v3 OAuth2 & FIT Activity Uploader (iOS + macOS).
/// Uses your personal Strava API app (Client ID & Secret from strava.com/settings/api),
/// stores tokens securely in Keychain, auto-refreshes expired access tokens,
/// and uploads full binary `.fit` rides (with power, cadence, HR, elevation & GPS track) as VirtualRide.
@MainActor
public final class StravaSyncService: NSObject, ObservableObject {
    public enum StravaError: Error, LocalizedError {
        case missingCredentials
        case notConnected
        case authCancelled
        case apiError(String)

        public var errorDescription: String? {
            switch self {
            case .missingCredentials:
                return "Enter your Strava API Client ID and Client Secret in Settings first (create a free personal API app at strava.com/settings/api)."
            case .notConnected:
                return "Connect your Strava account in Settings first."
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
    }

    public static let callbackScheme = "triflow"
    public static let redirectURI = "triflow://strava-callback"

    @Published public var clientID: String = ""
    @Published public var clientSecret: String = ""
    @Published public var isConnected: Bool = false
    @Published public var connectedAthleteName: String?
    @Published public var isUploading: Bool = false
    @Published public var lastStatusMessage: String?

    public override init() {
        super.init()
        self.clientID = KeychainStore.load(forKey: Keys.clientID) ?? ""
        self.clientSecret = KeychainStore.load(forKey: Keys.clientSecret) ?? ""
        self.connectedAthleteName = KeychainStore.load(forKey: Keys.athleteName)
        self.isConnected = KeychainStore.load(forKey: Keys.refreshToken) != nil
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
        isConnected = false
        connectedAthleteName = nil
        lastStatusMessage = "Disconnected from Strava."
    }

    /// Launches native `ASWebAuthenticationSession` OAuth2 flow for Strava `activity:write,read`.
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
            URLQueryItem(name: "approval_prompt", value: "auto"),
            URLQueryItem(name: "scope", value: "activity:write,read")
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

        try await exchangeAuthorizationCode(code)
        #else
        throw StravaError.apiError("Strava authorization is available on iPhone and Mac.")
        #endif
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

    private func exchangeAuthorizationCode(_ code: String) async throws {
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
        storeTokens(tokenResp)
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
        storeTokens(tokenResp)
        return tokenResp.access_token
    }

    private func storeTokens(_ resp: StravaTokenResponse) {
        KeychainStore.save(resp.access_token, forKey: Keys.accessToken)
        KeychainStore.save(resp.refresh_token, forKey: Keys.refreshToken)
        KeychainStore.save(String(resp.expires_at), forKey: Keys.expiresAt)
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
        #if os(iOS)
        return MainActor.assumeIsolated {
            UIApplication.shared.connectedScenes
                .compactMap { $0 as? UIWindowScene }
                .flatMap(\.windows)
                .first(where: \.isKeyWindow) ?? ASPresentationAnchor()
        }
        #elseif os(macOS)
        return MainActor.assumeIsolated {
            NSApplication.shared.keyWindow ?? ASPresentationAnchor()
        }
        #endif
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
