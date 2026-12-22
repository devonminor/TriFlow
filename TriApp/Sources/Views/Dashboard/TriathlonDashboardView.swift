import SwiftUI
import SwiftData
import TriCore

/// Flagship Triathlon Multi-Sport Hub showing all 4 disciplines (Strength, Swim, Run, Bike),
/// weekly target completion ring, Apple Health workout ingestion, Quick Log with Effort Score,
/// and 1-tap launch into the Wahoo KICKR CORE II Smart Trainer.
public struct TriathlonDashboardView: View {
    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject private var store: TriFlowStore
    @Query(sort: \SavedRideEntity.startDate, order: .reverse) private var savedRides: [SavedRideEntity]

    @State private var selectedDisciplineFilter: TrainingDiscipline? = nil
    @State private var quickLogDiscipline: TrainingDiscipline? = nil
    @State private var selectedActivity: MultiSportSession? = nil
    @State private var isRefreshingHealth = false

    public init() {}

    private var units: UnitSystem { store.settings.unitSystem }

    private var allSessions: [MultiSportSession] {
        var combined: [MultiSportSession] = store.healthWorkouts + store.manualSessions
        let existingIDs = Set(combined.map(\.id))

        for ride in savedRides {
            if let hkIDStr = ride.healthKitWorkoutUUIDString,
               let hkID = UUID(uuidString: hkIDStr),
               existingIDs.contains(hkID) {
                continue
            }
            if existingIDs.contains(ride.id) { continue }
            combined.append(
                MultiSportSession(
                    id: ride.id,
                    discipline: .cycling,
                    title: ride.title,
                    startDate: ride.startDate,
                    durationSeconds: ride.durationSeconds,
                    distanceMeters: ride.distanceMeters,
                    averagePowerWatts: ride.averagePowerWatts,
                    effortScore: ride.effortScore,
                    source: "TriFlow"
                )
            )
        }
        // Automatically collapse & merge duplicate workouts logged by both Apple Watch & Strava
        return MultiSportSession.deduplicated(combined)
    }

    private var startOfCurrentWeek: Date {
        let cal = Calendar.current
        let comps = cal.dateComponents([.yearForWeekOfYear, .weekOfYear], from: Date())
        return cal.date(from: comps) ?? Calendar.current.date(byAdding: .day, value: -7, to: Date())!
    }

    private var thisWeekSessions: [MultiSportSession] {
        allSessions.filter { $0.startDate >= startOfCurrentWeek }
    }

    private var totalWeeklyGoal: Int {
        let t = store.settings.weeklyTargets
        return max(1, t.strengthSessionsPerWeek + t.swimSessionsPerWeek + t.runSessionsPerWeek + t.bikeSessionsPerWeek)
    }

    private func countThisWeek(for discipline: TrainingDiscipline) -> Int {
        thisWeekSessions.filter { $0.discipline == discipline }.count
    }

    private func minutesThisWeek(for discipline: TrainingDiscipline) -> Int {
        let secs = thisWeekSessions
            .filter { $0.discipline == discipline }
            .reduce(0.0) { $0 + $1.durationSeconds }
        return Int((secs / 60.0).rounded())
    }

    private var recommendedNextDiscipline: TrainingDiscipline {
        let order: [TrainingDiscipline] = [.cycling, .lifting, .running, .swimming]
        return order.max { a, b in
            let remA = a.weeklyTarget(from: store.settings.weeklyTargets) - countThisWeek(for: a)
            let remB = b.weeklyTarget(from: store.settings.weeklyTargets) - countThisWeek(for: b)
            return remA < remB
        } ?? .cycling
    }

    public var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 24) {
                headerCard
                disciplinesGrid
                nextUpRecommendationCard
                recentActivitySection
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 16)
            .frame(maxWidth: .infinity)
        }
        .background(TriTheme.heroBackground)
        .preferredColorScheme(.dark)
        .navigationTitle("Training")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    Task { await refreshAppleHealth() }
                } label: {
                    if isRefreshingHealth {
                        ProgressView()
                    } else {
                        Label("Sync Health", systemImage: "arrow.triangle.2.circlepath")
                    }
                }
            }
        }
        .sheet(item: $quickLogDiscipline) { discipline in
            QuickLogSessionSheet(discipline: discipline)
                .environmentObject(store)
        }
        .sheet(item: $selectedActivity) { session in
            if let matchingRide = savedRides.first(where: { $0.id == session.id }),
               let record = matchingRide.decodeRecord() {
                RideSummarySheet(ride: record)
                    .environmentObject(store)
            } else {
                MultiSportActivityDetailSheet(session: session)
                    .environmentObject(store)
            }
        }
        .task {
            await refreshAppleHealth()
        }
    }

    // MARK: - Weekly Overview Hero Card

    private var headerCard: some View {
        let done = thisWeekSessions.count
        let progress = min(1.0, Double(done) / Double(totalWeeklyGoal))
        let greeting = store.settings.greetingName.isEmpty ? "This Week" : "\(store.settings.greetingName)'s Week"

        return TriGlassCard(accent: TriTheme.electricCyan) {
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("TRIATHLON HUB")
                        .font(.caption2.bold())
                        .tracking(1.3)
                        .foregroundStyle(TriTheme.electricCyan)
                    Text(greeting)
                        .font(.system(size: 24, weight: .heavy, design: .rounded))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Text("\(done) of \(totalWeeklyGoal) sessions this week")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)

                    HStack(spacing: 8) {
                        statPill(icon: "bolt.fill", text: "\(store.settings.ftpWatts)W FTP", color: TriTheme.electricCyan)
                        statPill(icon: "scalemass.fill", text: "\(Int(units.formatWeight(kilograms: store.settings.weightKg).rounded())) \(units.weightSymbol)", color: .white.opacity(0.85))
                    }
                }

                Spacer(minLength: 8)

                ZStack {
                    Circle()
                        .stroke(Color.white.opacity(0.12), lineWidth: 8)
                    Circle()
                        .trim(from: 0, to: progress)
                        .stroke(TriTheme.brandGradient, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    VStack(spacing: 0) {
                        Text("\(Int((progress * 100).rounded()))%")
                            .font(.system(size: 18, weight: .heavy, design: .rounded))
                            .monospacedDigit()
                        Text("GOAL")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(width: 72, height: 72)
            }
        }
    }

    private func statPill(icon: String, text: String, color: Color) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon).font(.caption2)
            Text(text).font(.caption2.bold()).lineLimit(1)
        }
        .foregroundStyle(color)
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(Color.white.opacity(0.08), in: Capsule())
    }

    // MARK: - 4-Discipline Triathlon Grid

    private var disciplinesGrid: some View {
        let columns = [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)]

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("DISCIPLINES")
                    .font(.caption.bold())
                    .tracking(1.2)
                    .foregroundStyle(.secondary)
                Spacer()
                if selectedDisciplineFilter != nil {
                    Button("Show All") { selectedDisciplineFilter = nil }
                        .font(.caption.bold())
                        .foregroundStyle(TriTheme.electricCyan)
                }
            }

            LazyVGrid(columns: columns, spacing: 14) {
                ForEach(TrainingDiscipline.allCases) { discipline in
                    disciplineCard(discipline)
                }
            }
        }
    }

    private func disciplineCard(_ discipline: TrainingDiscipline) -> some View {
        let done = countThisWeek(for: discipline)
        let goal = max(1, discipline.weeklyTarget(from: store.settings.weeklyTargets))
        let mins = minutesThisWeek(for: discipline)
        let color = TriTheme.color(for: discipline)
        let isSelected = selectedDisciplineFilter == discipline

        return TriGlassCard(accent: isSelected ? color : nil) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Image(systemName: discipline.systemImage)
                        .font(.headline)
                        .foregroundStyle(color)
                        .frame(width: 36, height: 36)
                        .background(color.opacity(0.18), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    Spacer()
                    Text("\(done)/\(goal)")
                        .font(.system(size: 19, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(done >= goal ? TriTheme.runEmerald : .white)
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text(discipline.displayName)
                        .font(.subheadline.bold())
                        .lineLimit(1)

                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.white.opacity(0.10))
                            Capsule()
                                .fill(color)
                                .frame(width: geo.size.width * min(1.0, Double(done) / Double(goal)))
                        }
                    }
                    .frame(height: 6)
                }

                HStack {
                    Text("\(mins) min")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    if discipline == .cycling {
                        Button("Ride") { store.selectedTab = .ride }
                            .font(.caption.bold())
                            .padding(.horizontal, 12)
                            .padding(.vertical, 5)
                            .background(color, in: Capsule())
                            .foregroundStyle(.black)
                            .buttonStyle(.plain)
                    } else {
                        Button("+ Log") { quickLogDiscipline = discipline }
                            .font(.caption.bold())
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(color.opacity(0.22), in: Capsule())
                            .foregroundStyle(color)
                            .buttonStyle(.plain)
                    }
                }
            }
        }
        .onTapGesture {
            withAnimation(.spring(response: 0.25)) {
                selectedDisciplineFilter = (selectedDisciplineFilter == discipline) ? nil : discipline
            }
        }
    }

    // MARK: - Next Up Smart Action Card

    private var nextUpRecommendationCard: some View {
        let next = recommendedNextDiscipline
        let color = TriTheme.color(for: next)
        let remaining = max(0, next.weeklyTarget(from: store.settings.weeklyTargets) - countThisWeek(for: next))

        return TriGlassCard(accent: color) {
            HStack(spacing: 14) {
                Image(systemName: next.systemImage)
                    .font(.title3.bold())
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(color, in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                VStack(alignment: .leading, spacing: 3) {
                    Text("UP NEXT • \(next.displayName.uppercased())")
                        .font(.caption2.bold())
                        .tracking(1.0)
                        .foregroundStyle(color)
                        .lineLimit(1)
                    Text(remaining > 0
                         ? "\(remaining) session\(remaining == 1 ? "" : "s") left this week"
                         : "Weekly target complete!")
                        .font(.subheadline.bold())
                        .lineLimit(1)
                }

                Spacer(minLength: 6)

                Button(next == .cycling ? "Trainer" : "Log") {
                    if next == .cycling {
                        store.selectedTab = .ride
                    } else {
                        quickLogDiscipline = next
                    }
                }
                .font(.caption.bold())
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(color, in: Capsule())
                .foregroundStyle(.black)
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - Recent Multi-Sport Activity Feed

    private var recentActivitySection: some View {
        let filtered = selectedDisciplineFilter == nil
            ? allSessions
            : allSessions.filter { $0.discipline == selectedDisciplineFilter }

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text((selectedDisciplineFilter.map { "RECENT \($0.displayName.uppercased())" } ?? "RECENT ACTIVITY"))
                    .font(.caption.bold())
                    .tracking(1.2)
                    .foregroundStyle(.secondary)
                Spacer()
                NavigationLink("All Rides") {
                    RideHistoryView()
                }
                .font(.caption.bold())
                .foregroundStyle(TriTheme.electricCyan)
            }

            if filtered.isEmpty {
                TriGlassCard {
                    VStack(spacing: 8) {
                        Image(systemName: "figure.mixed.cardio")
                            .font(.title2)
                            .foregroundStyle(TriTheme.electricCyan)
                        Text("No sessions logged yet")
                            .font(.subheadline.bold())
                        Text("Launch your Wahoo KICKR CORE II ride, log a Strength/Swim/Run session above, or sync Apple Watch workouts.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                }
            } else {
                VStack(spacing: 12) {
                    ForEach(filtered.prefix(10)) { session in
                        activityRow(session)
                    }
                }
            }
        }
    }

    private func activityRow(_ session: MultiSportSession) -> some View {
        let color = TriTheme.color(for: session.discipline)

        return TriGlassCard {
            HStack(spacing: 12) {
                Image(systemName: session.discipline.systemImage)
                    .font(.headline)
                    .foregroundStyle(color)
                    .frame(width: 38, height: 38)
                    .background(color.opacity(0.18), in: RoundedRectangle(cornerRadius: 11, style: .continuous))

                VStack(alignment: .leading, spacing: 5) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(session.title)
                            .font(.subheadline.bold())
                            .lineLimit(1)
                        Spacer(minLength: 4)
                        Text(session.startDate, style: .date)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }

                    HStack(spacing: 10) {
                        Text("\(Int((session.durationSeconds / 60.0).rounded())) min")
                        if let dist = session.distanceMeters, dist > 10 {
                            if session.discipline == .swimming {
                                Text(units == .imperial ? "\(Int((dist * 1.09361).rounded())) yd" : "\(Int(dist.rounded())) m")
                            } else {
                                Text(String(format: "%.1f %@", units.formatDistance(meters: dist), units.distanceSymbol))
                            }
                        }
                        if let watts = session.averagePowerWatts {
                            Text("\(watts)W")
                        }
                        Spacer(minLength: 0)
                        if let effort = session.effortScore {
                            Text("Effort \(effort)/10")
                                .font(.caption2.bold())
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(TriTheme.coralOrange.opacity(0.18), in: Capsule())
                                .foregroundStyle(TriTheme.coralOrange)
                        }
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                }

                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            selectedActivity = session
        }
    }

    private func refreshAppleHealth() async {
        guard store.healthKitService.isAvailableOnThisDevice else { return }
        isRefreshingHealth = true
        defer { isRefreshingHealth = false }
        if let workouts = try? await store.healthKitService.fetchRecentMultiSportWorkouts(days: 14) {
            store.healthWorkouts = workouts
        }
    }
}

/// Quick-log sheet for Strength, Swim, or Run sessions with Apple Fitness Exertion Level (1–10) sync.
private struct QuickLogSessionSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: TriFlowStore

    let discipline: TrainingDiscipline
    @State private var title: String = ""
    @State private var durationMinutes: Int = 45
    @State private var distanceInput: Double = 0
    @State private var effortScore: Int = 6
    @State private var notes: String = ""
    @State private var syncToHealth: Bool = true
    @State private var isSaving = false

    private var units: UnitSystem { store.settings.unitSystem }

    var body: some View {
        NavigationStack {
            Form {
                Section("Session Details") {
                    TextField("Title", text: $title)
                    Stepper("Duration: \(durationMinutes) min", value: $durationMinutes, in: 5...300, step: 5)
                    if discipline == .running {
                        Stepper(
                            String(format: "Distance: %.1f %@", distanceInput, units.distanceSymbol),
                            value: $distanceInput,
                            in: 0...30,
                            step: 0.5
                        )
                    } else if discipline == .swimming {
                        Stepper(
                            "Distance: \(Int(distanceInput)) \(units == .imperial ? "yd" : "m")",
                            value: $distanceInput,
                            in: 0...6000,
                            step: 100
                        )
                    }
                    TextField("Notes (e.g., sets/reps, intervals, splits)", text: $notes, axis: .vertical)
                        .lineLimit(2...4)
                }

                Section("Apple Fitness Exertion Level (1–10)") {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Effort: \(effortScore) / 10")
                            .font(.headline)
                        Slider(
                            value: Binding(
                                get: { Double(effortScore) },
                                set: { effortScore = Int($0.rounded()) }
                            ),
                            in: 1...10,
                            step: 1
                        )
                    }
                    if store.healthKitService.isAvailableOnThisDevice {
                        Toggle("Save to Apple Health & Fitness", isOn: $syncToHealth)
                    }
                }
            }
            .navigationTitle("Log \(discipline.displayName)")
            .onAppear {
                title = "\(discipline.displayName) Session"
                if discipline == .running { distanceInput = 4.0 }
                if discipline == .swimming { distanceInput = 1500 }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isSaving ? "Saving..." : "Save") {
                        Task { await saveSession() }
                    }
                    .disabled(isSaving)
                }
            }
        }
    }

    private func saveSession() async {
        isSaving = true
        defer { isSaving = false }

        let distanceMeters: Double?
        if discipline == .running && distanceInput > 0 {
            distanceMeters = units == .imperial ? distanceInput * 1609.344 : distanceInput * 1000.0
        } else if discipline == .swimming && distanceInput > 0 {
            distanceMeters = units == .imperial ? distanceInput / 1.09361 : distanceInput
        } else {
            distanceMeters = nil
        }

        let session = MultiSportSession(
            discipline: discipline,
            title: title.isEmpty ? "\(discipline.displayName) Session" : title,
            startDate: Date().addingTimeInterval(-Double(durationMinutes * 60)),
            durationSeconds: Double(durationMinutes * 60),
            distanceMeters: distanceMeters,
            effortScore: effortScore,
            notes: notes,
            source: "TriFlow"
        )

        store.manualSessions.insert(session, at: 0)

        if syncToHealth && store.healthKitService.isAvailableOnThisDevice {
            do {
                _ = try await store.healthKitService.syncMultiSportSession(session)
                store.showToast("Saved \(discipline.displayName) + Effort \(effortScore)/10 to Apple Health")
            } catch {
                store.showToast("Saved locally (\(error.localizedDescription))")
            }
        } else {
            store.showToast("Logged \(discipline.displayName) session")
        }
        dismiss()
    }
}

/// Detailed activity breakdown sheet when tapping any multi-sport session on the Training tab.
private struct MultiSportActivityDetailSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: TriFlowStore

    let session: MultiSportSession

    private var units: UnitSystem { store.settings.unitSystem }
    private var accent: Color { TriTheme.color(for: session.discipline) }

    private var endDate: Date {
        session.startDate.addingTimeInterval(session.durationSeconds)
    }

    private var formattedDuration: String {
        let total = Int(session.durationSeconds.rounded())
        let h = total / 3600
        let m = (total % 3600) / 60
        let s = total % 60
        if h > 0 {
            return String(format: "%dh %02dm", h, m)
        }
        return String(format: "%dm %02ds", m, s)
    }

    private var formattedDistance: String? {
        guard let dist = session.distanceMeters, dist > 10 else { return nil }
        if session.discipline == .swimming {
            return units == .imperial
                ? "\(Int((dist * 1.09361).rounded())) yd"
                : "\(Int(dist.rounded())) m"
        }
        return String(format: "%.2f %@", units.formatDistance(meters: dist), units.distanceSymbol)
    }

    private var paceOrSpeedInfo: (label: String, value: String)? {
        guard let dist = session.distanceMeters, dist > 50, session.durationSeconds > 10 else { return nil }
        switch session.discipline {
        case .cycling:
            let speedMps = dist / session.durationSeconds
            let disp = units.formatSpeed(metersPerSecond: speedMps)
            return ("AVG SPEED", String(format: "%.1f %@", disp, units.speedSymbol))
        case .running:
            let unitDist = units.formatDistance(meters: dist)
            guard unitDist > 0.01 else { return nil }
            let secPerUnit = session.durationSeconds / unitDist
            let mins = Int(secPerUnit) / 60
            let secs = Int(secPerUnit) % 60
            return ("AVG PACE", String(format: "%d:%02d /%@", mins, secs, units.distanceSymbol))
        case .swimming:
            let hundredUnits = units == .imperial ? (dist * 1.09361) / 100.0 : dist / 100.0
            guard hundredUnits > 0.1 else { return nil }
            let secPer100 = session.durationSeconds / hundredUnits
            let mins = Int(secPer100) / 60
            let secs = Int(secPer100) % 60
            return ("SWIM PACE", String(format: "%d:%02d /100%@", mins, secs, units == .imperial ? "yd" : "m"))
        case .lifting:
            return nil
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    // Hero Banner
                    TriGlassCard(accent: accent) {
                        HStack(spacing: 14) {
                            Image(systemName: session.discipline.systemImage)
                                .font(.title2.bold())
                                .foregroundStyle(.white)
                                .frame(width: 54, height: 54)
                                .background(accent, in: RoundedRectangle(cornerRadius: 15, style: .continuous))

                            VStack(alignment: .leading, spacing: 5) {
                                Text(session.discipline.displayName.uppercased())
                                    .font(.caption2.bold())
                                    .tracking(1.1)
                                    .foregroundStyle(accent)
                                Text(session.title)
                                    .font(.title3.bold())
                                    .fixedSize(horizontal: false, vertical: true)
                                Text("\(session.startDate.formatted(date: .abbreviated, time: .shortened)) – \(endDate.formatted(date: .omitted, time: .shortened))")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 0)
                        }
                    }

                    // Key Metrics Grid
                    let cols = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]
                    LazyVGrid(columns: cols, spacing: 12) {
                        detailTile(label: "DURATION", value: formattedDuration, accent: accent)

                        if let distStr = formattedDistance {
                            detailTile(label: "DISTANCE", value: distStr, accent: TriTheme.runEmerald)
                        }
                        if let pace = paceOrSpeedInfo {
                            detailTile(label: pace.label, value: pace.value, accent: TriTheme.electricCyan)
                        }
                        if let watts = session.averagePowerWatts {
                            detailTile(label: "AVG POWER", value: "\(watts) W", accent: TriTheme.electricCyan)
                        }
                        if let hr = session.averageHeartRateBPM {
                            detailTile(label: "AVG HEART RATE", value: "\(hr) bpm", accent: TriTheme.healthPink)
                        }
                        if let kcal = session.activeCalories, kcal > 0 {
                            detailTile(label: "ACTIVE ENERGY", value: "\(Int(kcal.rounded())) kcal", accent: TriTheme.coralOrange)
                        }
                        if let effort = session.effortScore {
                            detailTile(label: "EXERTION LEVEL", value: "\(effort) / 10", accent: TriTheme.coralOrange)
                        }
                    }

                    // Effort Scale Bar
                    if let effort = session.effortScore {
                        TriGlassCard {
                            VStack(alignment: .leading, spacing: 10) {
                                HStack {
                                    Label("Apple Fitness Effort", systemImage: "flame.fill")
                                        .font(.subheadline.bold())
                                        .foregroundStyle(TriTheme.coralOrange)
                                    Spacer()
                                    Text("\(effort) / 10")
                                        .font(.subheadline.bold().monospacedDigit())
                                }
                                HStack(spacing: 4) {
                                    ForEach(1...10, id: \.self) { level in
                                        RoundedRectangle(cornerRadius: 4)
                                            .fill(level <= effort ? TriTheme.coralOrange : Color.white.opacity(0.1))
                                            .frame(height: 10)
                                    }
                                }
                            }
                        }
                    }

                    // Source & Deduplication Metadata
                    TriGlassCard {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Label("Recorded Source", systemImage: "antenna.radiowaves.left.and.right")
                                    .font(.caption.bold())
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Text(session.source)
                                    .font(.caption.bold())
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 4)
                                    .background(Color.white.opacity(0.1), in: Capsule())
                            }
                            if session.source.contains("+") {
                                Text("Automatically deduplicated and merged overlapping workout entries so your weekly totals stay accurate.")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }

                    // Notes
                    if !session.notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        TriGlassCard {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("NOTES")
                                    .font(.caption2.bold())
                                    .tracking(1.1)
                                    .foregroundStyle(.secondary)
                                Text(session.notes)
                                    .font(.subheadline)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 16)
                .frame(maxWidth: .infinity)
            }
            .background(TriTheme.heroBackground)
            .preferredColorScheme(.dark)
            .navigationTitle("Activity Details")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .bold()
                }
            }
        }
    }

    private func detailTile(label: String, value: String, accent: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(.system(size: 10, weight: .bold))
                .tracking(0.6)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Text(value)
                .font(.system(size: 20, weight: .heavy, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(accent)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(TriTheme.cardSurface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(TriTheme.cardBorder, lineWidth: 1))
    }
}

