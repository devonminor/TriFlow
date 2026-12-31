import SwiftUI
import Charts
import TriCore
#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

/// Settings view with read-only Athlete Profile overview (tapping opens dedicated edit & trend-graph views),
/// Imperial/Metric units, language, Zwift Cog 24-speed virtual shifting, Apple HealthKit, and Strava OAuth2.
public struct SettingsView: View {
    @EnvironmentObject private var store: TriFlowStore
    @ObservedObject private var strava: StravaSyncService

    @State private var stravaClientID: String = ""
    @State private var stravaClientSecret: String = ""
    @State private var stravaMessage: String?
    @State private var spotifyClientID: String = ""
    @State private var spotifyMessage: String?

    public init(strava: StravaSyncService) {
        self._strava = ObservedObject(wrappedValue: strava)
    }

    private var units: UnitSystem { store.settings.unitSystem }

    private var formattedWeight: String {
        let disp = units.formatWeight(kilograms: store.settings.weightKg)
        return String(format: "%.1f %@", disp, units.weightSymbol)
    }

    private var wattsPerKg: Double {
        Double(store.settings.ftpWatts) / max(35.0, store.settings.weightKg)
    }

    public var body: some View {
        Form {
            Section {
                NavigationLink {
                    EditAthleteProfileView()
                } label: {
                    HStack(spacing: 12) {
                        ZStack {
                            Circle()
                                .fill(TriTheme.brandGradient)
                                .frame(width: 44, height: 44)
                            Text(profileInitials)
                                .font(.headline.bold())
                                .foregroundStyle(.white)
                        }
                        VStack(alignment: .leading, spacing: 3) {
                            Text(store.settings.fullName.isEmpty ? "Set Athlete Name" : store.settings.fullName)
                                .font(.headline)
                            Text("\(store.settings.computedAge) yrs • \(units.formatHeight(cm: store.settings.heightCm)) • Max HR \(store.settings.maxHeartRate) bpm")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 4)
                }

                NavigationLink {
                    WeightHistoryView()
                } label: {
                    HStack {
                        Label("Weight", systemImage: "scalemass.fill")
                        Spacer()
                        VStack(alignment: .trailing, spacing: 2) {
                            Text(formattedWeight)
                                .font(.subheadline.bold().monospacedDigit())
                            Text("View trend graph")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                NavigationLink {
                    FTPHistoryView()
                } label: {
                    HStack {
                        Label("Cycling FTP", systemImage: "bolt.fill")
                        Spacer()
                        VStack(alignment: .trailing, spacing: 2) {
                            Text("\(store.settings.ftpWatts) W")
                                .font(.subheadline.bold().monospacedDigit())
                                .foregroundStyle(TriTheme.electricCyan)
                            Text(String(format: "%.2f W/kg • Trend", wattsPerKg))
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            } header: {
                Text("Athlete Profile")
            } footer: {
                Text("Profile values are read-only here to prevent accidental edits. Tap any row to edit details or view Weight and FTP graphs over time.")
            }

            Section("Display, Units & Language") {
                Picker("Measurement Units", selection: $store.settings.unitSystem) {
                    ForEach(UnitSystem.allCases) { unit in
                        Text(unit.shortName).tag(unit)
                    }
                }
                Picker("Race Countdown", selection: $store.settings.raceCountdownFormat) {
                    ForEach(RaceCountdownFormat.allCases) { fmt in
                        Text(fmt.displayName).tag(fmt)
                    }
                }
                Picker("Language", selection: $store.settings.language) {
                    ForEach(AppLanguage.allCases) { lang in
                        Text(lang.displayName).tag(lang)
                    }
                }
            }

            Section("Trainer & Zwift Cog Virtual Shifting") {
                Toggle("24-Speed Software Virtual Shifting", isOn: $store.settings.virtualShifting.isEnabled)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Trainer Difficulty: \(Int((store.settings.virtualShifting.trainerDifficulty * 100).rounded()))%")
                    Slider(value: $store.settings.virtualShifting.trainerDifficulty, in: 0.0...1.0, step: 0.05)
                    Text("Scales hill resistance sent to your trainer with smooth grade ramping without changing your virtual road speed.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Toggle("3-Second Power Smoothing Display", isOn: $store.settings.threeSecondPowerSmoothing)
                Toggle("ERG Anti-Death-Spiral Guard", isOn: $store.settings.ergRecoveryGuardEnabled)
                Toggle("Smart Auto-Pause (5s Work / 15s Recovery)", isOn: $store.settings.autoPauseEnabled)
            }

            Section("Ride Audio & 3D World") {
                Toggle("Speak Workout & Route Text Cues", isOn: $store.settings.spokenTextCuesEnabled)
                Toggle("3-2-1-GO & Gear Shift Audio Cues", isOn: $store.settings.rideAudioCuesEnabled)
                if store.settings.spokenTextCuesEnabled || store.settings.rideAudioCuesEnabled || store.settings.rideAmbientAudioEnabled {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Audio & Voice Volume: \(Int((store.settings.rideAudioVolume * 100).rounded()))%")
                        Slider(value: $store.settings.rideAudioVolume, in: 0.1...1.0, step: 0.05)
                    }
                }
                if store.settings.spokenTextCuesEnabled {
                    NavigationLink {
                        CoachVoicePickerView()
                            .environmentObject(store)
                    } label: {
                        HStack {
                            Text("Coach Voice")
                            Spacer()
                            Text(store.settings.coachVoiceStyle.shortName)
                                .foregroundStyle(.secondary)
                        }
                    }

                    Button {
                        store.rideAudioService.playCoachVoiceSample(for: store.settings.coachVoiceStyle)
                    } label: {
                        Label("Play \(store.settings.coachVoiceStyle.shortName) Sample", systemImage: "waveform.and.mic")
                    }
                }
                Toggle("Ambient Wind Sound", isOn: $store.settings.rideAmbientAudioEnabled)
                Toggle("AI Pacer Cyclists in Virtual World", isOn: $store.settings.showVirtualPacers)
                Text("Tap any AI coach in Coach Voice to hear their bundled sample clip instantly. Live workout & route cues are cached locally with automatic offline fallback and gently duck Spotify while speaking.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            Section("Apple Health & Fitness") {
                Toggle("Auto-Sync Rides & Exertion Level (1–10)", isOn: $store.settings.autoSyncHealthKit)
                Button("Authorize Apple Health") {
                    Task {
                        do {
                            try await store.healthKitService.requestAuthorization()
                            store.showToast("Apple Health authorized")
                        } catch {
                            store.showToast(error.localizedDescription)
                        }
                    }
                }
                Text("Writes cycling power, cadence, speed, distance, Polar H10 heart rate, active calories, and iOS 18 `workoutEffortScore` to Apple Fitness.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Strava Direct Sync (API v3)") {
                Toggle("Auto-Import Workouts from Strava", isOn: $store.settings.autoImportStrava)
                Toggle("Auto-Upload Rides to Strava", isOn: $store.settings.autoSyncStrava)
                TextField("Strava Client ID", text: $stravaClientID)
                SecureField("Strava Client Secret", text: $stravaClientSecret)
                HStack {
                    Button(strava.isConnected ? "Reconnect Strava" : "Connect Strava") {
                        strava.saveCredentials(clientID: stravaClientID, clientSecret: stravaClientSecret)
                        Task {
                            do {
                                try await strava.authorize()
                                let count = await store.importWorkoutsFromStrava(days: 60, silent: true)
                                stravaMessage = count > 0
                                    ? "Connected as \(strava.connectedAthleteName ?? "Athlete") • Imported \(count) workout\(count == 1 ? "" : "s")"
                                    : "Connected as \(strava.connectedAthleteName ?? "Athlete")"
                            } catch {
                                stravaMessage = error.localizedDescription
                            }
                        }
                    }
                    .buttonStyle(.borderedProminent)

                    if strava.isConnected {
                        Button("Disconnect", role: .destructive) {
                            strava.disconnect()
                            store.stravaWorkouts = []
                            stravaMessage = "Disconnected from Strava."
                        }
                    }
                }
                if strava.isConnected {
                    Button {
                        Task {
                            let count = await store.importWorkoutsFromStrava(days: 60, silent: false)
                            if let status = strava.lastStatusMessage {
                                stravaMessage = status
                            } else if count > 0 {
                                stravaMessage = "Imported \(count) workout\(count == 1 ? "" : "s") from Strava."
                            }
                        }
                    } label: {
                        HStack {
                            Label("Import Workouts from Strava (Last 60 Days)", systemImage: "arrow.down.circle.fill")
                            Spacer()
                            if strava.isImporting {
                                ProgressView()
                            } else if !store.stravaWorkouts.isEmpty {
                                Text("\(store.stravaWorkouts.count) synced")
                                    .font(.caption.bold())
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .disabled(strava.isImporting)

                    if !strava.hasActivityReadScope {
                        Text("Previously connected with upload-only access. Tap \"Reconnect Strava\" once to grant activity read permission for importing workouts.")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                }
                if let name = strava.connectedAthleteName, strava.isConnected {
                    Text("Connected Athlete: \(name)")
                        .font(.caption)
                        .foregroundStyle(.green)
                }
                if let lastSync = store.lastStravaImportDate, strava.isConnected {
                    Text("Last Strava import: \(lastSync.formatted(date: .abbreviated, time: .shortened))")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                if let stravaMessage {
                    Text(stravaMessage)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Text("Create a free personal Strava API app at strava.com/settings/api with Authorization Callback Domain set to `strava-callback` (redirect `triflow://strava-callback`). Imported workouts automatically deduplicate with Apple Health & KICKR rides.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                if store.spotifyService.isConnected {
                    HStack(spacing: 12) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(Color(red: 0.11, green: 0.73, blue: 0.33).opacity(0.20))
                                .frame(width: 40, height: 40)
                            Image(systemName: "music.note")
                                .font(.headline.bold())
                                .foregroundStyle(Color(red: 0.11, green: 0.73, blue: 0.33))
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Spotify Connected")
                                .font(.subheadline.bold())
                            Text(store.spotifyService.connectedDisplayName ?? "Active Account")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text("Active")
                            .font(.caption2.bold())
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(Color(red: 0.11, green: 0.73, blue: 0.33).opacity(0.20), in: Capsule())
                            .foregroundStyle(Color(red: 0.11, green: 0.73, blue: 0.33))
                    }
                    .padding(.vertical, 2)

                    Button {
                        store.showSpotifySheet = true
                    } label: {
                        HStack {
                            Label("Open Spotify DJ", systemImage: "play.circle.fill")
                                .font(.subheadline.bold())
                                .foregroundStyle(Color(red: 0.11, green: 0.73, blue: 0.33))
                            Spacer()
                            Text("Liked, Starred & Runna")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }

                    DisclosureGroup("Connection & Client ID") {
                        LabeledContent("Client ID") {
                            TextField("Spotify Client ID", text: $spotifyClientID)
                                .multilineTextAlignment(.trailing)
                                .font(.caption.monospaced())
                                #if os(iOS)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                #endif
                                .onChange(of: spotifyClientID) { _, newValue in
                                    store.spotifyService.saveClientID(newValue)
                                }
                        }

                        Button {
                            store.spotifyService.saveClientID(spotifyClientID)
                            spotifyMessage = "Opening Spotify sign-in..."
                            Task {
                                do {
                                    try await store.spotifyService.authorize()
                                    spotifyMessage = "Connected as \(store.spotifyService.connectedDisplayName ?? "Spotify")"
                                } catch {
                                    spotifyMessage = error.localizedDescription
                                }
                            }
                        } label: {
                            Label("Reconnect Spotify Account", systemImage: "arrow.triangle.2.circlepath")
                        }

                        Button("Disconnect Spotify", role: .destructive) {
                            store.spotifyService.disconnect()
                            spotifyMessage = "Disconnected from Spotify."
                        }
                    }
                } else {
                    TextField("Spotify Client ID", text: $spotifyClientID)
                        #if os(iOS)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        #endif
                        .onChange(of: spotifyClientID) { _, newValue in
                            store.spotifyService.saveClientID(newValue)
                        }

                    Button {
                        store.spotifyService.saveClientID(spotifyClientID)
                        spotifyMessage = "Opening Spotify sign-in..."
                        Task {
                            do {
                                try await store.spotifyService.authorize()
                                spotifyMessage = "Connected as \(store.spotifyService.connectedDisplayName ?? "Spotify")"
                            } catch {
                                spotifyMessage = error.localizedDescription
                            }
                        }
                    } label: {
                        Label("Sign In & Connect Spotify", systemImage: "link.circle.fill")
                            .font(.subheadline.bold())
                            .foregroundStyle(Color(red: 0.11, green: 0.73, blue: 0.33))
                    }

                    Button {
                        store.showSpotifySheet = true
                    } label: {
                        Label("Browse Official Runna & Cycling Mixes", systemImage: "music.note.list")
                    }
                }

                if let spotifyMessage {
                    Text(spotifyMessage)
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            } header: {
                Text("Spotify DJ")
            } footer: {
                if !store.spotifyService.isConnected {
                    Text("In developer.spotify.com/dashboard: 1) Check 'Web API', 2) Add Redirect URI `triflow://spotify-callback`, 3) Add your Spotify email under User Management.")
                }
            }

            Section {
                NavigationLink {
                    RemoteCloudMCPSettingsView(cloudSync: store.cloudSync)
                } label: {
                    HStack {
                        Label("Remote Cloud MCP (iPhone & Mobile AI)", systemImage: "icloud.and.arrow.up.fill")
                        Spacer()
                        Text(store.cloudSync.isConfigured ? "Connected" : "Set Up")
                            .font(.caption.bold())
                            .foregroundStyle(store.cloudSync.isConfigured ? TriTheme.runEmerald : TriTheme.electricCyan)
                    }
                }

                Toggle(isOn: $store.localAPIEnabled) {
                    Label("Enable Local Mac MCP & REST API", systemImage: "point.3.connected.trianglepath.dotted")
                }

                NavigationLink {
                    MCPBridgeSettingsView(server: store.localAPIServer)
                } label: {
                    HStack {
                        Label("Local MCP & API Setup", systemImage: "terminal.fill")
                        Spacer()
                        Text(store.localAPIServer.isRunning ? "Running :\(store.localAPIPort)" : "Stopped")
                            .font(.caption.bold())
                            .foregroundStyle(store.localAPIServer.isRunning ? TriTheme.runEmerald : .secondary)
                    }
                }

                NavigationLink {
                    AIWriteHistoryView(cloudSync: store.cloudSync)
                } label: {
                    let localActive = store.aiWriteHistory.filter { !$0.isUndone }.count
                    let remoteActive = store.cloudSync.remoteAIWrites.filter { !$0.isUndone }.count
                    let activeCount = localActive + remoteActive
                    HStack {
                        Label("AI Write History & Undo", systemImage: "arrow.uturn.backward.circle.fill")
                        Spacer()
                        if activeCount > 0 {
                            Text("\(activeCount) undoable")
                                .font(.caption2.bold())
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(TriTheme.electricCyan.opacity(0.20), in: Capsule())
                                .foregroundStyle(TriTheme.electricCyan)
                        } else {
                            Text("None")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            } header: {
                Text("AI Bridge (MCP & REST API)")
            } footer: {
                Text("Use Remote Cloud MCP to connect Claude mobile & Antigravity mobile 24/7 (even when TriFlow is closed), or Local MCP on Mac. Every AI write can be undone in 1 tap above.")
            }

            Section("Triathlon Weekly Schedule") {
                Stepper("Strength / Lifting: \(store.settings.weeklyTargets.strengthSessionsPerWeek)× / wk", value: $store.settings.weeklyTargets.strengthSessionsPerWeek, in: 0...7)
                Stepper("Swimming: \(store.settings.weeklyTargets.swimSessionsPerWeek)× / wk", value: $store.settings.weeklyTargets.swimSessionsPerWeek, in: 0...7)
                Stepper("Running: \(store.settings.weeklyTargets.runSessionsPerWeek)× / wk", value: $store.settings.weeklyTargets.runSessionsPerWeek, in: 0...7)
                Stepper("Cycling: \(store.settings.weeklyTargets.bikeSessionsPerWeek)× / wk", value: $store.settings.weeklyTargets.bikeSessionsPerWeek, in: 0...7)
            }

            Section {
                ForEach(TrainingDiscipline.supportDisciplines) { discipline in
                    let isEnabled = store.settings.weeklyTargets.isEnabled(discipline)
                    let enabledBinding = Binding<Bool>(
                        get: { store.settings.weeklyTargets.isEnabled(discipline) },
                        set: { store.settings.weeklyTargets.setEnabled($0, for: discipline) }
                    )
                    Toggle(isOn: enabledBinding) {
                        Label(discipline.displayName, systemImage: discipline.systemImage)
                    }

                    if isEnabled {
                        let targetVal = store.settings.weeklyTargets.target(for: discipline)
                        Stepper(
                            value: Binding<Int>(
                                get: { store.settings.weeklyTargets.target(for: discipline) },
                                set: { store.settings.weeklyTargets.setTarget($0, for: discipline) }
                            ),
                            in: 0...7
                        ) {
                            HStack(spacing: 6) {
                                Image(systemName: "arrow.turn.down.right")
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                                Text(targetVal == 0 ? "Goal: Track Only" : "Goal: \(targetVal)× / wk")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(.leading, 8)
                    }
                }
            } header: {
                Text("Recovery & Support Disciplines")
            } footer: {
                Text("Toggle which extra disciplines appear in your Weekly Breakdown and AI prompts. Leave at 'Track Only' to track sessions synced from Apple Health without a weekly target.")
            }

            if BuildSimulationPolicy.isSimulationAllowedInThisBuild {
                Section {
                    Toggle("Allow Trainer & Polar H10 Simulation", isOn: $store.settings.allowSimulatedTrainer)
                } header: {
                    Text("Testing & Simulation (TestFlight)")
                } footer: {
                    Text("When OFF, TriFlow connects strictly to your physical Wahoo KICKR CORE II & Polar H10 without simulating watts. This entire option is automatically removed in App Store Release builds.")
                }
            }

            Section("App") {
                Button("Re-run Initial Onboarding") {
                    store.settings.hasCompletedOnboarding = false
                }
            }
        }
        .navigationTitle("Settings")
        .onAppear {
            stravaClientID = strava.clientID
            stravaClientSecret = strava.clientSecret
            spotifyClientID = store.spotifyService.clientID
        }
    }

    private var profileInitials: String {
        let f = store.settings.firstName.trimmingCharacters(in: .whitespacesAndNewlines).first
        let l = store.settings.lastName.trimmingCharacters(in: .whitespacesAndNewlines).first
        let letters = [f, l].compactMap { $0.map(String.init) }.joined()
        if !letters.isEmpty { return letters.uppercased() }
        let fallback = store.settings.fullName.first.map { String($0).uppercased() }
        return fallback ?? "TF"
    }
}

// MARK: - Edit Athlete Profile Subview (First/Last Name, Birthday, Height, Max HR)

private struct EditAthleteProfileView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: TriFlowStore

    @State private var firstName: String = ""
    @State private var lastName: String = ""
    @State private var birthday: Date = AthleteSettings.defaultBirthday(ageYears: 26)
    @State private var heightFeet: Int = 5
    @State private var heightInches: Int = 10
    @State private var heightCmMetric: Int = 178
    @State private var maxHeartRate: Int = 190
    @State private var isPullingHealth = false

    private var units: UnitSystem { store.settings.unitSystem }

    var body: some View {
        Form {
            Section("Athlete Name") {
                TextField("First Name", text: $firstName)
                    #if os(iOS)
                    .textContentType(.givenName)
                    #endif
                TextField("Last Name", text: $lastName)
                    #if os(iOS)
                    .textContentType(.familyName)
                    #endif
            }

            Section("Biometrics") {
                DatePicker(
                    "Birthday",
                    selection: $birthday,
                    in: ...Date(),
                    displayedComponents: .date
                )
                LabeledContent("Age", value: "\(AthleteSettings.age(fromBirthday: birthday)) years")

                if units == .imperial {
                    HStack {
                        Text("Height")
                        Spacer()
                        Picker("Feet", selection: $heightFeet) {
                            ForEach(4...7, id: \.self) { Text("\($0) ft").tag($0) }
                        }
                        .pickerStyle(.menu)
                        Picker("Inches", selection: $heightInches) {
                            ForEach(0...11, id: \.self) { Text("\($0) in").tag($0) }
                        }
                        .pickerStyle(.menu)
                    }
                } else {
                    Stepper("Height: \(heightCmMetric) cm", value: $heightCmMetric, in: 120...230, step: 1)
                }

                Stepper("Max Heart Rate: \(maxHeartRate) bpm", value: $maxHeartRate, in: 120...220, step: 1)
            }

            if store.healthKitService.isAvailableOnThisDevice {
                Section {
                    Button {
                        Task { await pullFromAppleHealth() }
                    } label: {
                        HStack {
                            Label("Pull Latest Biometrics from Apple Health", systemImage: "heart.fill")
                            Spacer()
                            if isPullingHealth { ProgressView() }
                        }
                    }
                    .disabled(isPullingHealth)
                } footer: {
                    Text("Imports Birthday, Height, Weight, and Cycling FTP from Apple Health. Apple Health does not share your name for privacy.")
                }
            }
        }
        .navigationTitle("Edit Profile")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") {
                    saveChanges()
                    dismiss()
                }
                .bold()
            }
        }
        .onAppear { loadCurrent() }
    }

    private func loadCurrent() {
        firstName = store.settings.firstName
        lastName = store.settings.lastName
        birthday = store.settings.birthday ?? AthleteSettings.defaultBirthday(ageYears: store.settings.age)
        let fi = UnitSystem.feetAndInches(fromCm: store.settings.heightCm)
        heightFeet = fi.feet
        heightInches = fi.inches
        heightCmMetric = Int(store.settings.heightCm.rounded())
        maxHeartRate = store.settings.maxHeartRate
    }

    private func saveChanges() {
        var updated = store.settings
        updated.firstName = firstName.trimmingCharacters(in: .whitespacesAndNewlines)
        updated.lastName = lastName.trimmingCharacters(in: .whitespacesAndNewlines)
        updated.name = updated.fullName
        updated.birthday = birthday
        updated.age = AthleteSettings.age(fromBirthday: birthday)
        updated.heightCm = units == .imperial
            ? UnitSystem.cm(feet: heightFeet, inches: heightInches)
            : Double(heightCmMetric)
        updated.maxHeartRate = maxHeartRate
        store.settings = updated
        store.showToast("Profile updated")
    }

    private func pullFromAppleHealth() async {
        isPullingHealth = true
        defer { isPullingHealth = false }
        do {
            let profile = try await store.healthKitService.fetchAthleteProfile()
            var updatedFields: [String] = []
            if let dob = profile.birthday {
                birthday = dob
                updatedFields.append("Birthday")
            }
            if let cm = profile.heightCm {
                heightCmMetric = Int(cm.rounded())
                let fi = UnitSystem.feetAndInches(fromCm: cm)
                heightFeet = fi.feet
                heightInches = fi.inches
                updatedFields.append("Height")
            }
            if let kg = profile.weightKg {
                store.settings.recordWeight(kilograms: kg)
                updatedFields.append("Weight")
            }
            if let ftp = profile.ftpWatts {
                store.settings.recordFTP(watts: ftp)
                updatedFields.append("FTP")
            }
            if let sex = profile.biologicalSex {
                store.settings.biologicalSex = sex
            }
            store.showToast(updatedFields.isEmpty ? "No new Apple Health profile data found" : "Imported: \(updatedFields.joined(separator: ", "))")
        } catch {
            store.showToast(error.localizedDescription)
        }
    }
}

// MARK: - Weight Over Time Graph & Entry Log

private struct WeightHistoryView: View {
    @EnvironmentObject private var store: TriFlowStore
    @State private var showingLogSheet = false
    @State private var isSyncingHealth = false
    @State private var selectedRange: WeightChartRange = .all

    private enum WeightChartRange: String, CaseIterable, Identifiable {
        case threeMonths = "3M"
        case sixMonths = "6M"
        case oneYear = "1Y"
        case all = "All"

        var id: String { rawValue }

        var cutoffDate: Date? {
            let cal = Calendar.current
            switch self {
            case .threeMonths: return cal.date(byAdding: .month, value: -3, to: Date())
            case .sixMonths: return cal.date(byAdding: .month, value: -6, to: Date())
            case .oneYear: return cal.date(byAdding: .year, value: -1, to: Date())
            case .all: return nil
            }
        }
    }

    private var units: UnitSystem { store.settings.unitSystem }

    private var sortedHistory: [MetricHistoryPoint] {
        store.settings.weightHistoryKg.sorted { $0.date < $1.date }
    }

    private var filteredHistory: [MetricHistoryPoint] {
        guard let cutoff = selectedRange.cutoffDate else { return sortedHistory }
        let subset = sortedHistory.filter { $0.date >= cutoff }
        return subset.isEmpty ? sortedHistory : subset
    }

    private var displayPoints: [(id: UUID, date: Date, displayValue: Double)] {
        filteredHistory.map { ($0.id, $0.date, units.formatWeight(kilograms: $0.value)) }
    }

    private var yDomain: ClosedRange<Double> {
        let vals = displayPoints.map(\.displayValue)
        guard let lo = vals.min(), let hi = vals.max() else {
            return units == .imperial ? 140...200 : 60...95
        }
        let pad = max(units == .imperial ? 4.0 : 2.0, (hi - lo) * 0.25)
        return max(0, lo - pad)...(hi + pad)
    }

    private var weightChange: Double? {
        guard displayPoints.count >= 2,
              let first = displayPoints.first?.displayValue,
              let last = displayPoints.last?.displayValue else { return nil }
        return last - first
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                // Summary Card
                TriGlassCard(accent: TriTheme.runEmerald) {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("CURRENT WEIGHT")
                                .font(.caption2.bold())
                                .tracking(1.1)
                                .foregroundStyle(.secondary)
                            HStack(alignment: .firstTextBaseline, spacing: 6) {
                                Text(String(format: "%.1f", units.formatWeight(kilograms: store.settings.weightKg)))
                                    .font(.system(size: 36, weight: .heavy, design: .rounded))
                                    .monospacedDigit()
                                Text(units.weightSymbol)
                                    .font(.headline)
                                    .foregroundStyle(.secondary)
                            }
                            if let delta = weightChange {
                                Text(String(format: "%+.1f %@ over selected range", delta, units.weightSymbol))
                                    .font(.caption.bold())
                                    .foregroundStyle(delta <= 0 ? TriTheme.runEmerald : TriTheme.coralOrange)
                            } else {
                                Text("Synced automatically with Apple Health")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        Button {
                            showingLogSheet = true
                        } label: {
                            Label("Log Weight", systemImage: "plus")
                                .font(.subheadline.bold())
                                .padding(.horizontal, 14)
                                .padding(.vertical, 10)
                                .background(TriTheme.runEmerald, in: Capsule())
                                .foregroundStyle(.black)
                        }
                        .buttonStyle(.plain)
                    }
                }

                // Trend Chart with Timeframe Filter
                TriGlassCard {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Label("Weight Trend (\(units.weightSymbol))", systemImage: "chart.xyaxis.line")
                                .font(.headline)
                            Spacer()
                            Text("\(displayPoints.count) \(displayPoints.count == 1 ? "entry" : "entries")")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        Picker("Range", selection: $selectedRange) {
                            ForEach(WeightChartRange.allCases) { range in
                                Text(range.rawValue).tag(range)
                            }
                        }
                        .pickerStyle(.segmented)

                        Chart(displayPoints, id: \.id) { pt in
                            AreaMark(
                                x: .value("Date", pt.date),
                                yStart: .value("Baseline", yDomain.lowerBound),
                                yEnd: .value("Weight", pt.displayValue)
                            )
                            .foregroundStyle(
                                LinearGradient(
                                    colors: [TriTheme.runEmerald.opacity(0.35), .clear],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )

                            LineMark(
                                x: .value("Date", pt.date),
                                y: .value("Weight", pt.displayValue),
                                series: .value("Metric", "Weight")
                            )
                            .foregroundStyle(TriTheme.runEmerald)
                            .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))

                            if displayPoints.count <= 45 {
                                PointMark(
                                    x: .value("Date", pt.date),
                                    y: .value("Weight", pt.displayValue)
                                )
                                .foregroundStyle(TriTheme.runEmerald)
                                .symbolSize(displayPoints.count <= 15 ? 46 : 24)
                            }
                        }
                        .chartYScale(domain: yDomain)
                        .frame(height: 220)

                        if store.healthKitService.isAvailableOnThisDevice {
                            HStack(spacing: 6) {
                                Image(systemName: "heart.fill")
                                    .font(.caption2)
                                    .foregroundStyle(TriTheme.healthPink)
                                Text("All historical & future weights sync 2-way with Apple Health.")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }

                // History Entries (show latest 60 for snappy scrolling)
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("HISTORY")
                            .font(.caption.bold())
                            .tracking(1.1)
                            .foregroundStyle(.secondary)
                        Spacer()
                        if sortedHistory.count > 60 {
                            Text("Showing latest 60 of \(sortedHistory.count)")
                                .font(.caption2)
                                .foregroundStyle(.tertiary)
                        }
                    }

                    ForEach(sortedHistory.reversed().prefix(60)) { entry in
                        TriGlassCard {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(String(format: "%.1f %@", units.formatWeight(kilograms: entry.value), units.weightSymbol))
                                        .font(.headline.monospacedDigit())
                                    Text(entry.date.formatted(date: .abbreviated, time: .shortened))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                if store.settings.weightHistoryKg.count > 1 {
                                    Button(role: .destructive) {
                                        deleteEntry(entry.id)
                                    } label: {
                                        Image(systemName: "trash")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                }
            }
            .padding(16)
        }
        .background(TriTheme.heroBackground)
        .preferredColorScheme(.dark)
        .navigationTitle("Weight")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            if store.healthKitService.isAvailableOnThisDevice {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        Task { await syncFromHealth(silent: false) }
                    } label: {
                        if isSyncingHealth {
                            ProgressView()
                        } else {
                            Label("Sync Apple Health", systemImage: "arrow.triangle.2.circlepath")
                        }
                    }
                    .disabled(isSyncingHealth)
                }
            }
        }
        .task {
            await syncFromHealth(silent: true)
        }
        .sheet(isPresented: $showingLogSheet) {
            LogWeightSheet()
                .environmentObject(store)
        }
    }

    private func syncFromHealth(silent: Bool) async {
        isSyncingHealth = true
        defer { isSyncingHealth = false }
        await store.syncWeightHistoryFromAppleHealth(silent: silent)
    }

    private func deleteEntry(_ id: UUID) {
        store.settings.weightHistoryKg.removeAll { $0.id == id }
        if let latest = store.settings.weightHistoryKg.sorted(by: { $0.date < $1.date }).last {
            store.settings.weightKg = latest.value
        }
    }
}

private struct LogWeightSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: TriFlowStore

    @State private var displayWeight: Double = 170.0
    @State private var entryDate: Date = Date()
    @State private var isSaving = false

    private var units: UnitSystem { store.settings.unitSystem }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        Text("Weight (\(units.weightSymbol))")
                        Spacer()
                        TextField("Weight", value: $displayWeight, format: .number.precision(.fractionLength(0...1)))
                            #if os(iOS)
                            .keyboardType(.decimalPad)
                            #endif
                            .multilineTextAlignment(.trailing)
                            .frame(width: 82)
                            .textFieldStyle(.roundedBorder)
                        Text(units.weightSymbol)
                            .foregroundStyle(.secondary)
                    }
                    Stepper(
                        String(format: "Fine Adjust: %.1f %@", displayWeight, units.weightSymbol),
                        value: $displayWeight,
                        in: units == .imperial ? 70...400 : 32...180,
                        step: 0.5
                    )
                    DatePicker("Date", selection: $entryDate, in: ...Date(), displayedComponents: [.date, .hourAndMinute])
                } header: {
                    Text("New Weight Measurement")
                } footer: {
                    if store.healthKitService.isAvailableOnThisDevice {
                        Text("Saves directly to TriFlow and Apple Health so your weight history stays in sync everywhere.")
                    }
                }
            }
            .navigationTitle("Log Weight")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isSaving ? "Saving..." : "Save") {
                        isSaving = true
                        let kg = units.toKilograms(displayWeight: displayWeight)
                        let dt = entryDate
                        Task {
                            await store.recordAndSyncWeight(kilograms: kg, date: dt)
                            isSaving = false
                            dismiss()
                        }
                    }
                    .bold()
                    .disabled(isSaving)
                }
            }
            .onAppear {
                displayWeight = (units.formatWeight(kilograms: store.settings.weightKg) * 10).rounded() / 10
            }
        }
    }
}

// MARK: - Cycling FTP Over Time Graph & Exact 1W Update

private struct FTPHistoryView: View {
    @EnvironmentObject private var store: TriFlowStore
    @State private var showingUpdateSheet = false

    private var sortedHistory: [MetricHistoryPoint] {
        store.settings.ftpHistoryWatts.sorted { $0.date < $1.date }
    }

    private var yDomain: ClosedRange<Double> {
        let vals = sortedHistory.map(\.value)
        guard let lo = vals.min(), let hi = vals.max() else {
            return 120...300
        }
        let pad = max(12.0, (hi - lo) * 0.25)
        return max(50, lo - pad)...(hi + pad)
    }

    private var ftpChange: Int? {
        guard sortedHistory.count >= 2,
              let first = sortedHistory.first?.value,
              let last = sortedHistory.last?.value else { return nil }
        return Int((last - first).rounded())
    }

    private var wattsPerKg: Double {
        Double(store.settings.ftpWatts) / max(35.0, store.settings.weightKg)
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                // Summary Card
                TriGlassCard(accent: TriTheme.electricCyan) {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("CURRENT CYCLING FTP")
                                .font(.caption2.bold())
                                .tracking(1.1)
                                .foregroundStyle(.secondary)
                            HStack(alignment: .firstTextBaseline, spacing: 6) {
                                Text("\(store.settings.ftpWatts)")
                                    .font(.system(size: 36, weight: .heavy, design: .rounded))
                                    .monospacedDigit()
                                    .foregroundStyle(TriTheme.electricCyan)
                                Text("W")
                                    .font(.headline)
                                    .foregroundStyle(.secondary)
                                Text(String(format: "• %.2f W/kg", wattsPerKg))
                                    .font(.subheadline.bold())
                                    .foregroundStyle(.white.opacity(0.85))
                            }
                            if let delta = ftpChange {
                                Text("\(delta >= 0 ? "+" : "")\(delta) W since first entry")
                                    .font(.caption.bold())
                                    .foregroundStyle(delta >= 0 ? TriTheme.runEmerald : TriTheme.coralOrange)
                            } else {
                                Text("Log FTP tests over time to track power gains")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        Button {
                            showingUpdateSheet = true
                        } label: {
                            Label("Update FTP", systemImage: "plus")
                                .font(.subheadline.bold())
                                .padding(.horizontal, 14)
                                .padding(.vertical, 10)
                                .background(TriTheme.electricCyan, in: Capsule())
                                .foregroundStyle(.black)
                        }
                        .buttonStyle(.plain)
                    }
                }

                // FTP Trend Chart
                TriGlassCard {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Label("FTP Progression (Watts)", systemImage: "chart.xyaxis.line")
                                .font(.headline)
                            Spacer()
                            Text("\(sortedHistory.count) \(sortedHistory.count == 1 ? "entry" : "entries")")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        Chart(sortedHistory) { pt in
                            AreaMark(
                                x: .value("Date", pt.date),
                                yStart: .value("Baseline", yDomain.lowerBound),
                                yEnd: .value("FTP", pt.value)
                            )
                            .foregroundStyle(
                                LinearGradient(
                                    colors: [TriTheme.electricCyan.opacity(0.35), .clear],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )

                            LineMark(
                                x: .value("Date", pt.date),
                                y: .value("FTP", pt.value),
                                series: .value("Metric", "FTP")
                            )
                            .foregroundStyle(TriTheme.electricCyan)
                            .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))

                            PointMark(
                                x: .value("Date", pt.date),
                                y: .value("FTP", pt.value)
                            )
                            .foregroundStyle(TriTheme.electricCyan)
                            .symbolSize(46)
                        }
                        .chartYScale(domain: yDomain)
                        .frame(height: 210)
                    }
                }

                // Power Zones Preview
                TriGlassCard {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("POWER ZONES (BASED ON \(store.settings.ftpWatts) W)")
                            .font(.caption2.bold())
                            .tracking(1.1)
                            .foregroundStyle(.secondary)

                        let ftp = Double(store.settings.ftpWatts)
                        zoneRow("Z1 Recovery", range: "< \(Int((ftp * 0.55).rounded())) W", color: .gray)
                        zoneRow("Z2 Endurance", range: "\(Int((ftp * 0.56).rounded())) – \(Int((ftp * 0.75).rounded())) W", color: .blue)
                        zoneRow("Z3 Tempo", range: "\(Int((ftp * 0.76).rounded())) – \(Int((ftp * 0.90).rounded())) W", color: .green)
                        zoneRow("Z4 Threshold", range: "\(Int((ftp * 0.91).rounded())) – \(Int((ftp * 1.05).rounded())) W", color: .yellow)
                        zoneRow("Z5 VO2 Max", range: "\(Int((ftp * 1.06).rounded())) – \(Int((ftp * 1.20).rounded())) W", color: .orange)
                        zoneRow("Z6 Anaerobic", range: "> \(Int((ftp * 1.20).rounded())) W", color: .pink)
                    }
                }

                // History Entries
                VStack(alignment: .leading, spacing: 10) {
                    Text("HISTORY")
                        .font(.caption.bold())
                        .tracking(1.1)
                        .foregroundStyle(.secondary)

                    ForEach(sortedHistory.reversed()) { entry in
                        TriGlassCard {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("\(Int(entry.value.rounded())) W")
                                        .font(.headline.monospacedDigit())
                                        .foregroundStyle(TriTheme.electricCyan)
                                    Text(entry.date.formatted(date: .abbreviated, time: .shortened))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                if store.settings.ftpHistoryWatts.count > 1 {
                                    Button(role: .destructive) {
                                        deleteEntry(entry.id)
                                    } label: {
                                        Image(systemName: "trash")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                }
            }
            .padding(16)
        }
        .background(TriTheme.heroBackground)
        .preferredColorScheme(.dark)
        .navigationTitle("Cycling FTP")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .sheet(isPresented: $showingUpdateSheet) {
            LogFTPSheet()
                .environmentObject(store)
        }
    }

    private func zoneRow(_ name: String, range: String, color: Color) -> some View {
        HStack {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(name).font(.subheadline)
            Spacer()
            Text(range)
                .font(.subheadline.bold().monospacedDigit())
                .foregroundStyle(.secondary)
        }
    }

    private func deleteEntry(_ id: UUID) {
        store.settings.ftpHistoryWatts.removeAll { $0.id == id }
        if let latest = store.settings.ftpHistoryWatts.sorted(by: { $0.date < $1.date }).last {
            store.settings.ftpWatts = Int(latest.value.rounded())
        }
    }
}

private struct LogFTPSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: TriFlowStore

    @State private var ftpWatts: Int = 200
    @State private var entryDate: Date = Date()

    var body: some View {
        NavigationStack {
            Form {
                Section("New Cycling FTP (1W Precision)") {
                    HStack {
                        Text("FTP")
                        Spacer()
                        TextField("Watts", value: $ftpWatts, format: .number)
                            #if os(iOS)
                            .keyboardType(.numberPad)
                            #endif
                            .multilineTextAlignment(.trailing)
                            .frame(width: 78)
                            .textFieldStyle(.roundedBorder)
                        Text("W")
                            .foregroundStyle(.secondary)
                    }
                    Stepper("Adjust by 1W: \(ftpWatts) W", value: $ftpWatts, in: 60...600, step: 1)
                    DatePicker("Date", selection: $entryDate, in: ...Date(), displayedComponents: [.date, .hourAndMinute])
                }
            }
            .navigationTitle("Update FTP")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        store.settings.recordFTP(watts: ftpWatts, date: entryDate)
                        store.showToast("Updated FTP to \(ftpWatts) W")
                        dismiss()
                    }
                    .bold()
                }
            }
            .onAppear {
                ftpWatts = store.settings.ftpWatts
            }
        }
    }
}

// MARK: - Direct MCP & Local REST API Bridge Settings

private struct MCPBridgeSettingsView: View {
    @EnvironmentObject private var store: TriFlowStore
    @ObservedObject var server: TriFlowLocalAPIServer
    @State private var showToken = false

    private var maskedToken: String {
        let tok = store.localAPIToken
        guard tok.count > 10 else { return tok }
        return "\(tok.prefix(7))••••••••\(tok.suffix(4))"
    }

    var body: some View {
        Form {
            Section {
                Toggle("Enable Local MCP & REST API Server", isOn: $store.localAPIEnabled)

                HStack {
                    Text("Server Status")
                    Spacer()
                    HStack(spacing: 6) {
                        Circle()
                            .fill(server.isRunning ? TriTheme.runEmerald : Color.gray)
                            .frame(width: 8, height: 8)
                        Text(server.isRunning ? "Listening on 127.0.0.1:\(server.activePort)" : "Stopped")
                            .font(.caption.bold())
                            .foregroundStyle(server.isRunning ? TriTheme.runEmerald : .secondary)
                    }
                }

                Stepper("Local Port: \(store.localAPIPort)", value: $store.localAPIPort, in: 1024...65000, step: 1)

                if let err = server.lastError {
                    Text(err)
                        .font(.caption)
                        .foregroundStyle(.orange)
                }

                if server.requestCount > 0 {
                    LabeledContent("Requests Handled", value: "\(server.requestCount)")
                }
            } header: {
                Text("Loopback Server")
            } footer: {
                Text("Binds strictly to localhost (127.0.0.1) and requires your Bearer token so external AI clients on your device can safely read & write TriFlow data.")
            }

            Section {
                HStack {
                    Text("MCP Endpoint")
                    Spacer()
                    Text(server.mcpEndpointURLString)
                        .font(.caption.monospaced())
                        .foregroundStyle(TriTheme.electricCyan)
                        .lineLimit(1)
                }

                HStack {
                    Text("Bearer Token")
                    Spacer()
                    Text(showToken ? store.localAPIToken : maskedToken)
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Button {
                    showToken.toggle()
                } label: {
                    Label(showToken ? "Hide Token" : "Reveal Token", systemImage: showToken ? "eye.slash" : "eye")
                }

                Button {
                    copySettingsClipboard(store.localAPIToken)
                    store.showToast("Copied TriFlow API Bearer Token")
                } label: {
                    Label("Copy Bearer Token", systemImage: "doc.on.doc")
                }

                Button {
                    copySettingsClipboard(server.mcpConfigSnippet(token: store.localAPIToken))
                    store.showToast("Copied MCP Client JSON Config")
                } label: {
                    Label("Copy MCP Config JSON (Claude / Cursor)", systemImage: "curlybraces")
                        .font(.subheadline.bold())
                        .foregroundStyle(TriTheme.electricCyan)
                }

                Button(role: .destructive) {
                    store.rotateLocalAPIToken()
                } label: {
                    Label("Rotate Bearer Token", systemImage: "key.radiowaves.forward")
                }
            } header: {
                Text("Authentication & Client Config")
            }

            Section("Available MCP Tools (POST /mcp)") {
                endpointRow("get_athlete_profile", desc: "Pull FTP, weight, max HR, units & weekly split")
                endpointRow("get_recent_activities", desc: "Pull completed workouts from Apple Health & KICKR")
                endpointRow("get_training_calendar", desc: "Pull scheduled workouts, races & off days")
                endpointRow("schedule_workouts", desc: "Write cycling/run/swim plans (with intervals & Watch sync)")
                endpointRow("schedule_race", desc: "Add a target race (e.g., April 25, 2027)")
                endpointRow("set_day_status", desc: "Mark past/future missed or off days with reasons")
                endpointRow("undo_ai_write", desc: "Revert any AI write by write_id")
            }

            Section("Direct REST API Endpoints") {
                endpointRow("GET /api/v1/profile", desc: "Athlete settings & FTP")
                endpointRow("GET /api/v1/workouts", desc: "Recent multi-sport workouts")
                endpointRow("GET /api/v1/calendar", desc: "Races, scheduled workouts & off days")
                endpointRow("POST /api/v1/schedule", desc: "Write workouts/off days (returns write_id)")
                endpointRow("POST /api/v1/races", desc: "Schedule a race (returns write_id)")
                endpointRow("POST /api/v1/day-status", desc: "Update missed/off day reasons")
                endpointRow("POST /api/v1/undo", desc: "Undo latest or specified write_id")
            }
        }
        .navigationTitle("MCP & API Setup")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }

    private func endpointRow(_ name: String, desc: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(name)
                .font(.caption.bold().monospaced())
                .foregroundStyle(TriTheme.electricCyan)
            Text(desc)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 1)
    }
}

// MARK: - Remote Cloud MCP & Sync Settings (Claude Mobile / Antigravity Mobile)

private struct RemoteCloudMCPSettingsView: View {
    @EnvironmentObject private var store: TriFlowStore
    @ObservedObject var cloudSync: TriFlowCloudSyncService
    @Environment(\.openURL) private var openURL

    @State private var showToken = false

    var body: some View {
        Form {
            Section {
                HStack {
                    Label("Status", systemImage: cloudSync.isConfigured ? "checkmark.circle.fill" : "icloud.slash")
                        .foregroundStyle(cloudSync.isConfigured ? TriTheme.runEmerald : .secondary)
                    Spacer()
                    if cloudSync.isSyncing {
                        ProgressView()
                    } else {
                        Text(cloudSync.isConfigured ? "Connected" : "Token Needed")
                            .font(.caption.bold())
                            .foregroundStyle(cloudSync.isConfigured ? TriTheme.runEmerald : .orange)
                    }
                }

                if let syncedAt = cloudSync.lastSyncedAt {
                    LabeledContent("Last Sync", value: syncedAt.formatted(date: .abbreviated, time: .shortened))
                }
                if let summary = cloudSync.lastSyncSummary {
                    Text(summary)
                        .font(.caption)
                        .foregroundStyle(TriTheme.runEmerald)
                }
                if let err = cloudSync.lastError {
                    Text(err)
                        .font(.caption)
                        .foregroundStyle(.red)
                }

                Toggle("Auto-Sync on App Open & Edits", isOn: $cloudSync.autoSyncEnabled)

                if let portalURL = cloudSync.portalURL {
                    Button {
                        openURL(portalURL)
                    } label: {
                        Label("Open Remote MCP Portal (Get Token)", systemImage: "safari.fill")
                            .font(.subheadline.bold())
                            .foregroundStyle(TriTheme.electricCyan)
                    }
                }
            } header: {
                Text("Remote Cloud MCP")
            } footer: {
                Text("Sign in with Google on the Remote MCP Portal, tap 'Generate New MCP Link', and paste your personal token below so Claude mobile & Antigravity mobile stay synced with TriFlow 24/7.")
            }

            Section("Server & Personal Token") {
                TextField("Remote MCP Base URL", text: $cloudSync.cloudBaseURL)
                    #if os(iOS)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                    #endif

                if showToken {
                    TextField("Personal Sync / MCP Token (tf_live_...)", text: $cloudSync.cloudAPIToken)
                        #if os(iOS)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        #endif
                } else {
                    SecureField("Personal Sync / MCP Token (tf_live_...)", text: $cloudSync.cloudAPIToken)
                        #if os(iOS)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        #endif
                }

                Button {
                    showToken.toggle()
                } label: {
                    Label(showToken ? "Hide Token" : "Show Token", systemImage: showToken ? "eye.slash" : "eye")
                }

                Button {
                    Task {
                        await store.syncWithCloudMCP(forceLocalCalendar: false)
                        if cloudSync.lastError == nil {
                            store.showToast(cloudSync.lastSyncSummary ?? "Synced with Remote MCP")
                        }
                    }
                } label: {
                    Label("Sync Now (Pull AI Plans & Push Activities)", systemImage: "arrow.triangle.2.circlepath")
                        .font(.subheadline.bold())
                        .foregroundStyle(TriTheme.electricCyan)
                }
                .disabled(!cloudSync.isConfigured || cloudSync.isSyncing)

                if cloudSync.isConfigured {
                    Button {
                        copySettingsClipboard(cloudSync.mobileMcpURLString)
                        store.showToast("Copied Mobile MCP URL for Claude / Antigravity")
                    } label: {
                        Label("Copy Mobile MCP URL (Claude / Antigravity)", systemImage: "doc.on.doc")
                    }
                }
            }
        }
        .navigationTitle("Remote Cloud MCP")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }
}

// MARK: - AI Write Audit Log & 1-Tap Undo

private struct AIWriteHistoryView: View {
    @EnvironmentObject private var store: TriFlowStore
    @ObservedObject var cloudSync: TriFlowCloudSyncService

    var body: some View {
        Group {
            if store.aiWriteHistory.isEmpty && cloudSync.remoteAIWrites.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "arrow.uturn.backward.circle")
                        .font(.system(size: 44))
                        .foregroundStyle(TriTheme.electricCyan)
                    Text("No AI Writes Yet")
                        .font(.headline)
                    Text("Whenever an AI writes to TriFlow via Remote MCP, Local MCP, Deep Link, or External AI Paste, a full snapshot is saved here so you can undo it in 1 tap.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 28)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(TriTheme.heroBackground)
            } else {
                List {
                    if !cloudSync.remoteAIWrites.isEmpty {
                        Section {
                            ForEach(cloudSync.remoteAIWrites) { record in
                                VStack(alignment: .leading, spacing: 8) {
                                    HStack(alignment: .top, spacing: 8) {
                                        VStack(alignment: .leading, spacing: 3) {
                                            HStack(spacing: 6) {
                                                Text(record.source)
                                                    .font(.caption2.bold())
                                                    .padding(.horizontal, 7)
                                                    .padding(.vertical, 2)
                                                    .background(TriTheme.runEmerald.opacity(0.20), in: Capsule())
                                                    .foregroundStyle(TriTheme.runEmerald)
                                                if record.isUndone {
                                                    Text("Undone")
                                                        .font(.caption2.bold())
                                                        .padding(.horizontal, 7)
                                                        .padding(.vertical, 2)
                                                        .background(Color.orange.opacity(0.20), in: Capsule())
                                                        .foregroundStyle(.orange)
                                                }
                                            }
                                            Text(record.summary)
                                                .font(.subheadline.bold())
                                                .strikethrough(record.isUndone)
                                            Text(record.timestamp.formatted(date: .abbreviated, time: .shortened))
                                                .font(.caption2)
                                                .foregroundStyle(.secondary)
                                        }
                                        Spacer(minLength: 6)
                                        if !record.isUndone {
                                            Button {
                                                Task {
                                                    let ok = await cloudSync.undoRemoteAIWrite(writeID: record.id, store: store)
                                                    store.showToast(ok ? "Undid remote AI write & restored calendar" : (cloudSync.lastError ?? "Undo failed"))
                                                }
                                            } label: {
                                                Label("Undo", systemImage: "arrow.uturn.backward")
                                                    .font(.caption.bold())
                                                    .padding(.horizontal, 12)
                                                    .padding(.vertical, 7)
                                                    .background(TriTheme.coralOrange, in: Capsule())
                                                    .foregroundStyle(.black)
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }
                                }
                                .padding(.vertical, 4)
                            }
                        } header: {
                            Text("Remote Cloud MCP Writes")
                        }
                    }

                    if !store.aiWriteHistory.isEmpty {
                        Section {
                            ForEach(store.aiWriteHistory) { record in
                                VStack(alignment: .leading, spacing: 8) {
                                    HStack(alignment: .top, spacing: 8) {
                                        VStack(alignment: .leading, spacing: 3) {
                                            HStack(spacing: 6) {
                                                Text(record.source)
                                                    .font(.caption2.bold())
                                                    .padding(.horizontal, 7)
                                                    .padding(.vertical, 2)
                                                    .background(TriTheme.electricCyan.opacity(0.18), in: Capsule())
                                                    .foregroundStyle(TriTheme.electricCyan)
                                                if record.isUndone {
                                                    Text("Undone")
                                                        .font(.caption2.bold())
                                                        .padding(.horizontal, 7)
                                                        .padding(.vertical, 2)
                                                        .background(Color.orange.opacity(0.20), in: Capsule())
                                                        .foregroundStyle(.orange)
                                                }
                                            }
                                            Text(record.summary)
                                                .font(.subheadline.bold())
                                                .strikethrough(record.isUndone)
                                            Text(record.timestamp.formatted(date: .abbreviated, time: .shortened))
                                                .font(.caption2)
                                                .foregroundStyle(.secondary)
                                        }
                                        Spacer(minLength: 6)
                                        if !record.isUndone {
                                            Button {
                                                withAnimation(.spring(response: 0.25)) {
                                                    _ = store.undoAIWrite(id: record.id)
                                                }
                                            } label: {
                                                Label("Undo", systemImage: "arrow.uturn.backward")
                                                    .font(.caption.bold())
                                                    .padding(.horizontal, 12)
                                                    .padding(.vertical, 7)
                                                    .background(TriTheme.coralOrange, in: Capsule())
                                                    .foregroundStyle(.black)
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }
                                }
                                .padding(.vertical, 4)
                            }
                        } header: {
                            Text("On-Device / Local MCP Writes")
                        } footer: {
                            Text("Tapping Undo restores your calendar workouts, races, and off-day markers to their exact state right before that AI write.")
                        }

                        Section {
                            Button("Clear Local Write History", role: .destructive) {
                                store.clearAIWriteHistory()
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("AI Write History")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .task {
            if cloudSync.isConfigured {
                await store.syncWithCloudMCP(forceLocalCalendar: false)
            }
        }
    }
}

private struct CoachVoicePickerView: View {
    @EnvironmentObject private var store: TriFlowStore
    @State private var lastAuditionedVoice: CoachVoiceStyle?

    var body: some View {
        Form {
            Section {
                ForEach(CoachVoiceStyle.allCases) { voice in
                    let isSelected = (store.settings.coachVoiceStyle == voice)
                    Button {
                        store.settings.coachVoiceStyle = voice
                        lastAuditionedVoice = voice
                        store.rideAudioService.playCoachVoiceSample(for: voice)
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: lastAuditionedVoice == voice ? "waveform.circle.fill" : "play.circle.fill")
                                .font(.title3)
                                .foregroundStyle(isSelected ? .cyan : .secondary)

                            VStack(alignment: .leading, spacing: 2) {
                                Text(voice.displayName)
                                    .font(.body.weight(isSelected ? .semibold : .regular))
                                    .foregroundStyle(.primary)
                                Text(voice.usesCloudNeuralVoice ? "AI Neural Voice • Bundled Preview" : "Apple On-Device Voice • Works Fully Offline")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }

                            Spacer(minLength: 8)

                            if isSelected {
                                Image(systemName: "checkmark")
                                    .font(.subheadline.bold())
                                    .foregroundStyle(.cyan)
                            }
                        }
                        .contentShape(Rectangle())
                        .padding(.vertical, 2)
                    }
                    .buttonStyle(.plain)
                }
            } header: {
                Text("Select & Audition Coach Voice")
            } footer: {
                Text("Sample phrase: \"\(RideAudioCueService.coachSampleSentence)\"")
            }
        }
        .navigationTitle("Coach Voice")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .onDisappear {
            store.rideAudioService.stopSpeaking()
        }
    }
}

private func copySettingsClipboard(_ text: String) {
    #if os(iOS)
    UIPasteboard.general.string = text
    #elseif os(macOS)
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(text, forType: .string)
    #endif
}

