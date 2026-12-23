import SwiftUI
import TriCore
#if os(iOS)
import MediaPlayer
#endif

/// Full-featured in-ride Spotify Controller & Album/Playlist Picker:
/// - Play/Pause, Previous/Next track, Volume Up/Down + native iPhone volume slider fallback, and Spotify Connect device selector
/// - All 16 official Runna Spotify playlists (strictly from official Runna user `p8u4bg39u8ew4b58wtkpj73f8`)
/// - Curated start-to-finish Cycling albums tuned for indoor training
/// - Your Saved Spotify Albums & Playlists + live Spotify Search
public struct SpotifyControllerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @ObservedObject var spotify: SpotifyPlaybackService

    @State private var selectedTab: BrowserTab = .runna
    @State private var searchText: String = ""
    @State private var clientIDDraft: String = ""
    @State private var isConnecting = false
    @State private var showConnectForm = false

    private enum BrowserTab: String, CaseIterable, Identifiable {
        case runna = "Runna"
        case cycling = "Cycling"
        case library = "Library"
        case search = "Search"

        var id: String { rawValue }
    }

    private let spotifyGreen = Color(red: 0.11, green: 0.73, blue: 0.33)

    public init(spotify: SpotifyPlaybackService) {
        self._spotify = ObservedObject(wrappedValue: spotify)
    }

    public var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    nowPlayingCard

                    if !spotify.isConnected {
                        connectSpotifyCard
                    } else if !spotify.devices.isEmpty {
                        deviceStrip
                    } else {
                        wakeSpotifyBanner
                    }

                    if let status = spotify.statusMessage, !status.isEmpty {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "info.circle.fill")
                                .foregroundStyle(.orange)
                                .font(.caption)
                            Text(status)
                                .font(.caption)
                                .foregroundStyle(.white.opacity(0.9))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.orange.opacity(0.14), in: RoundedRectangle(cornerRadius: 10))
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.orange.opacity(0.35), lineWidth: 1))
                    }

                    Picker("Music Source", selection: $selectedTab) {
                        ForEach(BrowserTab.allCases) { tab in
                            Text(tab.rawValue).tag(tab)
                        }
                    }
                    .pickerStyle(.segmented)

                    switch selectedTab {
                    case .runna:
                        curatedSection(category: .runna)
                    case .cycling:
                        curatedSection(category: .cycling)
                    case .library:
                        userLibrarySection
                    case .search:
                        searchSection
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity)
            }
            .background(TriTheme.heroBackground)
            .preferredColorScheme(.dark)
            .navigationTitle("Spotify DJ")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                        .bold()
                }
                if spotify.isConnected {
                    ToolbarItem(placement: .primaryAction) {
                        Button {
                            Task {
                                await spotify.refreshDevices()
                                await spotify.refreshPlaybackState()
                                await spotify.refreshLibrary()
                            }
                        } label: {
                            Image(systemName: "arrow.clockwise")
                        }
                    }
                }
            }
            .onAppear {
                clientIDDraft = spotify.clientID
                if !spotify.clientID.isEmpty && !spotify.isConnected {
                    showConnectForm = true
                }
                if spotify.isConnected {
                    spotify.startPolling()
                    Task {
                        await spotify.refreshDevices()
                        await spotify.refreshPlaybackState()
                        if spotify.savedAlbums.isEmpty && spotify.userPlaylists.isEmpty {
                            await spotify.refreshLibrary()
                        }
                    }
                }
            }
        }
    }

    // MARK: - Now Playing & Volume Controller Card

    private var nowPlayingCard: some View {
        TriGlassCard(accent: spotify.playback.isPlaying ? spotifyGreen : TriTheme.electricCyan) {
            VStack(spacing: 14) {
                HStack(spacing: 14) {
                    artworkView(url: spotify.playback.artworkURL, size: 62)

                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Circle()
                                .fill(spotify.isConnected ? spotifyGreen : Color.gray)
                                .frame(width: 7, height: 7)
                            Text(spotify.playback.activeDeviceName ?? (spotify.isConnected ? "Spotify Ready" : "Spotify Not Connected"))
                                .font(.caption2.bold())
                                .foregroundStyle(spotify.isConnected ? spotifyGreen : .secondary)
                                .lineLimit(1)
                        }

                        Text(spotify.playback.hasTrack ? spotify.playback.trackTitle : "Pick a Runna Mix or Cycling Album")
                            .font(.headline.bold())
                            .lineLimit(1)

                        Text(spotify.playback.hasTrack
                             ? "\(spotify.playback.artistName)\(spotify.playback.albumName.isEmpty ? "" : " • \(spotify.playback.albumName)")"
                             : "Control playback, volume & albums without leaving your ride")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }

                if spotify.playback.hasTrack && spotify.playback.durationMs > 0 {
                    ProgressView(value: spotify.playback.progressFraction)
                        .tint(spotifyGreen)
                }

                // Sweat-proof Transport Controls
                HStack(spacing: 26) {
                    Button {
                        Task { await spotify.previousTrack() }
                    } label: {
                        Image(systemName: "backward.fill")
                            .font(.title2)
                            .frame(width: 44, height: 44)
                            .background(Color.white.opacity(0.08), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .disabled(!spotify.isConnected)

                    Button {
                        Task { await spotify.togglePlayPause() }
                    } label: {
                        Image(systemName: spotify.playback.isPlaying ? "pause.fill" : "play.fill")
                            .font(.title2.bold())
                            .foregroundStyle(.black)
                            .frame(width: 56, height: 56)
                            .background(spotify.isConnected ? spotifyGreen : Color.gray.opacity(0.6), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .disabled(!spotify.isConnected)

                    Button {
                        Task { await spotify.nextTrack() }
                    } label: {
                        Image(systemName: "forward.fill")
                            .font(.title2)
                            .frame(width: 44, height: 44)
                            .background(Color.white.opacity(0.08), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .disabled(!spotify.isConnected)
                }
                .frame(maxWidth: .infinity)

                // Volume Control Bar (-10% / Slider / +10%)
                HStack(spacing: 10) {
                    Button {
                        Task { await spotify.adjustVolume(delta: -10) }
                    } label: {
                        Image(systemName: "speaker.wave.1.fill")
                            .font(.subheadline)
                            .frame(width: 34, height: 34)
                            .background(Color.white.opacity(0.08), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .disabled(!spotify.isConnected)

                    Slider(
                        value: Binding(
                            get: { Double(spotify.playback.volumePercent) },
                            set: { spotify.playback.volumePercent = Int($0.rounded()) }
                        ),
                        in: 0...100,
                        step: 5
                    ) { editing in
                        if !editing {
                            let target = spotify.playback.volumePercent
                            Task { await spotify.setVolume(percent: target) }
                        }
                    }
                    .tint(spotifyGreen)
                    .disabled(!spotify.isConnected)

                    Button {
                        Task { await spotify.adjustVolume(delta: 10) }
                    } label: {
                        Image(systemName: "speaker.wave.3.fill")
                            .font(.subheadline)
                            .frame(width: 34, height: 34)
                            .background(Color.white.opacity(0.08), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .disabled(!spotify.isConnected)

                    Text("\(spotify.playback.volumePercent)%")
                        .font(.caption2.bold().monospacedDigit())
                        .foregroundStyle(.secondary)
                        .frame(width: 34, alignment: .trailing)
                }

                #if os(iOS)
                HStack(spacing: 8) {
                    Image(systemName: "iphone")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    NativeSystemVolumeSlider()
                        .frame(height: 26)
                }
                .padding(.top, 2)
                #endif
            }
        }
    }

    // MARK: - Quick Connect Card (OAuth2 PKCE — No Secret Needed)

    private var connectSpotifyCard: some View {
        TriGlassCard(accent: spotifyGreen) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("Connect Spotify Premium", systemImage: "music.note.house.fill")
                        .font(.subheadline.bold())
                        .foregroundStyle(spotifyGreen)
                    Spacer()
                    Button(showConnectForm ? "Hide" : "Set Up") {
                        withAnimation(.spring(response: 0.25)) {
                            showConnectForm.toggle()
                        }
                    }
                    .font(.caption.bold())
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(spotifyGreen.opacity(0.2), in: Capsule())
                    .foregroundStyle(spotifyGreen)
                    .buttonStyle(.plain)
                }

                Text("Enter your Client ID from developer.spotify.com (check 'Web API', set Redirect URI `triflow://spotify-callback`, and add your Spotify email under User Management), then tap Sign In below.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                if showConnectForm {
                    TextField("Spotify Client ID", text: $clientIDDraft)
                        .textFieldStyle(.roundedBorder)
                        #if os(iOS)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        #endif

                    Button {
                        spotify.saveClientID(clientIDDraft)
                        isConnecting = true
                        Task {
                            defer { isConnecting = false }
                            do {
                                try await spotify.authorize()
                            } catch {
                                spotify.statusMessage = error.localizedDescription
                            }
                        }
                    } label: {
                        HStack {
                            if isConnecting {
                                ProgressView().tint(.black)
                            } else {
                                Image(systemName: "link")
                                Text("Sign In with Spotify")
                            }
                        }
                        .font(.subheadline.bold())
                        .foregroundStyle(.black)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(spotifyGreen, in: RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(.plain)
                    .disabled(isConnecting)
                }
            }
        }
    }

    // MARK: - Spotify Connect Device Selector & Wake Banner

    private var deviceStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(spotify.devices) { device in
                    Button {
                        Task { await spotify.transferPlayback(to: device) }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: deviceIcon(device.type))
                                .font(.caption2)
                            Text(device.name)
                                .font(.caption2.bold())
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            device.isActive ? spotifyGreen.opacity(0.25) : Color.white.opacity(0.08),
                            in: Capsule()
                        )
                        .overlay(
                            Capsule().stroke(device.isActive ? spotifyGreen : Color.white.opacity(0.12), lineWidth: 1)
                        )
                        .foregroundStyle(device.isActive ? spotifyGreen : .white)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var wakeSpotifyBanner: some View {
        TriGlassCard(accent: spotifyGreen.opacity(0.5)) {
            HStack(spacing: 10) {
                Image(systemName: "waveform.badge.exclamationmark")
                    .font(.headline)
                    .foregroundStyle(spotifyGreen)
                VStack(alignment: .leading, spacing: 2) {
                    Text("No Active Spotify Device Yet")
                        .font(.caption.bold())
                    Text("Open Spotify once on your iPhone/Mac (or play 1 sec) so Spotify Connect wakes up, then return here.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 4)
                Button("Open") {
                    if let url = URL(string: "spotify:") {
                        openURL(url)
                    }
                }
                .font(.caption.bold())
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(spotifyGreen, in: Capsule())
                .foregroundStyle(.black)
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - Curated Runna & Cycling Packs

    private func curatedSection(category: CuratedAudioPick.Category) -> some View {
        let picks = CuratedAudioPick.curatedLibrary.filter { $0.category == category }
        return VStack(alignment: .leading, spacing: 12) {
            Text(category == .runna ? "OFFICIAL RUNNA PLAYLISTS" : "START-TO-FINISH CYCLING ALBUMS")
                .font(.caption.bold())
                .tracking(1.1)
                .foregroundStyle(.secondary)

            if category == .runna && spotify.isConnected && !spotify.officialRunnaPlaylists.isEmpty {
                ForEach(spotify.officialRunnaPlaylists) { item in
                    spotifyMediaRow(item)
                }
            } else {
                ForEach(picks) { pick in
                    curatedPickRow(pick)
                }
            }
        }
    }

    private func curatedPickRow(_ pick: CuratedAudioPick) -> some View {
        let accent = colorFromHex(pick.accentHex)
        return TriGlassCard(accent: accent.opacity(0.4)) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [accent, accent.opacity(0.55)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 52, height: 52)
                    Image(systemName: pick.symbolName)
                        .font(.title3.bold())
                        .foregroundStyle(.white)
                }

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(pick.title)
                            .font(.subheadline.bold())
                            .lineLimit(1)
                        Spacer(minLength: 4)
                        Text(pick.zoneTag)
                            .font(.system(size: 9, weight: .bold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(accent.opacity(0.22), in: Capsule())
                            .foregroundStyle(accent)
                    }

                    Text("\(pick.artistOrCreator) • \(pick.bpmLabel)")
                        .font(.caption.bold())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)

                    Text(pick.description)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }

                Button {
                    if spotify.isConnected {
                        Task { await spotify.playCuratedPick(pick) }
                    } else if let directURL = pick.webURL {
                        openURL(directURL)
                    } else {
                        openSpotifySearchDeepLink(query: pick.searchQuery)
                    }
                } label: {
                    Image(systemName: spotify.isConnected ? "play.circle.fill" : "arrow.up.right.circle.fill")
                        .font(.title2)
                        .foregroundStyle(spotify.isConnected ? spotifyGreen : accent)
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - User's Saved Spotify Albums & Playlists

    private var userLibrarySection: some View {
        VStack(alignment: .leading, spacing: 14) {
            if !spotify.isConnected {
                TriGlassCard {
                    VStack(spacing: 8) {
                        Image(systemName: "square.stack.fill")
                            .font(.title2)
                            .foregroundStyle(spotifyGreen)
                        Text("Connect Spotify to Browse Your Albums")
                            .font(.subheadline.bold())
                        Text("Once signed in, your saved Spotify Albums and Playlists appear right here for 1-tap playback mid-ride.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                }
            } else if spotify.isLoadingLibrary {
                HStack {
                    Spacer()
                    ProgressView("Loading your Spotify Library...")
                    Spacer()
                }
                .padding(.vertical, 24)
            } else {
                if !spotify.savedAlbums.isEmpty {
                    Text("YOUR SAVED ALBUMS")
                        .font(.caption.bold())
                        .tracking(1.1)
                        .foregroundStyle(.secondary)

                    ForEach(spotify.savedAlbums) { item in
                        spotifyMediaRow(item)
                    }
                }

                if !spotify.userPlaylists.isEmpty {
                    Text("YOUR PLAYLISTS")
                        .font(.caption.bold())
                        .tracking(1.1)
                        .foregroundStyle(.secondary)
                        .padding(.top, 4)

                    ForEach(spotify.userPlaylists) { item in
                        spotifyMediaRow(item)
                    }
                }

                if spotify.savedAlbums.isEmpty && spotify.userPlaylists.isEmpty {
                    TriGlassCard {
                        Text("No saved albums or playlists returned yet. Tap refresh in the top-right corner.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    // MARK: - Live Spotify Search

    private var searchSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                TextField("Search any Spotify album or playlist...", text: $searchText)
                    .textFieldStyle(.roundedBorder)
                    .submitLabel(.search)
                    .onSubmit {
                        Task { await spotify.search(query: searchText) }
                    }

                Button("Go") {
                    Task { await spotify.search(query: searchText) }
                }
                .font(.subheadline.bold())
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(spotifyGreen, in: RoundedRectangle(cornerRadius: 8))
                .foregroundStyle(.black)
                .buttonStyle(.plain)
            }

            if spotify.isSearching {
                ProgressView("Searching Spotify...")
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
            } else if spotify.searchResults.isEmpty {
                Text("Search for any artist, album, or workout playlist (e.g., \"Runna\", \"Daft Punk Discovery\", \"Fred again\").")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(spotify.searchResults) { item in
                    spotifyMediaRow(item)
                }
            }
        }
    }

    private func spotifyMediaRow(_ item: SpotifyMediaItem) -> some View {
        let isCurrent = spotify.playback.contextURI == item.uri
        return TriGlassCard(accent: isCurrent ? spotifyGreen : nil) {
            HStack(spacing: 12) {
                artworkView(url: item.artworkURL, size: 48)

                VStack(alignment: .leading, spacing: 3) {
                    Text(item.title)
                        .font(.subheadline.bold())
                        .lineLimit(1)
                    HStack(spacing: 6) {
                        Text(item.kind == .album ? "Album" : "Playlist")
                            .font(.system(size: 9, weight: .bold))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(Color.white.opacity(0.10), in: Capsule())
                        Text(item.subtitle)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 4)

                Button {
                    Task { await spotify.playContext(uri: item.uri, title: item.title) }
                } label: {
                    Image(systemName: isCurrent && spotify.playback.isPlaying ? "waveform.circle.fill" : "play.circle.fill")
                        .font(.title2)
                        .foregroundStyle(spotifyGreen)
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - Helpers

    private func artworkView(url: URL?, size: CGFloat) -> some View {
        Group {
            if let url {
                AsyncImage(url: url) { phase in
                    switch phase {
                    case .success(let image):
                        image.resizable().scaledToFill()
                    default:
                        artworkPlaceholder
                    }
                }
            } else {
                artworkPlaceholder
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private var artworkPlaceholder: some View {
        ZStack {
            LinearGradient(
                colors: [spotifyGreen.opacity(0.6), TriTheme.electricCyan.opacity(0.45)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            Image(systemName: "music.note")
                .font(.title3.bold())
                .foregroundStyle(.white)
        }
    }

    private func deviceIcon(_ type: String) -> String {
        switch type.lowercased() {
        case "smartphone": return "iphone"
        case "computer": return "laptopcomputer"
        case "speaker": return "hifispeaker.fill"
        default: return "airplayaudio"
        }
    }

    private func openSpotifySearchDeepLink(query: String) {
        let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? query
        if let appURL = URL(string: "spotify:search:\(encoded)") {
            openURL(appURL)
        }
    }

    private func colorFromHex(_ hex: String) -> Color {
        var cleaned = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.hasPrefix("#") { cleaned.removeFirst() }
        var rgb: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&rgb)
        let r = Double((rgb >> 16) & 0xFF) / 255.0
        let g = Double((rgb >> 8) & 0xFF) / 255.0
        let b = Double(rgb & 0xFF) / 255.0
        return Color(red: r, green: g, blue: b)
    }
}

/// Compact 1-line floating Spotify mini-player bar shown inside the Ride Cockpit when music is active.
public struct SpotifyRideMiniBar: View {
    @ObservedObject var spotify: SpotifyPlaybackService
    let onOpenPicker: () -> Void

    private let spotifyGreen = Color(red: 0.11, green: 0.73, blue: 0.33)

    public init(spotify: SpotifyPlaybackService, onOpenPicker: @escaping () -> Void) {
        self._spotify = ObservedObject(wrappedValue: spotify)
        self.onOpenPicker = onOpenPicker
    }

    public var body: some View {
        HStack(spacing: 8) {
            Button(action: onOpenPicker) {
                HStack(spacing: 7) {
                    Image(systemName: "music.note")
                        .font(.caption.bold())
                        .foregroundStyle(spotifyGreen)
                        .frame(width: 24, height: 24)
                        .background(spotifyGreen.opacity(0.18), in: Circle())

                    VStack(alignment: .leading, spacing: 0) {
                        Text(spotify.playback.hasTrack ? spotify.playback.trackTitle : "Spotify DJ")
                            .font(.caption2.bold())
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Text(spotify.playback.hasTrack ? spotify.playback.artistName : "Tap to pick album")
                            .font(.system(size: 9))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            }
            .buttonStyle(.plain)

            Spacer(minLength: 4)

            if spotify.isConnected {
                HStack(spacing: 10) {
                    Button {
                        Task { await spotify.previousTrack() }
                    } label: {
                        Image(systemName: "backward.fill").font(.caption)
                    }
                    .buttonStyle(.plain)

                    Button {
                        Task { await spotify.togglePlayPause() }
                    } label: {
                        Image(systemName: spotify.playback.isPlaying ? "pause.fill" : "play.fill")
                            .font(.caption.bold())
                            .foregroundStyle(spotifyGreen)
                    }
                    .buttonStyle(.plain)

                    Button {
                        Task { await spotify.nextTrack() }
                    } label: {
                        Image(systemName: "forward.fill").font(.caption)
                    }
                    .buttonStyle(.plain)

                    Button {
                        Task { await spotify.adjustVolume(delta: -10) }
                    } label: {
                        Image(systemName: "speaker.minus.fill").font(.caption2)
                    }
                    .buttonStyle(.plain)

                    Button {
                        Task { await spotify.adjustVolume(delta: 10) }
                    } label: {
                        Image(systemName: "speaker.plus.fill").font(.caption2)
                    }
                    .buttonStyle(.plain)
                }
                .foregroundStyle(.white)
            } else {
                Button("Albums") { onOpenPicker() }
                    .font(.caption2.bold())
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(spotifyGreen.opacity(0.2), in: Capsule())
                    .foregroundStyle(spotifyGreen)
                    .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Color(red: 0.05, green: 0.08, blue: 0.14).opacity(0.86), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(spotifyGreen.opacity(0.32), lineWidth: 1))
    }
}

#if os(iOS)
/// Native iOS hardware volume slider (`MPVolumeView`) so volume works directly on iPhone even though
/// Spotify's Web API returns `403 VOLUME_CONTROL_DISALLOW` on iOS devices.
private struct NativeSystemVolumeSlider: UIViewRepresentable {
    func makeUIView(context: Context) -> MPVolumeView {
        let view = MPVolumeView(frame: .zero)
        view.tintColor = UIColor(red: 0.11, green: 0.73, blue: 0.33, alpha: 1.0)
        return view
    }

    func updateUIView(_ uiView: MPVolumeView, context: Context) {}
}
#endif
