import SwiftUI
import TriCore

/// High-craft 4-step TriFlow onboarding:
/// 1) Welcome, Units (Imperial default), & Language with tactile card pickers
/// 2) Athlete Profile — 1-tap Apple Health import + Name, Birthday (full date), Height, Weight, & interactive FTP Zone slider
/// 3) Weekly Triathlon Rhythm (Strength, Swim, Run, Bike) with live visual rings & discipline accents
/// 4) Integrations — Apple Health & Fitness (Exertion Level) + Strava OAuth2 + Wahoo KICKR CORE II overview
public struct OnboardingFlowView: View {
    @EnvironmentObject private var store: TriFlowStore
    @State private var step: Int = 0

    @State private var unitSystem: UnitSystem = .imperial
    @State private var language: AppLanguage = .system
    @State private var firstName: String = ""
    @State private var lastName: String = ""
    @State private var birthday: Date = AthleteSettings.defaultBirthday(ageYears: 26)
    @State private var heightFeet: Int = 5
    @State private var heightInches: Int = 10
    @State private var heightCmMetric: Int = 178
    @State private var biologicalSex: String? = nil
    @State private var displayWeight: Double = 170
    @State private var ftpWatts: Int = 220
    @State private var liftDays: Int = 4
    @State private var swimDays: Int = 3
    @State private var runDays: Int = 3
    @State private var bikeDays: Int = 2

    @State private var isImportingHealth = false
    @State private var importedFields: [String] = []
    @State private var healthImportStatus: String?
    @State private var stravaClientID: String = ""
    @State private var stravaClientSecret: String = ""
    @State private var autoSyncStrava: Bool = false
    @State private var isConnectingStrava = false
    @State private var stravaStatus: String?

    public init() {}

    private var computedAge: Int {
        AthleteSettings.age(fromBirthday: birthday)
    }

    private var currentHeightCm: Double {
        unitSystem == .imperial
            ? UnitSystem.cm(feet: heightFeet, inches: heightInches)
            : Double(heightCmMetric)
    }

    private var totalWeeklySessions: Int {
        liftDays + swimDays + runDays + bikeDays
    }

    public var body: some View {
        ZStack {
            TriTheme.heroBackground

            VStack(spacing: 0) {
                progressHeader
                    .padding(.horizontal, 24)
                    .padding(.top, 16)
                    .padding(.bottom, 8)

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 20) {
                        switch step {
                        case 0: welcomeAndPreferencesStep
                        case 1: profileStep
                        case 2: triathlonScheduleStep
                        default: hardwareAndSyncStep
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.vertical, 12)
                }
                .scrollDismissesKeyboard(.interactively)

                footerControls
                    .padding(.horizontal, 24)
                    .padding(.top, 12)
                    .padding(.bottom, 22)
            }
            .frame(maxWidth: 600)
        }
        .preferredColorScheme(.dark)
        .onAppear { loadInitialValues() }
    }

    // MARK: - Top Progress Header

    private var progressHeader: some View {
        VStack(spacing: 10) {
            HStack {
                Text("STEP \(step + 1) OF 4")
                    .font(.caption.bold())
                    .tracking(1.4)
                    .foregroundStyle(TriTheme.electricCyan)
                Spacer()
                if step == 3 {
                    Button("Skip & Enter") {
                        finishOnboarding()
                    }
                    .font(.caption.bold())
                    .foregroundStyle(.secondary)
                }
            }
            HStack(spacing: 8) {
                ForEach(0..<4, id: \.self) { idx in
                    Capsule()
                        .fill(idx <= step ? AnyShapeStyle(TriTheme.brandGradient) : AnyShapeStyle(Color.white.opacity(0.14)))
                        .frame(height: 5)
                        .animation(.spring(response: 0.35), value: step)
                }
            }
        }
    }

    // MARK: - Bottom CTA Controls

    private var footerControls: some View {
        HStack(spacing: 12) {
            if step > 0 {
                Button {
                    withAnimation(.spring(response: 0.32)) { step -= 1 }
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.headline)
                        .frame(width: 48, height: 50)
                        .background(TriTheme.cardSurface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(TriTheme.cardBorder, lineWidth: 1))
                }
                .buttonStyle(.plain)
            }

            Button {
                if step < 3 {
                    withAnimation(.spring(response: 0.32)) { step += 1 }
                } else {
                    finishOnboarding()
                }
            } label: {
                HStack {
                    Text(step < 3 ? "Continue" : "Launch TriFlow")
                    Spacer()
                    Image(systemName: step < 3 ? "arrow.right" : "bolt.fill")
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(TriPrimaryButtonStyle())
        }
    }

    // MARK: - Step 1: Welcome, Units & Language

    private var welcomeAndPreferencesStep: some View {
        VStack(alignment: .leading, spacing: 22) {
            // Hero Medallion
            HStack(spacing: 14) {
                ZStack {
                    Circle()
                        .fill(TriTheme.brandGradient.opacity(0.22))
                        .frame(width: 64, height: 64)
                    Circle()
                        .stroke(TriTheme.brandGradient, lineWidth: 2)
                        .frame(width: 64, height: 64)
                    Image(systemName: "figure.outdoor.cycle")
                        .font(.title.bold())
                        .foregroundStyle(TriTheme.brandGradient)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("TriFlow")
                        .font(.system(size: 34, weight: .heavy, design: .rounded))
                    Text("Swim • Bike • Run • Lift")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(TriTheme.electricCyan)
                }
            }

            Text("Smart trainer precision meets your complete triathlon week—built natively for iPhone, Mac, and Apple Watch.")
                .font(.body)
                .foregroundStyle(.secondary)

            // Tactile Unit Cards
            VStack(alignment: .leading, spacing: 10) {
                Text("MEASUREMENT UNITS")
                    .font(.caption.bold())
                    .tracking(1.1)
                    .foregroundStyle(.secondary)

                HStack(spacing: 12) {
                    unitOptionCard(
                        unit: .imperial,
                        title: "Imperial",
                        subtitle: "mi • mph • ft • lb",
                        badge: "Default"
                    )
                    unitOptionCard(
                        unit: .metric,
                        title: "Metric",
                        subtitle: "km • km/h • cm • kg",
                        badge: nil
                    )
                }
                .fixedSize(horizontal: false, vertical: true)
            }

            // Language Card
            TriGlassCard {
                HStack {
                    Label("App Language", systemImage: "globe")
                        .font(.headline)
                    Spacer()
                    Picker("Language", selection: $language) {
                        ForEach(AppLanguage.allCases) { lang in
                            Text(lang.displayName).tag(lang)
                        }
                    }
                    .pickerStyle(.menu)
                    .tint(TriTheme.electricCyan)
                }
            }
        }
    }

    private func unitOptionCard(unit: UnitSystem, title: String, subtitle: String, badge: String?) -> some View {
        let selected = unitSystem == unit
        return Button {
            let old = unitSystem
            withAnimation(.spring(response: 0.25)) {
                unitSystem = unit
                let kg = old.toKilograms(displayWeight: displayWeight)
                displayWeight = unit.formatWeight(kilograms: kg).rounded()
                if unit == .metric {
                    heightCmMetric = Int(UnitSystem.cm(feet: heightFeet, inches: heightInches).rounded())
                } else {
                    let fi = UnitSystem.feetAndInches(fromCm: Double(heightCmMetric))
                    heightFeet = fi.feet
                    heightInches = fi.inches
                }
            }
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(title)
                        .font(.headline)
                        .foregroundStyle(.white)
                    Spacer()
                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(selected ? TriTheme.electricCyan : .secondary)
                }
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if let badge {
                    Text(badge.uppercased())
                        .font(.system(size: 9, weight: .bold))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(TriTheme.electricCyan.opacity(0.2), in: Capsule())
                        .foregroundStyle(TriTheme.electricCyan)
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(selected ? TriTheme.electricCyan.opacity(0.14) : TriTheme.cardSurface)
                    .overlay(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .stroke(selected ? TriTheme.electricCyan : TriTheme.cardBorder, lineWidth: selected ? 1.8 : 1)
                    )
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Step 2: Athlete Profile + Apple Health Pull + Live FTP Zones

    private var profileStep: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Athlete Profile")
                    .font(.system(size: 30, weight: .heavy, design: .rounded))
                Text("Power realistic cycling physics, virtual gears, and personalized heart-rate & power zones.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            if store.healthKitService.isAvailableOnThisDevice {
                TriGlassCard(accent: TriTheme.healthPink) {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 12) {
                            Image(systemName: "heart.fill")
                                .font(.title2)
                                .foregroundStyle(TriTheme.healthPink)
                                .frame(width: 42, height: 42)
                                .background(TriTheme.healthPink.opacity(0.18), in: RoundedRectangle(cornerRadius: 12))

                            VStack(alignment: .leading, spacing: 2) {
                                Text("Auto-Fill from Apple Health")
                                    .font(.headline)
                                Text("Birthday, height, weight & cycling FTP")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                        }

                        Button {
                            Task { await importFromAppleHealth() }
                        } label: {
                            HStack {
                                if isImportingHealth {
                                    ProgressView().tint(.white)
                                } else {
                                    Image(systemName: "arrow.down.heart.fill")
                                    Text(importedFields.isEmpty ? "Pull from Apple Health" : "Refresh from Apple Health")
                                }
                            }
                            .font(.subheadline.bold())
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(TriTheme.healthPink, in: RoundedRectangle(cornerRadius: 12))
                            .foregroundStyle(.white)
                        }
                        .buttonStyle(.plain)
                        .disabled(isImportingHealth)

                        if let healthImportStatus {
                            Text(healthImportStatus)
                                .font(.caption)
                                .foregroundStyle(importedFields.isEmpty ? Color.secondary : TriTheme.runEmerald)
                        }
                    }
                }
            }

            // Biometrics Card
            TriGlassCard {
                VStack(spacing: 14) {
                    HStack {
                        Label("First Name", systemImage: "person.fill")
                            .foregroundStyle(.secondary)
                        Spacer()
                        TextField("First name", text: $firstName)
                            #if os(iOS)
                            .textContentType(.givenName)
                            #endif
                            .multilineTextAlignment(.trailing)
                            .submitLabel(.next)
                            .frame(maxWidth: 190)
                    }
                    Divider().overlay(Color.white.opacity(0.08))

                    HStack {
                        Label("Last Name", systemImage: "person.text.rectangle")
                            .foregroundStyle(.secondary)
                        Spacer()
                        TextField("Last name", text: $lastName)
                            #if os(iOS)
                            .textContentType(.familyName)
                            #endif
                            .multilineTextAlignment(.trailing)
                            .submitLabel(.done)
                            .frame(maxWidth: 190)
                    }
                    Divider().overlay(Color.white.opacity(0.08))

                    DatePicker(
                        selection: $birthday,
                        in: ...Date(),
                        displayedComponents: .date
                    ) {
                        Label("Birthday", systemImage: "calendar")
                            .foregroundStyle(.secondary)
                    }
                    .tint(TriTheme.electricCyan)

                    Divider().overlay(Color.white.opacity(0.08))

                    if unitSystem == .imperial {
                        HStack {
                            Label("Height", systemImage: "ruler")
                                .foregroundStyle(.secondary)
                            Spacer()
                            Picker("Feet", selection: $heightFeet) {
                                ForEach(4...7, id: \.self) { Text("\($0) ft").tag($0) }
                            }
                            .pickerStyle(.menu)
                            .tint(.white)
                            Picker("Inches", selection: $heightInches) {
                                ForEach(0...11, id: \.self) { Text("\($0) in").tag($0) }
                            }
                            .pickerStyle(.menu)
                            .tint(.white)
                        }
                    } else {
                        HStack {
                            Label("Height", systemImage: "ruler")
                                .foregroundStyle(.secondary)
                            Spacer()
                            compactStepper(value: $heightCmMetric, range: 120...230, step: 1, suffix: "cm")
                        }
                    }

                    Divider().overlay(Color.white.opacity(0.08))

                    HStack {
                        Label("Weight", systemImage: "scalemass.fill")
                            .foregroundStyle(.secondary)
                        Spacer()
                        compactDoubleStepper(
                            value: $displayWeight,
                            range: unitSystem == .imperial ? 80...350 : 36...160,
                            step: 1,
                            suffix: unitSystem.weightSymbol
                        )
                    }
                }
            }

            // Interactive FTP & Power Zones Card
            TriGlassCard(accent: TriTheme.electricCyan) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .center, spacing: 8) {
                        Label("Cycling FTP", systemImage: "bolt.fill")
                            .font(.headline)
                            .foregroundStyle(TriTheme.electricCyan)
                        Spacer()
                        TextField("FTP", value: $ftpWatts, format: .number)
                            #if os(iOS)
                            .keyboardType(.numberPad)
                            #endif
                            .font(.system(size: 26, weight: .heavy, design: .rounded))
                            .monospacedDigit()
                            .multilineTextAlignment(.trailing)
                            .frame(width: 78)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
                        Text("W")
                            .font(.headline)
                            .foregroundStyle(.secondary)
                    }

                    HStack(spacing: 10) {
                        Slider(
                            value: Binding(
                                get: { Double(max(60, min(500, ftpWatts))) },
                                set: { ftpWatts = Int($0.rounded()) }
                            ),
                            in: 80...450,
                            step: 1
                        )
                        .tint(TriTheme.electricCyan)

                        Stepper("", value: $ftpWatts, in: 60...500, step: 1)
                            .labelsHidden()
                    }

                    // Live Z1-Z5 Zone Preview Strip
                    HStack(spacing: 4) {
                        zoneChip(label: "Z2", range: "\(Int(Double(ftpWatts) * 0.56))–\(Int(Double(ftpWatts) * 0.75))W", color: .blue)
                        zoneChip(label: "Z3", range: "\(Int(Double(ftpWatts) * 0.76))–\(Int(Double(ftpWatts) * 0.90))W", color: .green)
                        zoneChip(label: "Z4", range: "\(Int(Double(ftpWatts) * 0.91))–\(Int(Double(ftpWatts) * 1.05))W", color: .yellow)
                    }

                    HStack {
                        Text("Age \(computedAge) • Max HR ~\(AthleteSettings.estimatedMaxHR(age: computedAge)) bpm")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(String(format: "%.2f W/kg", Double(ftpWatts) / max(40.0, unitSystem.toKilograms(displayWeight: displayWeight))))
                            .font(.caption.bold())
                            .foregroundStyle(TriTheme.electricCyan)
                    }
                }
            }
        }
    }

    private func zoneChip(label: String, range: String, color: Color) -> some View {
        VStack(spacing: 2) {
            Text(label)
                .font(.caption2.bold())
                .foregroundStyle(color)
            Text(range)
                .font(.system(size: 10, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.white.opacity(0.85))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .background(color.opacity(0.14), in: RoundedRectangle(cornerRadius: 10))
    }

    // MARK: - Step 3: Weekly Triathlon Rhythm

    private var triathlonScheduleStep: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Your Weekly Rhythm")
                    .font(.system(size: 30, weight: .heavy, design: .rounded))
                Text("\(totalWeeklySessions) total sessions/week across all four disciplines—editable anytime.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            VStack(spacing: 12) {
                disciplineGoalRow(discipline: .lifting, subtitle: "Strength & injury resilience", count: $liftDays)
                disciplineGoalRow(discipline: .swimming, subtitle: "Pool or open water", count: $swimDays)
                disciplineGoalRow(discipline: .running, subtitle: "Base, tempo & brick runs", count: $runDays)
                disciplineGoalRow(discipline: .cycling, subtitle: "Wahoo KICKR CORE II & routes", count: $bikeDays)
            }
        }
    }

    private func disciplineGoalRow(discipline: TrainingDiscipline, subtitle: String, count: Binding<Int>) -> some View {
        let color = TriTheme.color(for: discipline)
        return TriGlassCard(accent: count.wrappedValue > 0 ? color : nil) {
            HStack(spacing: 14) {
                Image(systemName: discipline.systemImage)
                    .font(.title3.bold())
                    .foregroundStyle(color)
                    .frame(width: 44, height: 44)
                    .background(color.opacity(0.18), in: RoundedRectangle(cornerRadius: 12))

                VStack(alignment: .leading, spacing: 2) {
                    Text(discipline.displayName).font(.headline)
                    Text(subtitle).font(.caption).foregroundStyle(.secondary)
                }

                Spacer()

                compactStepper(value: count, range: 0...7, step: 1, suffix: "×/wk")
            }
        }
    }

    // MARK: - Step 4: Apple Health, Strava & Smart Trainer

    private var hardwareAndSyncStep: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Connect & Sync")
                    .font(.system(size: 30, weight: .heavy, design: .rounded))
                Text("Keep your rides, lifts, swims, runs, and Apple Fitness Exertion Levels synced everywhere.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            // Apple Health Card
            TriGlassCard(accent: TriTheme.healthPink) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Label("Apple Health & Fitness", systemImage: "heart.text.square.fill")
                            .font(.headline)
                            .foregroundStyle(TriTheme.healthPink)
                        Spacer()
                        if store.healthKitService.isAuthorized {
                            Label("Connected", systemImage: "checkmark.circle.fill")
                                .font(.caption.bold())
                                .foregroundStyle(TriTheme.runEmerald)
                        }
                    }
                    Text("Syncs cycling power, cadence, Polar H10 heart rate, multi-sport workouts, and your 1–10 Apple Fitness Exertion Level.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if !store.healthKitService.isAuthorized && store.healthKitService.isAvailableOnThisDevice {
                        Button("Authorize Apple Health") {
                            Task { await importFromAppleHealth() }
                        }
                        .font(.subheadline.bold())
                        .buttonStyle(.borderedProminent)
                        .tint(TriTheme.healthPink)
                    }
                }
            }

            // Strava Card
            TriGlassCard(accent: TriTheme.coralOrange) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Label("Strava Direct Sync", systemImage: "arrow.up.forward.circle.fill")
                            .font(.headline)
                            .foregroundStyle(TriTheme.coralOrange)
                        Spacer()
                        if store.stravaService.isConnected {
                            Label(store.stravaService.connectedAthleteName ?? "Connected", systemImage: "checkmark.circle.fill")
                                .font(.caption.bold())
                                .foregroundStyle(TriTheme.runEmerald)
                        }
                    }

                    Text("Upload completed `.fit` rides with power, HR, and Virtual/Live route maps automatically.")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    TextField("Strava Client ID", text: $stravaClientID)
                        .textFieldStyle(.roundedBorder)
                        #if os(iOS)
                        .keyboardType(.numberPad)
                        #endif

                    SecureField("Strava Client Secret", text: $stravaClientSecret)
                        .textFieldStyle(.roundedBorder)

                    Toggle("Auto-upload rides to Strava", isOn: $autoSyncStrava)
                        .tint(TriTheme.coralOrange)

                    Button {
                        Task { await connectStrava() }
                    } label: {
                        HStack {
                            if isConnectingStrava {
                                ProgressView().tint(.white)
                            } else {
                                Text(store.stravaService.isConnected ? "Reconnect Strava" : "Connect Strava")
                            }
                        }
                        .font(.subheadline.bold())
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(TriTheme.coralOrange, in: RoundedRectangle(cornerRadius: 12))
                        .foregroundStyle(.white)
                    }
                    .buttonStyle(.plain)
                    .disabled(isConnectingStrava)

                    if let stravaStatus {
                        Text(stravaStatus)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Text("Free personal API app: strava.com/settings/api • Callback domain: `strava-callback`. Optional—you can connect later in Settings.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }

            // Trainer Ready Note
            TriGlassCard {
                HStack(spacing: 12) {
                    Image(systemName: "gearshape.2.fill")
                        .font(.title3)
                        .foregroundStyle(TriTheme.electricCyan)
                    Text("24-speed Zwift Cog virtual shifting is pre-enabled for your Wahoo KICKR CORE II. Pair your trainer & Polar H10 anytime from the Ride tab.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    // MARK: - Tactile Stepper Helpers

    private func compactStepper(value: Binding<Int>, range: ClosedRange<Int>, step: Int, suffix: String) -> some View {
        HStack(spacing: 10) {
            Button {
                value.wrappedValue = max(range.lowerBound, value.wrappedValue - step)
            } label: {
                Image(systemName: "minus")
                    .font(.caption.bold())
                    .frame(width: 30, height: 30)
                    .background(Color.white.opacity(0.12), in: Circle())
            }
            .buttonStyle(.plain)

            Text("\(value.wrappedValue) \(suffix)")
                .font(.subheadline.bold().monospacedDigit())
                .frame(minWidth: 56)

            Button {
                value.wrappedValue = min(range.upperBound, value.wrappedValue + step)
            } label: {
                Image(systemName: "plus")
                    .font(.caption.bold())
                    .frame(width: 30, height: 30)
                    .background(Color.white.opacity(0.12), in: Circle())
            }
            .buttonStyle(.plain)
        }
    }

    private func compactDoubleStepper(value: Binding<Double>, range: ClosedRange<Double>, step: Double, suffix: String) -> some View {
        HStack(spacing: 10) {
            Button {
                value.wrappedValue = max(range.lowerBound, value.wrappedValue - step)
            } label: {
                Image(systemName: "minus")
                    .font(.caption.bold())
                    .frame(width: 30, height: 30)
                    .background(Color.white.opacity(0.12), in: Circle())
            }
            .buttonStyle(.plain)

            Text("\(Int(value.wrappedValue.rounded())) \(suffix)")
                .font(.subheadline.bold().monospacedDigit())
                .frame(minWidth: 56)

            Button {
                value.wrappedValue = min(range.upperBound, value.wrappedValue + step)
            } label: {
                Image(systemName: "plus")
                    .font(.caption.bold())
                    .frame(width: 30, height: 30)
                    .background(Color.white.opacity(0.12), in: Circle())
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - Actions

    private func loadInitialValues() {
        unitSystem = store.settings.unitSystem
        language = store.settings.language
        firstName = store.settings.firstName
        lastName = store.settings.lastName
        birthday = store.settings.birthday ?? AthleteSettings.defaultBirthday(ageYears: store.settings.age)
        let fi = UnitSystem.feetAndInches(fromCm: store.settings.heightCm)
        heightFeet = fi.feet
        heightInches = fi.inches
        heightCmMetric = Int(store.settings.heightCm.rounded())
        biologicalSex = store.settings.biologicalSex
        displayWeight = unitSystem.formatWeight(kilograms: store.settings.weightKg).rounded()
        ftpWatts = store.settings.ftpWatts
        stravaClientID = store.stravaService.clientID
        stravaClientSecret = store.stravaService.clientSecret
        autoSyncStrava = store.settings.autoSyncStrava
    }

    private func connectStrava() async {
        isConnectingStrava = true
        defer { isConnectingStrava = false }
        store.stravaService.saveCredentials(clientID: stravaClientID, clientSecret: stravaClientSecret)
        do {
            try await store.stravaService.authorize()
            autoSyncStrava = true
            let count = await store.importWorkoutsFromStrava(days: 60, silent: true)
            stravaStatus = count > 0
                ? "Connected as \(store.stravaService.connectedAthleteName ?? "Athlete") • Imported \(count) workouts!"
                : "Connected as \(store.stravaService.connectedAthleteName ?? "Athlete")!"
        } catch {
            stravaStatus = error.localizedDescription
        }
    }

    private func importFromAppleHealth() async {
        isImportingHealth = true
        defer { isImportingHealth = false }
        do {
            let profile = try await store.healthKitService.fetchAthleteProfile()
            if let dob = profile.birthday { birthday = dob }
            if let cm = profile.heightCm {
                heightCmMetric = Int(cm.rounded())
                let fi = UnitSystem.feetAndInches(fromCm: cm)
                heightFeet = fi.feet
                heightInches = fi.inches
            }
            if let kg = profile.weightKg {
                displayWeight = unitSystem.formatWeight(kilograms: kg).rounded()
            }
            if let ftp = profile.ftpWatts { ftpWatts = ftp }
            if let sex = profile.biologicalSex { biologicalSex = sex }

            importedFields = profile.importedFieldNames.filter { $0 != "Resting HR" }
            healthImportStatus = importedFields.isEmpty
                ? "Authorized Apple Health — enter any missing fields below."
                : "Imported: \(importedFields.joined(separator: " • "))"
        } catch {
            healthImportStatus = error.localizedDescription
        }
    }

    private func finishOnboarding() {
        var updated = store.settings
        updated.hasCompletedOnboarding = true
        updated.unitSystem = unitSystem
        updated.language = language
        updated.firstName = firstName.trimmingCharacters(in: .whitespacesAndNewlines)
        updated.lastName = lastName.trimmingCharacters(in: .whitespacesAndNewlines)
        updated.name = updated.fullName
        updated.birthday = birthday
        updated.age = computedAge
        updated.heightCm = currentHeightCm
        updated.biologicalSex = biologicalSex
        let newWeightKg = unitSystem.toKilograms(displayWeight: displayWeight)
        if abs(newWeightKg - updated.weightKg) > 0.2 || updated.weightHistoryKg.isEmpty {
            updated.recordWeight(kilograms: newWeightKg)
        } else {
            updated.weightKg = newWeightKg
        }
        if ftpWatts != updated.ftpWatts || updated.ftpHistoryWatts.isEmpty {
            updated.recordFTP(watts: ftpWatts)
        } else {
            updated.ftpWatts = ftpWatts
        }
        updated.maxHeartRate = AthleteSettings.estimatedMaxHR(age: computedAge)
        updated.autoSyncStrava = autoSyncStrava
        updated.weeklyTargets = WeeklyTrainingTargets(
            strengthSessionsPerWeek: liftDays,
            swimSessionsPerWeek: swimDays,
            runSessionsPerWeek: runDays,
            bikeSessionsPerWeek: bikeDays
        )
        store.settings = updated
    }
}
