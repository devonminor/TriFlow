import SwiftUI
import TriCore

/// Settings view for athlete profile, Imperial/Metric units, language, Zwift Cog 24-speed virtual shifting,
/// Apple HealthKit authorization, Strava OAuth2 personal API setup, and re-running onboarding.
public struct SettingsView: View {
    @EnvironmentObject private var store: TriFlowStore
    @ObservedObject private var strava: StravaSyncService

    @State private var stravaClientID: String = ""
    @State private var stravaClientSecret: String = ""
    @State private var stravaMessage: String?

    public init(strava: StravaSyncService) {
        self._strava = ObservedObject(wrappedValue: strava)
    }

    public var body: some View {
        Form {
            Section("Athlete Profile") {
                TextField("Name", text: $store.settings.name)
                Stepper("Age: \(store.settings.age)", value: $store.settings.age, in: 14...90)
                Stepper("Cycling FTP: \(store.settings.ftpWatts) W", value: $store.settings.ftpWatts, in: 80...500, step: 5)
                Stepper("Max Heart Rate: \(store.settings.maxHeartRate) bpm", value: $store.settings.maxHeartRate, in: 120...220)
                Stepper("Resting Heart Rate: \(store.settings.restingHeartRate) bpm", value: $store.settings.restingHeartRate, in: 35...100)
                HStack {
                    Text("Weight (\(store.settings.unitSystem.weightSymbol))")
                    Spacer()
                    let currentDisp = store.settings.unitSystem.formatWeight(kilograms: store.settings.weightKg).rounded()
                    Stepper(
                        "\(Int(currentDisp)) \(store.settings.unitSystem.weightSymbol)",
                        value: Binding(
                            get: { currentDisp },
                            set: { store.settings.weightKg = store.settings.unitSystem.toKilograms(displayWeight: $0) }
                        ),
                        in: 40...350,
                        step: 1
                    )
                }
            }

            Section("Units & Language") {
                Picker("Measurement Units", selection: $store.settings.unitSystem) {
                    ForEach(UnitSystem.allCases) { unit in
                        Text(unit.displayName).tag(unit)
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

            Section("Triathlon Weekly Schedule") {
                Stepper("Strength / Lifting: \(store.settings.weeklyTargets.strengthSessionsPerWeek)× / wk", value: $store.settings.weeklyTargets.strengthSessionsPerWeek, in: 0...7)
                Stepper("Swimming: \(store.settings.weeklyTargets.swimSessionsPerWeek)× / wk", value: $store.settings.weeklyTargets.swimSessionsPerWeek, in: 0...7)
                Stepper("Running: \(store.settings.weeklyTargets.runSessionsPerWeek)× / wk", value: $store.settings.weeklyTargets.runSessionsPerWeek, in: 0...7)
                Stepper("Cycling: \(store.settings.weeklyTargets.bikeSessionsPerWeek)× / wk", value: $store.settings.weeklyTargets.bikeSessionsPerWeek, in: 0...7)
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
        }
    }
}
