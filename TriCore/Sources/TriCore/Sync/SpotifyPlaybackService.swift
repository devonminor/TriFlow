import Foundation
import CryptoKit
#if canImport(AuthenticationServices) && !os(watchOS)
import AuthenticationServices
#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif
#endif

/// Curated training soundtrack pick (Runna official session playlists & start-to-finish cycling albums).
public struct CuratedAudioPick: Identifiable, Hashable, Sendable {
    public enum Category: String, CaseIterable, Identifiable, Sendable {
        case runna = "Runna Mixes"
        case cycling = "Cycling Albums"

        public var id: String { rawValue }
    }

    public enum MediaKind: String, Sendable {
        case album
        case playlist
    }

    public let id: String
    public let title: String
    public let artistOrCreator: String
    public let category: Category
    public let kind: MediaKind
    public let zoneTag: String
    public let bpmLabel: String
    public let description: String
    public let searchQuery: String
    public let accentHex: String
    public let symbolName: String

    public init(
        id: String,
        title: String,
        artistOrCreator: String,
        category: Category,
        kind: MediaKind,
        zoneTag: String,
        bpmLabel: String,
        description: String,
        searchQuery: String,
        accentHex: String,
        symbolName: String
    ) {
        self.id = id
        self.title = title
        self.artistOrCreator = artistOrCreator
        self.category = category
        self.kind = kind
        self.zoneTag = zoneTag
        self.bpmLabel = bpmLabel
        self.description = description
        self.searchQuery = searchQuery
        self.accentHex = accentHex
        self.symbolName = symbolName
    }

    /// Official Runna training playlists (Easy, Tempo, Intervals, Hills, Long, Race)
    /// plus 8 iconic front-to-back cycling albums tuned for indoor trainer sessions.
    public static let curatedLibrary: [CuratedAudioPick] = [
        // MARK: Runna Official Session Mixes
        CuratedAudioPick(
            id: "runna-easy",
            title: "Runna Easy Runs",
            artistOrCreator: "Runna",
            category: .runna,
            kind: .playlist,
            zoneTag: "Z2 Base",
            bpmLabel: "155–165 BPM",
            description: "Feel-good aerobic flow for relaxed Zone 2 spins and recovery runs.",
            searchQuery: "Runna Easy Runs",
            accentHex: "#34C759",
            symbolName: "figure.run"
        ),
        CuratedAudioPick(
            id: "runna-tempo",
            title: "Runna Tempo",
            artistOrCreator: "Runna",
            category: .runna,
            kind: .playlist,
            zoneTag: "Z3–Z4 Tempo",
            bpmLabel: "168–176 BPM",
            description: "Locked-in driving beats built for sustained threshold & sweet-spot blocks.",
            searchQuery: "Runna Tempo",
            accentHex: "#00B4D8",
            symbolName: "metronome.fill"
        ),
        CuratedAudioPick(
            id: "runna-intervals",
            title: "Runna Intervals",
            artistOrCreator: "Runna",
            category: .runna,
            kind: .playlist,
            zoneTag: "VO2 Max",
            bpmLabel: "175–185 BPM",
            description: "High-energy drops to push through hard ERG repeats and surges.",
            searchQuery: "Runna Intervals",
            accentHex: "#FF6B35",
            symbolName: "bolt.fill"
        ),
        CuratedAudioPick(
            id: "runna-hills",
            title: "Runna Hills",
            artistOrCreator: "Runna",
            category: .runna,
            kind: .playlist,
            zoneTag: "Climbs",
            bpmLabel: "165–175 BPM",
            description: "Gritty momentum tracks for steep climbs and out-of-the-saddle efforts.",
            searchQuery: "Runna Hills",
            accentHex: "#F59E0B",
            symbolName: "mountain.2.fill"
        ),
        CuratedAudioPick(
            id: "runna-long",
            title: "Runna Long Runs",
            artistOrCreator: "Runna",
            category: .runna,
            kind: .playlist,
            zoneTag: "Endurance",
            bpmLabel: "160–170 BPM",
            description: "Steady long-form groove to keep cadence smooth on 60–120 min sessions.",
            searchQuery: "Runna Long Runs",
            accentHex: "#3B82F6",
            symbolName: "road.lanes"
        ),
        CuratedAudioPick(
            id: "runna-race",
            title: "Runna Race",
            artistOrCreator: "Runna",
            category: .runna,
            kind: .playlist,
            zoneTag: "Race Day",
            bpmLabel: "175–185 BPM",
            description: "Peak-hype race anthems for FTP tests, time trials, and PR attempts.",
            searchQuery: "Runna Race",
            accentHex: "#EF4444",
            symbolName: "flag.checkered"
        ),

        // MARK: Curated Start-to-Finish Cycling Albums
        CuratedAudioPick(
            id: "cycle-discovery",
            title: "Discovery",
            artistOrCreator: "Daft Punk",
            category: .cycling,
            kind: .album,
            zoneTag: "Z2–Z3 Flow",
            bpmLabel: "122–128 BPM",
            description: "Seamless French house classic that locks your legs straight into 90 RPM.",
            searchQuery: "Discovery Daft Punk",
            accentHex: "#00B4D8",
            symbolName: "sparkles"
        ),
        CuratedAudioPick(
            id: "cycle-alive2007",
            title: "Alive 2007",
            artistOrCreator: "Daft Punk",
            category: .cycling,
            kind: .album,
            zoneTag: "Threshold / VO2",
            bpmLabel: "126–135 BPM",
            description: "Non-stop live arena energy engineered for hard interval sessions.",
            searchQuery: "Alive 2007 Daft Punk",
            accentHex: "#EC4899",
            symbolName: "waveform.path.ecg"
        ),
        CuratedAudioPick(
            id: "cycle-solace",
            title: "Solace",
            artistOrCreator: "RÜFÜS DU SOL",
            category: .cycling,
            kind: .album,
            zoneTag: "Z2 Endurance",
            bpmLabel: "118–124 BPM",
            description: "Hypnotic melodic house built for deep aero focus on long base rides.",
            searchQuery: "Solace RUFUS DU SOL",
            accentHex: "#14B8A6",
            symbolName: "wind"
        ),
        CuratedAudioPick(
            id: "cycle-amomentapart",
            title: "A Moment Apart",
            artistOrCreator: "ODESZA",
            category: .cycling,
            kind: .album,
            zoneTag: "Sweet Spot",
            bpmLabel: "115–130 BPM",
            description: "Cinematic builds and soaring drumlines tailored for long climbs.",
            searchQuery: "A Moment Apart ODESZA",
            accentHex: "#6366F1",
            symbolName: "sun.horizon.fill"
        ),
        CuratedAudioPick(
            id: "cycle-actuallife3",
            title: "Actual Life 3",
            artistOrCreator: "Fred again..",
            category: .cycling,
            kind: .album,
            zoneTag: "Tempo",
            bpmLabel: "124–134 BPM",
            description: "Euphoric UK house & garage pulse that makes 45 minutes vanish.",
            searchQuery: "Actual Life 3 Fred again",
            accentHex: "#38BDF8",
            symbolName: "bolt.heart.fill"
        ),
        CuratedAudioPick(
            id: "cycle-cross",
            title: "Cross (†)",
            artistOrCreator: "Justice",
            category: .cycling,
            kind: .album,
            zoneTag: "Hills / Sprint",
            bpmLabel: "120–130 BPM",
            description: "Punchy electro-rock basslines for attacking steep grades and sprints.",
            searchQuery: "Cross Justice",
            accentHex: "#F59E0B",
            symbolName: "flame.fill"
        ),
        CuratedAudioPick(
            id: "cycle-settle",
            title: "Settle",
            artistOrCreator: "Disclosure",
            category: .cycling,
            kind: .album,
            zoneTag: "Cadence 90",
            bpmLabel: "122–128 BPM",
            description: "Crisp 4-on-the-floor grooves ideal for spinning fast and steady.",
            searchQuery: "Settle Disclosure",
            accentHex: "#A855F7",
            symbolName: "music.note.list"
        ),
        CuratedAudioPick(
            id: "cycle-dawnfm",
            title: "Dawn FM",
            artistOrCreator: "The Weeknd",
            category: .cycling,
            kind: .album,
            zoneTag: "Z2 Steady",
            bpmLabel: "116–124 BPM",
            description: "Gapless synth-pop album that flows front-to-back with zero dead air.",
            searchQuery: "Dawn FM The Weeknd",
            accentHex: "#0EA5E9",
            symbolName: "radio.fill"
        )
    ]
}

/// Live Spotify playback state (current track, album art, progress, and active volume/device).
public struct SpotifyPlaybackState: Equatable, Sendable {
    public var isPlaying: Bool
    public var trackTitle: String
    public var artistName: String
    public var albumName: String
    public var artworkURL: URL?
    public var trackURI: String?
    public var contextURI: String?
    public var progressMs: Int
    public var durationMs: Int
    public var volumePercent: Int
    public var activeDeviceID: String?
    public var activeDeviceName: String?

    public init(
        isPlaying: Bool = false,
        trackTitle: String = "",
        artistName: String = "",
        albumName: String = "",
        artworkURL: URL? = nil,
        trackURI: String? = nil,
        contextURI: String? = nil,
        progressMs: Int = 0,
        durationMs: Int = 0,
        volumePercent: Int = 70,
        activeDeviceID: String? = nil,
        activeDeviceName: String? = nil
    ) {
        self.isPlaying = isPlaying
        self.trackTitle = trackTitle
        self.artistName = artistName
        self.albumName = albumName
        self.artworkURL = artworkURL
        self.trackURI = trackURI
        self.contextURI = contextURI
        self.progressMs = progressMs
        self.durationMs = durationMs
        self.volumePercent = volumePercent
        self.activeDeviceID = activeDeviceID
        self.activeDeviceName = activeDeviceName
    }

    public var hasTrack: Bool { !trackTitle.isEmpty }

    public var progressFraction: Double {
        guard durationMs > 0 else { return 0 }
        return min(1.0, max(0.0, Double(progressMs) / Double(durationMs)))
    }
}

/// A Spotify album or playlist returned from Saved Library or Search.
public struct SpotifyMediaItem: Identifiable, Hashable, Sendable {
    public let id: String
    public let uri: String
    public let title: String
    public let subtitle: String
    public let artworkURL: URL?
    public let kind: CuratedAudioPick.MediaKind
    public let trackCount: Int?

    public init(
        id: String,
        uri: String,
        title: String,
        subtitle: String,
        artworkURL: URL? = nil,
        kind: CuratedAudioPick.MediaKind,
        trackCount: Int? = nil
    ) {
        self.id = id
        self.uri = uri
        self.title = title
        self.subtitle = subtitle
        self.artworkURL = artworkURL
        self.kind = kind
        self.trackCount = trackCount
    }
}

/// An available Spotify Connect playback device (iPhone, Mac, speaker, etc.).
public struct SpotifyConnectDevice: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let type: String
    public let isActive: Bool
    public let volumePercent: Int?

    public init(id: String, name: String, type: String, isActive: Bool, volumePercent: Int?) {
        self.id = id
        self.name = name
        self.type = type
        self.isActive = isActive
        self.volumePercent = volumePercent
    }
}

/// Native Spotify Web API OAuth2 PKCE controller (zero Client Secret needed on device; iOS + macOS).
/// Supports:
/// - Play / Pause, Next / Previous track, Volume Up / Down (0–100%)
/// - Playing curated Runna playlists & Cycling albums (auto-resolved via live Spotify Search)
/// - Browsing & playing your Saved Spotify Albums, Playlists, and live Spotify Search results
/// - Switching Spotify Connect playback devices
@MainActor
public final class SpotifyPlaybackService: NSObject, ObservableObject {
    public enum SpotifyError: Error, LocalizedError {
        case missingClientID
        case notConnected
        case authCancelled
        case noActiveDevice
        case premiumRequired
        case apiError(String)

        public var errorDescription: String? {
            switch self {
            case .missingClientID:
                return "Enter your free Spotify Client ID in Settings first (developer.spotify.com/dashboard, Redirect URI: triflow://spotify-callback)."
            case .notConnected:
                return "Connect your Spotify account in Settings to control playback."
            case .authCancelled:
                return "Spotify sign-in was cancelled."
            case .noActiveDevice:
                return "No active Spotify device found. Open Spotify on your iPhone or Mac once to wake playback, then tap Play again."
            case .premiumRequired:
                return "Spotify Premium is required by Spotify's API for remote playback & album switching."
            case .apiError(let msg):
                return "Spotify error: \(msg)"
            }
        }
    }

    private enum Keys {
        static let clientID = "spotify_client_id"
        static let accessToken = "spotify_access_token"
        static let refreshToken = "spotify_refresh_token"
        static let expiresAt = "spotify_expires_at"
        static let displayName = "spotify_display_name"
    }

    public static let callbackScheme = "triflow"
    public static let redirectURI = "triflow://spotify-callback"
    private static let scopes = [
        "user-read-playback-state",
        "user-modify-playback-state",
        "user-read-currently-playing",
        "user-library-read",
        "playlist-read-private",
        "playlist-read-collaborative"
    ].joined(separator: " ")

    @Published public var clientID: String = ""
    @Published public var isConnected: Bool = false
    @Published public var connectedDisplayName: String?
    @Published public var playback: SpotifyPlaybackState = SpotifyPlaybackState()
    @Published public var savedAlbums: [SpotifyMediaItem] = []
    @Published public var userPlaylists: [SpotifyMediaItem] = []
    @Published public var searchResults: [SpotifyMediaItem] = []
    @Published public var devices: [SpotifyConnectDevice] = []
    @Published public var isLoadingLibrary: Bool = false
    @Published public var isSearching: Bool = false
    @Published public var statusMessage: String?

    private var pollingTask: Task<Void, Never>?

    public override init() {
        super.init()
        self.clientID = KeychainStore.load(forKey: Keys.clientID) ?? ""
        self.connectedDisplayName = KeychainStore.load(forKey: Keys.displayName)
        self.isConnected = KeychainStore.load(forKey: Keys.refreshToken) != nil
    }

    public func saveClientID(_ newClientID: String) {
        let trimmed = newClientID.trimmingCharacters(in: .whitespacesAndNewlines)
        self.clientID = trimmed
        KeychainStore.save(trimmed, forKey: Keys.clientID)
    }

    public func disconnect() {
        stopPolling()
        KeychainStore.delete(forKey: Keys.accessToken)
        KeychainStore.delete(forKey: Keys.refreshToken)
        KeychainStore.delete(forKey: Keys.expiresAt)
        KeychainStore.delete(forKey: Keys.displayName)
        isConnected = false
        connectedDisplayName = nil
        playback = SpotifyPlaybackState()
        savedAlbums = []
        userPlaylists = []
        devices = []
        statusMessage = "Disconnected from Spotify."
    }

    // MARK: - OAuth2 PKCE Sign-In (No Client Secret Needed)

    public func authorize() async throws {
        #if canImport(AuthenticationServices) && !os(watchOS)
        let trimmedID = clientID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedID.isEmpty else { throw SpotifyError.missingClientID }

        let verifier = Self.generateCodeVerifier()
        let challenge = Self.codeChallenge(for: verifier)

        var comps = URLComponents(string: "https://accounts.spotify.com/authorize")!
        comps.queryItems = [
            URLQueryItem(name: "client_id", value: trimmedID),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "redirect_uri", value: Self.redirectURI),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "code_challenge", value: challenge),
            URLQueryItem(name: "scope", value: Self.scopes),
            URLQueryItem(name: "show_dialog", value: "false")
        ]

        guard let authURL = comps.url else {
            throw SpotifyError.apiError("Invalid Spotify authorize URL.")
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
                    continuation.resume(throwing: SpotifyError.authCancelled)
                }
            }
            session.presentationContextProvider = self
            session.prefersEphemeralWebBrowserSession = false
            session.start()
        }

        guard let cbComps = URLComponents(url: callbackURL, resolvingAgainstBaseURL: false),
              let code = cbComps.queryItems?.first(where: { $0.name == "code" })?.value else {
            throw SpotifyError.authCancelled
        }

        try await exchangeAuthorizationCode(code, verifier: verifier, clientID: trimmedID)
        await fetchUserProfile()
        await refreshPlaybackState()
        await refreshLibrary()
        #else
        throw SpotifyError.apiError("Spotify sign-in is available on iPhone and Mac.")
        #endif
    }

    // MARK: - Live Polling

    public func startPolling() {
        guard isConnected, pollingTask == nil else { return }
        pollingTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { break }
                await self.refreshPlaybackState()
                try? await Task.sleep(for: .seconds(4))
            }
        }
    }

    public func stopPolling() {
        pollingTask?.cancel()
        pollingTask = nil
    }

    // MARK: - Playback Controls (Play/Pause, Skip, Volume, Context)

    public func togglePlayPause() async {
        do {
            if playback.isPlaying {
                try await sendPlayerRequest(path: "/v1/me/player/pause", method: "PUT")
                playback.isPlaying = false
            } else {
                try await sendPlayerRequest(path: "/v1/me/player/play", method: "PUT")
                playback.isPlaying = true
            }
            statusMessage = nil
            try? await Task.sleep(for: .milliseconds(350))
            await refreshPlaybackState()
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    public func nextTrack() async {
        do {
            try await sendPlayerRequest(path: "/v1/me/player/next", method: "POST")
            statusMessage = nil
            try? await Task.sleep(for: .milliseconds(450))
            await refreshPlaybackState()
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    public func previousTrack() async {
        do {
            try await sendPlayerRequest(path: "/v1/me/player/previous", method: "POST")
            statusMessage = nil
            try? await Task.sleep(for: .milliseconds(450))
            await refreshPlaybackState()
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    public func setVolume(percent: Int) async {
        let clamped = max(0, min(100, percent))
        playback.volumePercent = clamped
        do {
            try await sendPlayerRequest(path: "/v1/me/player/volume?volume_percent=\(clamped)", method: "PUT")
            statusMessage = nil
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    public func adjustVolume(delta: Int) async {
        await setVolume(percent: playback.volumePercent + delta)
    }

    public func playContext(uri: String, title: String? = nil) async {
        do {
            let body = try JSONSerialization.data(withJSONObject: ["context_uri": uri])
            try await sendPlayerRequest(path: "/v1/me/player/play", method: "PUT", jsonBody: body)
            playback.isPlaying = true
            playback.contextURI = uri
            if let title {
                statusMessage = "Playing \(title) on Spotify"
            } else {
                statusMessage = nil
            }
            try? await Task.sleep(for: .milliseconds(550))
            await refreshPlaybackState()
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    /// Resolves a curated Runna playlist or Cycling album via Spotify Search and starts playing it immediately.
    public func playCuratedPick(_ pick: CuratedAudioPick) async {
        guard isConnected else {
            statusMessage = SpotifyError.notConnected.localizedDescription
            return
        }
        do {
            let items = try await performSearch(query: pick.searchQuery, types: [pick.kind], limit: 3)
            if let match = items.first {
                await playContext(uri: match.uri, title: match.title)
            } else {
                statusMessage = "Couldn't find \"\(pick.title)\" on Spotify right now."
            }
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    public func transferPlayback(to device: SpotifyConnectDevice) async {
        do {
            let body = try JSONSerialization.data(withJSONObject: [
                "device_ids": [device.id],
                "play": playback.isPlaying
            ])
            try await sendPlayerRequest(path: "/v1/me/player", method: "PUT", jsonBody: body)
            playback.activeDeviceID = device.id
            playback.activeDeviceName = device.name
            if let vol = device.volumePercent { playback.volumePercent = vol }
            statusMessage = "Switched playback to \(device.name)"
            try? await Task.sleep(for: .milliseconds(450))
            await refreshPlaybackState()
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    // MARK: - Playback State, Devices, Library & Search

    public func refreshPlaybackState() async {
        guard isConnected else { return }
        do {
            let token = try await validAccessToken()
            var req = URLRequest(url: URL(string: "https://api.spotify.com/v1/me/player")!)
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            let (data, response) = try await URLSession.shared.data(for: req)
            guard let http = response as? HTTPURLResponse else { return }
            if http.statusCode == 204 {
                playback.isPlaying = false
                return
            }
            guard (200...299).contains(http.statusCode),
                  let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                return
            }

            var next = playback
            next.isPlaying = (json["is_playing"] as? Bool) ?? false
            next.progressMs = (json["progress_ms"] as? Int) ?? 0
            if let ctx = json["context"] as? [String: Any] {
                next.contextURI = ctx["uri"] as? String
            }
            if let dev = json["device"] as? [String: Any] {
                next.activeDeviceID = dev["id"] as? String
                next.activeDeviceName = dev["name"] as? String
                if let vol = dev["volume_percent"] as? Int {
                    next.volumePercent = vol
                }
            }
            if let item = json["item"] as? [String: Any] {
                next.trackTitle = (item["name"] as? String) ?? ""
                next.trackURI = item["uri"] as? String
                next.durationMs = (item["duration_ms"] as? Int) ?? 0
                if let artists = item["artists"] as? [[String: Any]] {
                    next.artistName = artists.compactMap { $0["name"] as? String }.joined(separator: ", ")
                }
                if let album = item["album"] as? [String: Any] {
                    next.albumName = (album["name"] as? String) ?? ""
                    if let images = album["images"] as? [[String: Any]],
                       let urlStr = (images.first(where: { (($0["width"] as? Int) ?? 0) <= 320 }) ?? images.first)?["url"] as? String {
                        next.artworkURL = URL(string: urlStr)
                    }
                }
            }
            playback = next
        } catch {
            // Keep last known playback state quietly during background polls
        }
    }

    public func refreshDevices() async {
        guard isConnected else { return }
        do {
            let token = try await validAccessToken()
            var req = URLRequest(url: URL(string: "https://api.spotify.com/v1/me/player/devices")!)
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            let (data, response) = try await URLSession.shared.data(for: req)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode),
                  let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let list = json["devices"] as? [[String: Any]] else { return }

            devices = list.compactMap { d in
                guard let id = d["id"] as? String, let name = d["name"] as? String else { return nil }
                return SpotifyConnectDevice(
                    id: id,
                    name: name,
                    type: (d["type"] as? String) ?? "Device",
                    isActive: (d["is_active"] as? Bool) ?? false,
                    volumePercent: d["volume_percent"] as? Int
                )
            }
        } catch {}
    }

    public func refreshLibrary() async {
        guard isConnected else { return }
        isLoadingLibrary = true
        defer { isLoadingLibrary = false }

        async let albumsTask: [SpotifyMediaItem] = fetchSavedAlbums()
        async let playlistsTask: [SpotifyMediaItem] = fetchUserPlaylists()
        await refreshDevices()

        let (albums, playlists) = await (albumsTask, playlistsTask)
        savedAlbums = albums
        userPlaylists = playlists
    }

    public func search(query: String) async {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            searchResults = []
            return
        }
        guard isConnected else {
            statusMessage = SpotifyError.notConnected.localizedDescription
            return
        }
        isSearching = true
        defer { isSearching = false }
        do {
            searchResults = try await performSearch(query: trimmed, types: [.album, .playlist], limit: 12)
            statusMessage = nil
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    // MARK: - Internal API & PKCE Helpers

    private func fetchSavedAlbums() async -> [SpotifyMediaItem] {
        do {
            let token = try await validAccessToken()
            var req = URLRequest(url: URL(string: "https://api.spotify.com/v1/me/albums?limit=25")!)
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            let (data, response) = try await URLSession.shared.data(for: req)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode),
                  let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let items = json["items"] as? [[String: Any]] else { return [] }

            return items.compactMap { entry in
                guard let album = entry["album"] as? [String: Any],
                      let id = album["id"] as? String,
                      let uri = album["uri"] as? String,
                      let name = album["name"] as? String else { return nil }
                let artists = (album["artists"] as? [[String: Any]])?.compactMap { $0["name"] as? String }.joined(separator: ", ") ?? ""
                let imgs = album["images"] as? [[String: Any]]
                let artURL = ((imgs?.first(where: { (($0["width"] as? Int) ?? 0) <= 320 }) ?? imgs?.first)?["url"] as? String).flatMap(URL.init(string:))
                let count = album["total_tracks"] as? Int
                return SpotifyMediaItem(id: id, uri: uri, title: name, subtitle: artists, artworkURL: artURL, kind: .album, trackCount: count)
            }
        } catch {
            return []
        }
    }

    private func fetchUserPlaylists() async -> [SpotifyMediaItem] {
        do {
            let token = try await validAccessToken()
            var req = URLRequest(url: URL(string: "https://api.spotify.com/v1/me/playlists?limit=25")!)
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            let (data, response) = try await URLSession.shared.data(for: req)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode),
                  let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let items = json["items"] as? [[String: Any]] else { return [] }

            return items.compactMap { pl in
                guard let id = pl["id"] as? String,
                      let uri = pl["uri"] as? String,
                      let name = pl["name"] as? String else { return nil }
                let owner = (pl["owner"] as? [String: Any])?["display_name"] as? String ?? "Playlist"
                let imgs = pl["images"] as? [[String: Any]]
                let artURL = (imgs?.first?["url"] as? String).flatMap(URL.init(string:))
                let count = (pl["tracks"] as? [String: Any])?["total"] as? Int
                return SpotifyMediaItem(id: id, uri: uri, title: name, subtitle: owner, artworkURL: artURL, kind: .playlist, trackCount: count)
            }
        } catch {
            return []
        }
    }

    private func performSearch(
        query: String,
        types: [CuratedAudioPick.MediaKind],
        limit: Int
    ) async throws -> [SpotifyMediaItem] {
        let token = try await validAccessToken()
        var comps = URLComponents(string: "https://api.spotify.com/v1/search")!
        comps.queryItems = [
            URLQueryItem(name: "q", value: query),
            URLQueryItem(name: "type", value: types.map(\.rawValue).joined(separator: ",")),
            URLQueryItem(name: "limit", value: "\(limit)")
        ]
        guard let url = comps.url else { return [] }
        var req = URLRequest(url: url)
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let (data, response) = try await URLSession.shared.data(for: req)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode),
              let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw SpotifyError.apiError("Spotify search failed.")
        }

        var out: [SpotifyMediaItem] = []
        if let albums = (json["albums"] as? [String: Any])?["items"] as? [[String: Any]] {
            for a in albums {
                guard let id = a["id"] as? String,
                      let uri = a["uri"] as? String,
                      let name = a["name"] as? String else { continue }
                let artists = (a["artists"] as? [[String: Any]])?.compactMap { $0["name"] as? String }.joined(separator: ", ") ?? ""
                let imgs = a["images"] as? [[String: Any]]
                let artURL = ((imgs?.first(where: { (($0["width"] as? Int) ?? 0) <= 320 }) ?? imgs?.first)?["url"] as? String).flatMap(URL.init(string:))
                out.append(SpotifyMediaItem(id: "alb-\(id)", uri: uri, title: name, subtitle: artists, artworkURL: artURL, kind: .album, trackCount: a["total_tracks"] as? Int))
            }
        }
        if let playlists = (json["playlists"] as? [String: Any])?["items"] as? [[String: Any]] {
            for p in playlists {
                guard let id = p["id"] as? String,
                      let uri = p["uri"] as? String,
                      let name = p["name"] as? String else { continue }
                let owner = (p["owner"] as? [String: Any])?["display_name"] as? String ?? "Spotify"
                let imgs = p["images"] as? [[String: Any]]
                let artURL = (imgs?.first?["url"] as? String).flatMap(URL.init(string:))
                let count = (p["tracks"] as? [String: Any])?["total"] as? Int
                out.append(SpotifyMediaItem(id: "pl-\(id)", uri: uri, title: name, subtitle: owner, artworkURL: artURL, kind: .playlist, trackCount: count))
            }
        }
        return out
    }

    private func sendPlayerRequest(path: String, method: String, jsonBody: Data? = nil) async throws {
        guard isConnected else { throw SpotifyError.notConnected }
        let token = try await validAccessToken()

        func execute(withDeviceID deviceID: String?) async throws -> (Data, HTTPURLResponse) {
            var fullPath = "https://api.spotify.com\(path)"
            if let deviceID, !deviceID.isEmpty {
                fullPath += fullPath.contains("?") ? "&device_id=\(deviceID)" : "?device_id=\(deviceID)"
            }
            var req = URLRequest(url: URL(string: fullPath)!)
            req.httpMethod = method
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            if let jsonBody {
                req.setValue("application/json", forHTTPHeaderField: "Content-Type")
                req.httpBody = jsonBody
            }
            let (data, response) = try await URLSession.shared.data(for: req)
            guard let http = response as? HTTPURLResponse else {
                throw SpotifyError.apiError("Invalid response.")
            }
            return (data, http)
        }

        let (data, http) = try await execute(withDeviceID: playback.activeDeviceID)
        if (200...299).contains(http.statusCode) { return }

        // If no active device, look up available devices and retry on the first available device!
        if http.statusCode == 404 {
            await refreshDevices()
            if let first = devices.first {
                let (_, retryHTTP) = try await execute(withDeviceID: first.id)
                if (200...299).contains(retryHTTP.statusCode) {
                    playback.activeDeviceID = first.id
                    playback.activeDeviceName = first.name
                    return
                }
            }
            throw SpotifyError.noActiveDevice
        }
        if http.statusCode == 403 {
            throw SpotifyError.premiumRequired
        }
        let bodyMsg = String(data: data, encoding: .utf8) ?? "HTTP \(http.statusCode)"
        throw SpotifyError.apiError(bodyMsg)
    }

    private func fetchUserProfile() async {
        do {
            let token = try await validAccessToken()
            var req = URLRequest(url: URL(string: "https://api.spotify.com/v1/me")!)
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            let (data, response) = try await URLSession.shared.data(for: req)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode),
                  let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }
            if let name = json["display_name"] as? String, !name.isEmpty {
                connectedDisplayName = name
                KeychainStore.save(name, forKey: Keys.displayName)
            }
        } catch {}
    }

    private func exchangeAuthorizationCode(_ code: String, verifier: String, clientID: String) async throws {
        var req = URLRequest(url: URL(string: "https://accounts.spotify.com/api/token")!)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")

        var comps = URLComponents()
        comps.queryItems = [
            URLQueryItem(name: "grant_type", value: "authorization_code"),
            URLQueryItem(name: "code", value: code),
            URLQueryItem(name: "redirect_uri", value: Self.redirectURI),
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "code_verifier", value: verifier)
        ]
        req.httpBody = Data((comps.percentEncodedQuery ?? "").utf8)

        let (data, response) = try await URLSession.shared.data(for: req)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            let msg = String(data: data, encoding: .utf8) ?? "Token exchange failed"
            throw SpotifyError.apiError(msg)
        }
        try saveTokenResponse(data)
    }

    private func validAccessToken() async throws -> String {
        if let token = KeychainStore.load(forKey: Keys.accessToken),
           let expStr = KeychainStore.load(forKey: Keys.expiresAt),
           let exp = TimeInterval(expStr),
           Date().timeIntervalSince1970 < exp - 90 {
            return token
        }

        guard let refreshToken = KeychainStore.load(forKey: Keys.refreshToken), !clientID.isEmpty else {
            throw SpotifyError.notConnected
        }

        var req = URLRequest(url: URL(string: "https://accounts.spotify.com/api/token")!)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")

        var comps = URLComponents()
        comps.queryItems = [
            URLQueryItem(name: "grant_type", value: "refresh_token"),
            URLQueryItem(name: "refresh_token", value: refreshToken),
            URLQueryItem(name: "client_id", value: clientID)
        ]
        req.httpBody = Data((comps.percentEncodedQuery ?? "").utf8)

        let (data, response) = try await URLSession.shared.data(for: req)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw SpotifyError.apiError("Spotify session expired — reconnect in Settings.")
        }
        try saveTokenResponse(data)
        guard let fresh = KeychainStore.load(forKey: Keys.accessToken) else {
            throw SpotifyError.notConnected
        }
        return fresh
    }

    private func saveTokenResponse(_ data: Data) throws {
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let access = json["access_token"] as? String else {
            throw SpotifyError.apiError("Malformed Spotify token response.")
        }
        let expiresIn = (json["expires_in"] as? Double) ?? 3600
        let exp = Date().timeIntervalSince1970 + expiresIn
        KeychainStore.save(access, forKey: Keys.accessToken)
        KeychainStore.save(String(exp), forKey: Keys.expiresAt)
        if let refresh = json["refresh_token"] as? String, !refresh.isEmpty {
            KeychainStore.save(refresh, forKey: Keys.refreshToken)
        }
        isConnected = true
    }

    /// Generates a cryptographically secure RFC 7636 PKCE verifier (64 URL-safe chars).
    nonisolated public static func generateCodeVerifier() -> String {
        let alphabet = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        var bytes = [UInt8](repeating: 0, count: 64)
        for i in bytes.indices { bytes[i] = UInt8.random(in: 0...255) }
        return String(bytes.map { alphabet[Int($0) % alphabet.count] })
    }

    /// Computes S256 Base64URL PKCE challenge from `verifier`.
    nonisolated public static func codeChallenge(for verifier: String) -> String {
        let hash = SHA256.hash(data: Data(verifier.utf8))
        return Data(hash)
            .base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}

#if canImport(AuthenticationServices) && !os(watchOS)
extension SpotifyPlaybackService: ASWebAuthenticationPresentationContextProviding {
    public func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        #if os(iOS)
        return UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first(where: \.isKeyWindow) ?? ASPresentationAnchor()
        #elseif os(macOS)
        return NSApplication.shared.keyWindow ?? NSApplication.shared.windows.first ?? ASPresentationAnchor()
        #else
        return ASPresentationAnchor()
        #endif
    }
}
#endif
