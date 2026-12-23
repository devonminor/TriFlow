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

/// Curated training soundtrack pick (official Runna Spotify user playlists & start-to-finish cycling albums).
public struct CuratedAudioPick: Identifiable, Hashable, Sendable {
    /// Verified official Runna Spotify user ID (`https://open.spotify.com/user/p8u4bg39u8ew4b58wtkpj73f8`).
    public static let officialRunnaSpotifyUserID = "p8u4bg39u8ew4b58wtkpj73f8"

    public enum Category: String, CaseIterable, Identifiable, Sendable {
        case runna = "Runna Mixes"
        case cycling = "Cycling Albums"

        public var id: String { rawValue }
    }

    public enum MediaKind: String, Codable, Sendable {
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
    public let spotifyURI: String?
    public let webURL: URL?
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
        spotifyURI: String? = nil,
        webURL: URL? = nil,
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
        self.spotifyURI = spotifyURI
        self.webURL = webURL
        self.accentHex = accentHex
        self.symbolName = symbolName
    }

    /// All 16 official public playlists owned strictly by the official Runna Spotify user (`p8u4bg39u8ew4b58wtkpj73f8`),
    /// plus 8 iconic front-to-back cycling albums tuned for indoor trainer sessions.
    public static let curatedLibrary: [CuratedAudioPick] = [
        // MARK: Official Runna Spotify User (p8u4bg39u8ew4b58wtkpj73f8) — Exact 16 Public Playlists
        CuratedAudioPick(
            id: "runna-easy-run",
            title: "The Easy Run",
            artistOrCreator: "Runna (Official)",
            category: .runna,
            kind: .playlist,
            zoneTag: "Z2 Base",
            bpmLabel: "Official Runna",
            description: "Official Runna playlist for relaxed Zone 2 aerobic runs and recovery spins.",
            searchQuery: "The Easy Run Runna",
            spotifyURI: "spotify:playlist:4lwg1FaEJ0243HYjEnplvQ",
            webURL: URL(string: "https://open.spotify.com/playlist/4lwg1FaEJ0243HYjEnplvQ"),
            accentHex: "#34C759",
            symbolName: "figure.run"
        ),
        CuratedAudioPick(
            id: "runna-speed-run",
            title: "The Speed Run",
            artistOrCreator: "Runna (Official)",
            category: .runna,
            kind: .playlist,
            zoneTag: "Tempo / Intervals",
            bpmLabel: "Official Runna",
            description: "High-energy Runna tracks for speed sessions, intervals, and threshold ERG blocks.",
            searchQuery: "The Speed Run Runna",
            spotifyURI: "spotify:playlist:3KlYVgP0NQ8hED1LlgAb34",
            webURL: URL(string: "https://open.spotify.com/playlist/3KlYVgP0NQ8hED1LlgAb34"),
            accentHex: "#FF6B35",
            symbolName: "bolt.fill"
        ),
        CuratedAudioPick(
            id: "runna-long-run",
            title: "The Long Run",
            artistOrCreator: "Runna (Official)",
            category: .runna,
            kind: .playlist,
            zoneTag: "Endurance",
            bpmLabel: "Official Runna",
            description: "Steady long-form Runna endurance playlist built to carry you through long sessions.",
            searchQuery: "The Long Run Runna",
            spotifyURI: "spotify:playlist:75VuUeDoJxY4MzEocqeSqR",
            webURL: URL(string: "https://open.spotify.com/playlist/75VuUeDoJxY4MzEocqeSqR"),
            accentHex: "#3B82F6",
            symbolName: "road.lanes"
        ),
        CuratedAudioPick(
            id: "runna-strength-session",
            title: "The Strength Session",
            artistOrCreator: "Runna (Official)",
            category: .runna,
            kind: .playlist,
            zoneTag: "Strength",
            bpmLabel: "Official Runna",
            description: "Official Runna gym & lifting soundtrack for your 4×/week strength sessions.",
            searchQuery: "The Strength Session Runna",
            spotifyURI: "spotify:playlist:1UhpLtfQmzq1qFBgZC0COk",
            webURL: URL(string: "https://open.spotify.com/playlist/1UhpLtfQmzq1qFBgZC0COk"),
            accentHex: "#F59E0B",
            symbolName: "dumbbell.fill"
        ),
        CuratedAudioPick(
            id: "runna-final-mile",
            title: "The Final Mile",
            artistOrCreator: "Runna (Official)",
            category: .runna,
            kind: .playlist,
            zoneTag: "Kick / Finish",
            bpmLabel: "Official Runna",
            description: "All-out closing anthems for the final push, sprint finish, or last ERG interval.",
            searchQuery: "The Final Mile Runna",
            spotifyURI: "spotify:playlist:368XWvt3GUVursUFGq3LD8",
            webURL: URL(string: "https://open.spotify.com/playlist/368XWvt3GUVursUFGq3LD8"),
            accentHex: "#EF4444",
            symbolName: "flag.checkered"
        ),
        CuratedAudioPick(
            id: "runna-the-5k",
            title: "The 5K",
            artistOrCreator: "Runna (Official)",
            category: .runna,
            kind: .playlist,
            zoneTag: "5K Pace",
            bpmLabel: "Official Runna",
            description: "Fast, punchy official Runna mix tuned for 5K race pace and VO2 efforts.",
            searchQuery: "The 5K Runna",
            spotifyURI: "spotify:playlist:1v3qWG6UUyckQrTFPymVj9",
            webURL: URL(string: "https://open.spotify.com/playlist/1v3qWG6UUyckQrTFPymVj9"),
            accentHex: "#EC4899",
            symbolName: "flame.fill"
        ),
        CuratedAudioPick(
            id: "runna-the-10k",
            title: "The 10K",
            artistOrCreator: "Runna (Official)",
            category: .runna,
            kind: .playlist,
            zoneTag: "10K Pace",
            bpmLabel: "Official Runna",
            description: "Official Runna 10K rhythm playlist — great for Olympic triathlon run prep.",
            searchQuery: "The 10K Runna",
            spotifyURI: "spotify:playlist:60Ie3UFElHjO6SBc1MvMnE",
            webURL: URL(string: "https://open.spotify.com/playlist/60Ie3UFElHjO6SBc1MvMnE"),
            accentHex: "#00B4D8",
            symbolName: "metronome.fill"
        ),
        CuratedAudioPick(
            id: "runna-half-marathon",
            title: "The Half Marathon",
            artistOrCreator: "Runna (Official)",
            category: .runna,
            kind: .playlist,
            zoneTag: "13.1 / 70.3",
            bpmLabel: "Official Runna",
            description: "Official Runna half-marathon build playlist — ideal for 70.3 endurance blocks.",
            searchQuery: "The Half Marathon Runna",
            spotifyURI: "spotify:playlist:1dhAgupHz7ejq2yqARoa40",
            webURL: URL(string: "https://open.spotify.com/playlist/1dhAgupHz7ejq2yqARoa40"),
            accentHex: "#8B5CF6",
            symbolName: "figure.run.circle.fill"
        ),
        CuratedAudioPick(
            id: "runna-26-2-miles",
            title: "26.2 Miles",
            artistOrCreator: "Runna (Official)",
            category: .runna,
            kind: .playlist,
            zoneTag: "Marathon",
            bpmLabel: "Official Runna",
            description: "Official Runna full-marathon playlist for deep aerobic miles and long rides.",
            searchQuery: "26.2 Miles Runna",
            spotifyURI: "spotify:playlist:00JbM6F4Z2EeYOe19lTelh",
            webURL: URL(string: "https://open.spotify.com/playlist/00JbM6F4Z2EeYOe19lTelh"),
            accentHex: "#06B6D4",
            symbolName: "trophy.fill"
        ),
        CuratedAudioPick(
            id: "runna-start-line",
            title: "The Start Line",
            artistOrCreator: "Runna (Official)",
            category: .runna,
            kind: .playlist,
            zoneTag: "Warm-Up",
            bpmLabel: "Official Runna",
            description: "Pre-race & warm-up hype playlist straight from the official Runna account.",
            searchQuery: "The Start Line Runna",
            spotifyURI: "spotify:playlist:2Wteiu1km65OjTU8xMtEuY",
            webURL: URL(string: "https://open.spotify.com/playlist/2Wteiu1km65OjTU8xMtEuY"),
            accentHex: "#10B981",
            symbolName: "play.fill"
        ),
        CuratedAudioPick(
            id: "runna-yoga-session",
            title: "The Yoga Session",
            artistOrCreator: "Runna (Official)",
            category: .runna,
            kind: .playlist,
            zoneTag: "Mobility",
            bpmLabel: "Official Runna",
            description: "Calm official Runna soundtrack for post-ride stretching, mobility, and recovery.",
            searchQuery: "The Yoga Session Runna",
            spotifyURI: "spotify:playlist:0UkWm0O4xjLPZ7VPXb54Wi",
            webURL: URL(string: "https://open.spotify.com/playlist/0UkWm0O4xjLPZ7VPXb54Wi"),
            accentHex: "#A78BFA",
            symbolName: "figure.mind.and.body"
        ),
        CuratedAudioPick(
            id: "runna-fall-in-love",
            title: "Fall In Love With Running",
            artistOrCreator: "Runna (Official)",
            category: .runna,
            kind: .playlist,
            zoneTag: "Feel-Good",
            bpmLabel: "Official Runna",
            description: "Uplifting official Runna mix for enjoyable base days and shakeout sessions.",
            searchQuery: "Fall In Love With Running Runna",
            spotifyURI: "spotify:playlist:6gXkklOmAvD1OgVOYOUmSt",
            webURL: URL(string: "https://open.spotify.com/playlist/6gXkklOmAvD1OgVOYOUmSt"),
            accentHex: "#F43F5E",
            symbolName: "heart.fill"
        ),
        CuratedAudioPick(
            id: "runna-new-to-running",
            title: "New to Running Playlist",
            artistOrCreator: "Runna (Official)",
            category: .runna,
            kind: .playlist,
            zoneTag: "Base Build",
            bpmLabel: "Official Runna",
            description: "Accessible, upbeat official Runna playlist for building steady consistency.",
            searchQuery: "New to Running Playlist Runna",
            spotifyURI: "spotify:playlist:6cTXvjCb5JRZ6whx6dPPo9",
            webURL: URL(string: "https://open.spotify.com/playlist/6cTXvjCb5JRZ6whx6dPPo9"),
            accentHex: "#22C55E",
            symbolName: "sparkles"
        ),
        CuratedAudioPick(
            id: "runna-return-to-running",
            title: "Return to Running Playlist",
            artistOrCreator: "Runna (Official)",
            category: .runna,
            kind: .playlist,
            zoneTag: "Comeback",
            bpmLabel: "Official Runna",
            description: "Official Runna comeback mix for easing back in after rest, illness, or travel.",
            searchQuery: "Return to Running Playlist Runna",
            spotifyURI: "spotify:playlist:58uT3UahspZuICNTU8tCZS",
            webURL: URL(string: "https://open.spotify.com/playlist/58uT3UahspZuICNTU8tCZS"),
            accentHex: "#14B8A6",
            symbolName: "arrow.counterclockwise"
        ),
        CuratedAudioPick(
            id: "runna-paris-marathon",
            title: "Paris Marathon",
            artistOrCreator: "Runna (Official)",
            category: .runna,
            kind: .playlist,
            zoneTag: "Race Special",
            bpmLabel: "Official Runna",
            description: "Official Runna Paris Marathon race-day playlist.",
            searchQuery: "Paris Marathon Runna",
            spotifyURI: "spotify:playlist:0ALA4vhbLZSiC9Q2IbLxce",
            webURL: URL(string: "https://open.spotify.com/playlist/0ALA4vhbLZSiC9Q2IbLxce"),
            accentHex: "#60A5FA",
            symbolName: "globe.europe.africa.fill"
        ),
        CuratedAudioPick(
            id: "runna-manchester-marathon",
            title: "Manchester Marathon",
            artistOrCreator: "Runna (Official)",
            category: .runna,
            kind: .playlist,
            zoneTag: "Race Special",
            bpmLabel: "Official Runna",
            description: "Official Runna Manchester Marathon race-day playlist.",
            searchQuery: "Manchester Marathon Runna",
            spotifyURI: "spotify:playlist:3s5tcDDUByzs8NBJVZy3rV",
            webURL: URL(string: "https://open.spotify.com/playlist/3s5tcDDUByzs8NBJVZy3rV"),
            accentHex: "#F97316",
            symbolName: "flag.fill"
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
    public var activeDeviceType: String?
    public var activeDeviceSupportsVolume: Bool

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
        activeDeviceName: String? = nil,
        activeDeviceType: String? = nil,
        activeDeviceSupportsVolume: Bool = false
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
        self.activeDeviceType = activeDeviceType
        self.activeDeviceSupportsVolume = activeDeviceSupportsVolume
    }

    public var hasTrack: Bool { !trackTitle.isEmpty }

    /// True only when Spotify's Web API actually supports remote volume control on the active device
    /// (e.g., Mac, Spotify Connect speaker, TV — never iPhone/iPad where iOS rejects remote volume).
    public var supportsRemoteVolumeAPI: Bool {
        guard activeDeviceSupportsVolume, activeDeviceID != nil else { return false }
        let kind = (activeDeviceType ?? "").lowercased()
        return kind != "smartphone" && kind != "tablet"
    }

    public var progressFraction: Double {
        guard durationMs > 0 else { return 0 }
        return min(1.0, max(0.0, Double(progressMs) / Double(durationMs)))
    }
}

/// A Spotify album or playlist returned from Saved Library, Official Runna, Starred, or Search.
public struct SpotifyMediaItem: Identifiable, Hashable, Codable, Sendable {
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

/// A saved/liked Spotify track from the user's Liked Songs collection (`GET /v1/me/tracks`).
public struct SpotifyTrackItem: Identifiable, Hashable, Sendable {
    public let id: String
    public let uri: String
    public let title: String
    public let artistName: String
    public let albumName: String
    public let artworkURL: URL?

    public init(
        id: String,
        uri: String,
        title: String,
        artistName: String,
        albumName: String,
        artworkURL: URL? = nil
    ) {
        self.id = id
        self.uri = uri
        self.title = title
        self.artistName = artistName
        self.albumName = albumName
        self.artworkURL = artworkURL
    }
}

/// An available Spotify Connect playback device (iPhone, Mac, speaker, etc.).
public struct SpotifyConnectDevice: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let type: String
    public let isActive: Bool
    public let volumePercent: Int?
    public let supportsVolume: Bool

    public init(
        id: String,
        name: String,
        type: String,
        isActive: Bool,
        volumePercent: Int?,
        supportsVolume: Bool = false
    ) {
        self.id = id
        self.name = name
        self.type = type
        self.isActive = isActive
        self.volumePercent = volumePercent
        self.supportsVolume = supportsVolume
    }
}

/// Native Spotify Web API OAuth2 PKCE controller (zero Client Secret needed on device; iOS + macOS).
/// Supports:
/// - Play / Pause, Next / Previous track, smart single Volume slider, and Spotify Connect device switching
/// - Playing your Liked Songs (Play or Shuffle), Starred playlists/albums, Saved Playlists & Albums, and Search
/// - Playing all 16 official Runna playlists (`p8u4bg39u8ew4b58wtkpj73f8`) & curated Cycling albums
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
        static let starredItems = "com.triflow.spotify_starred_items_v1"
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
    @Published public var officialRunnaPlaylists: [SpotifyMediaItem] = []
    @Published public var likedSongs: [SpotifyTrackItem] = []
    @Published public var likedSongsTotal: Int = 0
    @Published public var starredItems: [SpotifyMediaItem] = []
    @Published public var searchResults: [SpotifyMediaItem] = []
    @Published public var devices: [SpotifyConnectDevice] = []
    @Published public var isLoadingLibrary: Bool = false
    @Published public var isSearching: Bool = false
    @Published public var statusMessage: String?

    private var pollingTask: Task<Void, Never>?
    #if canImport(AuthenticationServices) && !os(watchOS)
    private var activeAuthSession: ASWebAuthenticationSession?
    #endif

    public override init() {
        super.init()
        self.clientID = KeychainStore.load(forKey: Keys.clientID) ?? ""
        self.connectedDisplayName = KeychainStore.load(forKey: Keys.displayName)
        self.isConnected = KeychainStore.load(forKey: Keys.refreshToken) != nil
        if let data = UserDefaults.standard.data(forKey: Keys.starredItems),
           let decoded = try? JSONDecoder().decode([SpotifyMediaItem].self, from: data) {
            self.starredItems = decoded
        }
    }

    public func isStarred(uri: String) -> Bool {
        starredItems.contains { $0.uri == uri }
    }

    public func toggleStar(_ item: SpotifyMediaItem) {
        if let idx = starredItems.firstIndex(where: { $0.uri == item.uri }) {
            starredItems.remove(at: idx)
        } else {
            starredItems.insert(item, at: 0)
        }
        saveStarredItems()
    }

    public func toggleStar(pick: CuratedAudioPick) {
        let uri = pick.spotifyURI ?? "triflow:pick:\(pick.id)"
        let item = SpotifyMediaItem(
            id: pick.id,
            uri: uri,
            title: pick.title,
            subtitle: pick.artistOrCreator,
            artworkURL: nil,
            kind: pick.kind,
            trackCount: nil
        )
        toggleStar(item)
    }

    public var sortedUserPlaylists: [SpotifyMediaItem] {
        let starredSet = Set(starredItems.map(\.uri))
        let pinned = userPlaylists.filter { starredSet.contains($0.uri) }
        let rest = userPlaylists.filter { !starredSet.contains($0.uri) }
        return pinned + rest
    }

    private func saveStarredItems() {
        if let data = try? JSONEncoder().encode(starredItems) {
            UserDefaults.standard.set(data, forKey: Keys.starredItems)
        }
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
        officialRunnaPlaylists = []
        likedSongs = []
        likedSongsTotal = 0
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
            URLQueryItem(name: "show_dialog", value: "true")
        ]

        guard let authURL = comps.url else {
            throw SpotifyError.apiError("Invalid Spotify authorize URL.")
        }

        let callbackURL: URL = try await withCheckedThrowingContinuation { continuation in
            let session = ASWebAuthenticationSession(
                url: authURL,
                callbackURLScheme: Self.callbackScheme
            ) { [weak self] url, error in
                Task { @MainActor in
                    self?.activeAuthSession = nil
                }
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
            self.activeAuthSession = session
            if !session.start() {
                self.activeAuthSession = nil
                continuation.resume(throwing: SpotifyError.apiError("Could not launch Spotify sign-in browser sheet."))
            }
        }

        guard let cbComps = URLComponents(url: callbackURL, resolvingAgainstBaseURL: false) else {
            throw SpotifyError.authCancelled
        }
        if let oauthErr = cbComps.queryItems?.first(where: { $0.name == "error" })?.value {
            throw SpotifyError.apiError("Spotify declined sign-in (\(oauthErr)). Verify Redirect URI `triflow://spotify-callback` and User Management email in developer.spotify.com/dashboard.")
        }
        guard let code = cbComps.queryItems?.first(where: { $0.name == "code" })?.value else {
            throw SpotifyError.authCancelled
        }

        try await exchangeAuthorizationCode(code, verifier: verifier, clientID: trimmedID)
        statusMessage = "Connected to Spotify!"
        await fetchUserProfile()
        await refreshDevices()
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

    /// Plays either a standard Spotify context URI or a starred curated Cycling album pick.
    public func playMediaItem(_ item: SpotifyMediaItem) async {
        if item.uri.hasPrefix("triflow:pick:") {
            let pickID = String(item.uri.dropFirst("triflow:pick:".count))
            if let pick = CuratedAudioPick.curatedLibrary.first(where: { $0.id == pickID }) {
                await playCuratedPick(pick)
                return
            }
        }
        await playContext(uri: item.uri, title: item.title)
    }

    /// Plays the user's Spotify Liked Songs (`GET /v1/me/tracks`), optionally shuffled or starting at a specific track.
    public func playLikedSongs(startingAt index: Int = 0, shuffle: Bool = false) async {
        guard isConnected else {
            statusMessage = SpotifyError.notConnected.localizedDescription
            return
        }
        if likedSongs.isEmpty {
            let (tracks, total) = await fetchLikedSongs()
            likedSongs = tracks
            likedSongsTotal = total
        }
        guard !likedSongs.isEmpty else {
            statusMessage = "No Liked Songs found yet. Tap refresh or reconnect Spotify."
            return
        }
        do {
            let uris: [String]
            var payload: [String: Any]
            if shuffle {
                uris = likedSongs.shuffled().map(\.uri)
                payload = ["uris": uris]
            } else {
                uris = likedSongs.map(\.uri)
                let clampedIndex = max(0, min(uris.count - 1, index))
                payload = [
                    "uris": uris,
                    "offset": ["position": clampedIndex]
                ]
            }
            let body = try JSONSerialization.data(withJSONObject: payload)
            try await sendPlayerRequest(path: "/v1/me/player/play", method: "PUT", jsonBody: body)
            playback.isPlaying = true
            playback.contextURI = "spotify:collection:tracks"
            statusMessage = shuffle ? "Shuffling Liked Songs on Spotify" : "Playing Liked Songs on Spotify"
            try? await Task.sleep(for: .milliseconds(550))
            await refreshPlaybackState()
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    /// Plays a curated official Runna playlist directly by its verified Spotify URI,
    /// or resolves a Cycling album via Spotify Search and starts playing it immediately.
    public func playCuratedPick(_ pick: CuratedAudioPick) async {
        guard isConnected else {
            statusMessage = SpotifyError.notConnected.localizedDescription
            return
        }
        if let directURI = pick.spotifyURI, !directURI.isEmpty {
            await playContext(uri: directURI, title: pick.title)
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
            playback.activeDeviceType = device.type
            playback.activeDeviceSupportsVolume = device.supportsVolume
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
                next.activeDeviceType = dev["type"] as? String
                next.activeDeviceSupportsVolume = (dev["supports_volume"] as? Bool) ?? false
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
                    volumePercent: d["volume_percent"] as? Int,
                    supportsVolume: (d["supports_volume"] as? Bool) ?? false
                )
            }
        } catch {}
    }

    public func refreshLibrary() async {
        guard isConnected else { return }
        isLoadingLibrary = true
        defer { isLoadingLibrary = false }

        async let playlistsTask: [SpotifyMediaItem] = fetchUserPlaylists()
        async let albumsTask: [SpotifyMediaItem] = fetchSavedAlbums()
        async let likedTask: ([SpotifyTrackItem], Int) = fetchLikedSongs()
        async let runnaTask: [SpotifyMediaItem] = fetchOfficialRunnaPlaylists()
        await refreshDevices()

        let (playlists, albums, likedResult, runna) = await (playlistsTask, albumsTask, likedTask, runnaTask)
        userPlaylists = playlists
        savedAlbums = albums
        likedSongs = likedResult.0
        likedSongsTotal = likedResult.1
        if !runna.isEmpty {
            officialRunnaPlaylists = runna
        }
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

    private func fetchLikedSongs() async -> ([SpotifyTrackItem], Int) {
        do {
            let token = try await validAccessToken()
            var req = URLRequest(url: URL(string: "https://api.spotify.com/v1/me/tracks?limit=50")!)
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            let (data, response) = try await URLSession.shared.data(for: req)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode),
                  let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let items = json["items"] as? [[String: Any]] else { return ([], 0) }

            let total = (json["total"] as? Int) ?? items.count
            let tracks: [SpotifyTrackItem] = items.compactMap { entry in
                guard let track = entry["track"] as? [String: Any],
                      let id = track["id"] as? String,
                      let uri = track["uri"] as? String,
                      let name = track["name"] as? String else { return nil }
                let artists = (track["artists"] as? [[String: Any]])?.compactMap { $0["name"] as? String }.joined(separator: ", ") ?? ""
                let albumDict = track["album"] as? [String: Any]
                let albumName = (albumDict?["name"] as? String) ?? ""
                let imgs = albumDict?["images"] as? [[String: Any]]
                let artURL = ((imgs?.first(where: { (($0["width"] as? Int) ?? 0) <= 320 }) ?? imgs?.first)?["url"] as? String).flatMap(URL.init(string:))
                return SpotifyTrackItem(
                    id: id,
                    uri: uri,
                    title: name,
                    artistName: artists,
                    albumName: albumName,
                    artworkURL: artURL
                )
            }
            return (tracks, total)
        } catch {
            return ([], 0)
        }
    }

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

    /// Fetches public playlists strictly owned by the official Runna Spotify account (`p8u4bg39u8ew4b58wtkpj73f8`).
    private func fetchOfficialRunnaPlaylists() async -> [SpotifyMediaItem] {
        do {
            let token = try await validAccessToken()
            let userID = CuratedAudioPick.officialRunnaSpotifyUserID
            var req = URLRequest(url: URL(string: "https://api.spotify.com/v1/users/\(userID)/playlists?limit=50")!)
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            let (data, response) = try await URLSession.shared.data(for: req)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode),
                  let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let items = json["items"] as? [[String: Any]] else { return [] }

            return items.compactMap { pl in
                guard let id = pl["id"] as? String,
                      let uri = pl["uri"] as? String,
                      let name = pl["name"] as? String else { return nil }
                let ownerDict = pl["owner"] as? [String: Any]
                if let ownerID = ownerDict?["id"] as? String, ownerID != userID {
                    return nil
                }
                let imgs = pl["images"] as? [[String: Any]]
                let artURL = (imgs?.first?["url"] as? String).flatMap(URL.init(string:))
                let count = (pl["tracks"] as? [String: Any])?["total"] as? Int
                return SpotifyMediaItem(
                    id: "runna-\(id)",
                    uri: uri,
                    title: name,
                    subtitle: "Runna (Official)",
                    artworkURL: artURL,
                    kind: .playlist,
                    trackCount: count
                )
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
                let (retryData, retryHTTP) = try await execute(withDeviceID: first.id)
                if (200...299).contains(retryHTTP.statusCode) {
                    playback.activeDeviceID = first.id
                    playback.activeDeviceName = first.name
                    return
                }
                if retryHTTP.statusCode != 404 {
                    throw parseSpotifyAPIError(data: retryData, statusCode: retryHTTP.statusCode)
                }
            }
            throw SpotifyError.noActiveDevice
        }
        throw parseSpotifyAPIError(data: data, statusCode: http.statusCode)
    }

    private func parseSpotifyAPIError(data: Data, statusCode: Int) -> SpotifyError {
        if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let errObj = json["error"] as? [String: Any] {
            let reason = (errObj["reason"] as? String) ?? ""
            let msg = (errObj["message"] as? String) ?? "HTTP \(statusCode)"
            if reason == "VOLUME_CONTROL_DISALLOW" {
                return .apiError("iOS doesn't allow Spotify Web API to change iPhone volume remotely — use the iPhone Volume slider below or side volume buttons.")
            }
            if reason == "PREMIUM_REQUIRED" {
                return .premiumRequired
            }
            if reason == "NO_ACTIVE_DEVICE" {
                return .noActiveDevice
            }
            if statusCode == 403 {
                return .apiError("\(msg) (403). Make sure your Spotify email is added under User Management in developer.spotify.com/dashboard and your account has Spotify Premium.")
            }
            return .apiError("\(msg) (HTTP \(statusCode))")
        }
        if statusCode == 403 {
            return .apiError("Spotify returned 403 Forbidden. Check User Management email & 'Web API' checkbox in developer.spotify.com/dashboard.")
        }
        let raw = String(data: data, encoding: .utf8) ?? "HTTP \(statusCode)"
        return .apiError(raw)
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
