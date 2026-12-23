import SwiftUI
import Charts
import TriCore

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

            Section("Units & Language") {
                Picker("Measurement Units", selection: $store.settings.unitSystem) {
                    ForEach(UnitSystem.allCases) { unit in
                        Text(unit.shortName).tag(unit)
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
                VStack(alignment: .leading) {
                    Text("Trainer Difficulty: \(Int((store.settings.virtualShifting.trainerDifficulty * 100).rounded()))%")
                    Slider(value: $store.settings.virtualShifting.trainerDifficulty, in: 0.25...1.0, step: 0.05)
                }
                Toggle("3-Second Power Smoothing Display", isOn: $store.settings.threeSecondPowerSmoothing)
                Toggle("ERG Anti-Death-Spiral Guard", isOn: $store.settings.ergRecoveryGuardEnabled)
                Toggle("Auto-Pause When Coasting", isOn: $store.settings.autoPauseEnabled)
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
                Toggle("Auto-Upload Rides to Strava", isOn: $store.settings.autoSyncStrava)
                TextField("Strava Client ID", text: $stravaClientID)
                SecureField("Strava Client Secret", text: $stravaClientSecret)
                HStack {
                    Button(strava.isConnected ? "Reconnect Strava" : "Connect Strava") {
                        strava.saveCredentials(clientID: stravaClientID, clientSecret: stravaClientSecret)
                        Task {
                            do {
                                try await strava.authorize()
                                stravaMessage = "Connected as \(strava.connectedAthleteName ?? "Athlete")"
                            } catch {
                                stravaMessage = error.localizedDescription
                            }
                        }
                    }
                    .buttonStyle(.borderedProminent)

                    if strava.isConnected {
                        Button("Disconnect", role: .destructive) {
                            strava.disconnect()
                            stravaMessage = "Disconnected from Strava."
                        }
                    }
                }
                if let name = strava.connectedAthleteName, strava.isConnected {
                    Text("Connected Athlete: \(name)")
                        .font(.caption)
                        .foregroundStyle(.green)
                }
                if let stravaMessage {
                    Text(stravaMessage)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Text("Create a free personal Strava API app at strava.com/settings/api with Authorization Callback Domain set to `strava-callback` (redirect `triflow://strava-callback`).")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Spotify Music Control (PKCE)") {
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
                    Label(
                        store.spotifyService.isConnected ? "Reconnect Spotify Account" : "Sign In & Connect Spotify",
                        systemImage: "link.circle.fill"
                    )
                    .font(.subheadline.bold())
                    .foregroundStyle(Color(red: 0.11, green: 0.73, blue: 0.33))
                }

                Button {
                    store.showSpotifySheet = true
                } label: {
                    Label("Open Spotify DJ & Official Runna Playlists", systemImage: "music.note.list")
                }

                if store.spotifyService.isConnected {
                    Button("Disconnect Spotify", role: .destructive) {
                        store.spotifyService.disconnect()
                        spotifyMessage = "Disconnected from Spotify."
                    }
                }

                if let name = store.spotifyService.connectedDisplayName, store.spotifyService.isConnected {
                    Text("Connected Account: \(name)")
                        .font(.caption)
                        .foregroundStyle(.green)
                } else if store.spotifyService.isConnected {
                    Text("Connected to Spotify")
                        .font(.caption)
                        .foregroundStyle(.green)
                }
                if let spotifyMessage {
                    Text(spotifyMessage)
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
                Text("In developer.spotify.com/dashboard: 1) Check 'Web API', 2) Add Redirect URI `triflow://spotify-callback`, 3) Add your Spotify account email under User Management, then tap 'Sign In & Connect Spotify' above.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Triathlon Weekly Schedule") {
                Stepper("Strength / Lifting: \(store.settings.weeklyTargets.strengthSessionsPerWeek)× / wk", value: $store.settings.weeklyTargets.strengthSessionsPerWeek, in: 0...7)
                Stepper("Swimming: \(store.settings.weeklyTargets.swimSessionsPerWeek)× / wk", value: $store.settings.weeklyTargets.swimSessionsPerWeek, in: 0...7)
                Stepper("Running: \(store.settings.weeklyTargets.runSessionsPerWeek)× / wk", value: $store.settings.weeklyTargets.runSessionsPerWeek, in: 0...7)
                Stepper("Cycling: \(store.settings.weeklyTargets.bikeSessionsPerWeek)× / wk", value: $store.settings.weeklyTargets.bikeSessionsPerWeek, in: 0...7)
            }

            Section {
                ForEach(TrainingDiscipline.supportDisciplines) { discipline in
                    let enabledBinding = Binding<Bool>(
                        get: { store.settings.weeklyTargets.isEnabled(discipline) },
                        set: { store.settings.weeklyTargets.setEnabled($0, for: discipline) }
                    )
                    VStack(alignment: .leading, spacing: 6) {
                        Toggle(isOn: enabledBinding) {
                            Label(discipline.displayName, systemImage: discipline.systemImage)
                        }
                        if store.settings.weeklyTargets.isEnabled(discipline) {
                            let targetVal = store.settings.weeklyTargets.target(for: discipline)
                            Stepper(
                                targetVal == 0 ? "Weekly Goal: Track Only" : "Weekly Goal: \(targetVal)× / wk",
                                value: Binding<Int>(
                                    get: { store.settings.weeklyTargets.target(for: discipline) },
                                    set: { store.settings.weeklyTargets.setTarget($0, for: discipline) }
                                ),
                                in: 0...7
                            )
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 2)
                }
            } header: {
                Text("Recovery & Support Disciplines")
            } footer: {
                Text("Toggle which extra disciplines show on your Training tab and optional weekly targets (leave at 'Track Only' to log without adding to your weekly goal ring).")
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

    private var units: UnitSystem { store.settings.unitSystem }

    private var sortedHistory: [MetricHistoryPoint] {
        store.settings.weightHistoryKg.sorted { $0.date < $1.date }
    }

    private var displayPoints: [(id: UUID, date: Date, displayValue: Double)] {
        sortedHistory.map { ($0.id, $0.date, units.formatWeight(kilograms: $0.value)) }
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
                                Text(String(format: "%+.1f %@ since first entry", delta, units.weightSymbol))
                                    .font(.caption.bold())
                                    .foregroundStyle(delta <= 0 ? TriTheme.runEmerald : TriTheme.coralOrange)
                            } else {
                                Text("Log entries over time to track your trend")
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

                // Trend Chart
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

                            PointMark(
                                x: .value("Date", pt.date),
                                y: .value("Weight", pt.displayValue)
                            )
                            .foregroundStyle(TriTheme.runEmerald)
                            .symbolSize(46)
                        }
                        .chartYScale(domain: yDomain)
                        .frame(height: 210)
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
        .sheet(isPresented: $showingLogSheet) {
            LogWeightSheet()
                .environmentObject(store)
        }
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

    private var units: UnitSystem { store.settings.unitSystem }

    var body: some View {
        NavigationStack {
            Form {
                Section("New Weight Measurement") {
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
                    Button("Save") {
                        let kg = units.toKilograms(displayWeight: displayWeight)
                        store.settings.recordWeight(kilograms: kg, date: entryDate)
                        store.showToast(String(format: "Logged %.1f %@", displayWeight, units.weightSymbol))
                        dismiss()
                    }
                    .bold()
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
