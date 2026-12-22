import SwiftUI
import TriCore

/// Brief 4-step initial onboarding: Units (Imperial default), Language, Name/Age/Weight/FTP, and Weekly Triathlon Goals.
public struct OnboardingFlowView: View {
    @EnvironmentObject private var store: TriFlowStore
    @State private var step: Int = 0

    @State private var unitSystem: UnitSystem = .imperial
    @State private var language: AppLanguage = .system
    @State private var name: String = ""
    @State private var age: Int = 30
    @State private var displayWeight: Double = 170
    @State private var ftpWatts: Int = 220
    @State private var liftDays: Int = 4
    @State private var swimDays: Int = 3
    @State private var runDays: Int = 3
    @State private var bikeDays: Int = 2
    @State private var healthStatusText: String = "Not connected yet"

    public init() {}

    public var body: some View {
        VStack(spacing: 24) {
            // Top step progress
            HStack(spacing: 8) {
                ForEach(0..<4, id: \.self) { idx in
                    Capsule()
                        .fill(idx <= step ? Color.accentColor : Color.secondary.opacity(0.25))
                        .frame(height: 5)
                }
            }
            .padding(.top, 16)
            .padding(.horizontal, 24)

            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    switch step {
                    case 0: welcomeAndPreferencesStep
                    case 1: profileStep
                    case 2: triathlonScheduleStep
                    default: hardwareAndSyncStep
                    }
                }
                .padding(24)
            }

            HStack {
                if step > 0 {
                    Button("Back") {
                        withAnimation { step -= 1 }
                    }
                    .buttonStyle(.bordered)
                }
                Spacer()
                if step < 3 {
                    Button("Continue") {
                        withAnimation { step += 1 }
                    }
                    .buttonStyle(.borderedProminent)
                } else {
                    Button("Start Training") {
                        finishOnboarding()
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
        }
        .frame(maxWidth: 620)
        .onAppear {
            unitSystem = store.settings.unitSystem
            language = store.settings.language
            name = store.settings.name
            age = store.settings.age
            displayWeight = unitSystem.formatWeight(kilograms: store.settings.weightKg).rounded()
            ftpWatts = store.settings.ftpWatts
        }
    }

    private var welcomeAndPreferencesStep: some View {
        VStack(alignment: .leading, spacing: 18) {
            Label("Welcome to TriFlow", systemImage: "figure.outdoor.cycle")
                .font(.largeTitle.bold())
            Text("Your all-in-one indoor cycling & triathlon companion for iPhone, Mac, and Apple Watch.")
                .foregroundStyle(.secondary)

            GroupBox("Measurement Units") {
                Picker("Units", selection: $unitSystem) {
                    ForEach(UnitSystem.allCases) { unit in
                        Text(unit.displayName).tag(unit)
                    }
                }
                .pickerStyle(.inline)
                .onChange(of: unitSystem) { oldValue, newValue in
                    let kg = oldValue.toKilograms(displayWeight: displayWeight)
                    displayWeight = newValue.formatWeight(kilograms: kg).rounded()
                }
            }

            GroupBox("Language") {
                Picker("App Language", selection: $language) {
                    ForEach(AppLanguage.allCases) { lang in
                        Text(lang.displayName).tag(lang)
                    }
                }
                .pickerStyle(.menu)
            }
        }
    }

    private var profileStep: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Athlete Profile")
                .font(.title.bold())
            Text("Used for accurate cycling physics, virtual shifting resistance, and power/HR zones.")
                .foregroundStyle(.secondary)

            GroupBox("Basics") {
                VStack(spacing: 14) {
                    HStack {
                        Text("Name")
                        Spacer()
                        TextField("Your name", text: $name)
                            .multilineTextAlignment(.trailing)
                            .frame(maxWidth: 220)
                    }
                    Divider()
                    Stepper("Age: \(age)", value: $age, in: 14...90)
                    Divider()
                    HStack {
                        Text("Weight (\(unitSystem.weightSymbol))")
                        Spacer()
                        Stepper("\(Int(displayWeight)) \(unitSystem.weightSymbol)", value: $displayWeight, in: 80...350, step: 1)
                    }
                    Divider()
                    Stepper("Cycling FTP: \(ftpWatts) W", value: $ftpWatts, in: 80...500, step: 5)
                }
                .padding(.vertical, 4)
            }

            Text("Estimated Max Heart Rate: \(AthleteSettings.estimatedMaxHR(age: age)) bpm (editable anytime in Settings).")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var triathlonScheduleStep: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Weekly Triathlon Rhythm")
                .font(.title.bold())
            Text("Pre-configured for your balanced multi-sport schedule. Phase 2 & AI planning will build around these targets.")
                .foregroundStyle(.secondary)

            GroupBox("Sessions per Week") {
                VStack(spacing: 12) {
                    Stepper("Strength / Lifting: \(liftDays)× / wk", value: $liftDays, in: 0...7)
                    Divider()
                    Stepper("Swimming: \(swimDays)× / wk", value: $swimDays, in: 0...7)
                    Divider()
                    Stepper("Running: \(runDays)× / wk", value: $runDays, in: 0...7)
                    Divider()
                    Stepper("Cycling: \(bikeDays)× / wk", value: $bikeDays, in: 0...7)
                }
                .padding(.vertical, 4)
            }
        }
    }

    private var hardwareAndSyncStep: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Trainer, Sensors & Sync")
                .font(.title.bold())
            Text("TriFlow connects directly to your Wahoo KICKR CORE II (FTMS), Polar H10 chest strap, OpenBikeControl / Zwift Click shifters, Apple Watch, Apple Fitness, and Strava.")
                .foregroundStyle(.secondary)

            GroupBox("Apple Health & Fitness (Exertion Level)") {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Syncs indoor cycling power, cadence, Polar H10 heart rate, active energy, and your 1–10 Apple Fitness Exertion Level.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    HStack {
                        Button("Connect Apple Health") {
                            Task {
                                do {
                                    try await store.healthKitService.requestAuthorization()
                                    healthStatusText = "Apple Health authorized"
                                } catch {
                                    healthStatusText = error.localizedDescription
                                }
                            }
                        }
                        .buttonStyle(.bordered)
                        Spacer()
                        Text(healthStatusText)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            GroupBox("Zwift Cog Virtual Shifting") {
                Text("24-speed software virtual shifting is enabled by default for your KICKR CORE II Zwift Cog. Use on-screen paddles, Mac keys ([ / ]), or any OpenBikeControl / Zwift Click controller in SIM & Free Ride modes.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func finishOnboarding() {
        var updated = store.settings
        updated.hasCompletedOnboarding = true
        updated.unitSystem = unitSystem
        updated.language = language
        updated.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        updated.age = age
        updated.weightKg = unitSystem.toKilograms(displayWeight: displayWeight)
        updated.ftpWatts = ftpWatts
        updated.maxHeartRate = AthleteSettings.estimatedMaxHR(age: age)
        updated.weeklyTargets = WeeklyTrainingTargets(
            strengthSessionsPerWeek: liftDays,
            swimSessionsPerWeek: swimDays,
            runSessionsPerWeek: runDays,
            bikeSessionsPerWeek: bikeDays
        )
        store.settings = updated
    }
}
