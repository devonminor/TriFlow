import SwiftUI
import SwiftData
import Charts
import MapKit
import TriCore

/// Celebratory post-ride summary screen featuring:
/// - Animated completion badge & celebratory burst particles
/// - GPS Route Map preview when ride samples include coordinates
/// - Interactive Swift Charts: Power/HR/Cadence/Elevation timeline, Power Zone Distribution (Z1–Z6),
///   Heart Rate Zone Distribution (Z1–Z5), and Polar H10 Chest Strap vs Apple Watch Optical HR comparison
/// - Tactile Apple Fitness Exertion Level (1–10) picker synced via iOS 18 `workoutEffortScore`
/// - One-tap Apple Health/Fitness sync and Strava FIT upload
public struct RideSummarySheet: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: TriFlowStore

    @State private var ride: RideRecord
    @State private var isSyncingHealth = false
    @State private var isSyncingStrava = false
    @State private var statusBanner: String?

    // Celebration animation states
    @State private var showCelebration = false
    @State private var pulseRing = false
    @State private var animateCharts = false

    // Chart metric selector
    @State private var selectedChartTab: SummaryChartTab = .powerAndHR

    public init(ride: RideRecord) {
        self._ride = State(initialValue: ride)
    }

    private enum SummaryChartTab: String, CaseIterable, Identifiable {
        case powerAndHR = "Power"
        case zones = "Pwr Z"
        case hrZones = "HR Z"
        case hrCompare = "HR Diff"
        case elevation = "Elev"

        var id: String { rawValue }
    }

    private var units: UnitSystem { store.settings.unitSystem }

    /// Downsample long rides to <= 180 points for silky-smooth Swift Charts rendering while preserving the final sample.
    private var chartSamples: [RideSample] {
        let raw = ride.samples
        guard raw.count > 180 else { return raw }
        let strideStep = max(1, raw.count / 180)
        var out = stride(from: 0, to: raw.count, by: strideStep).map { raw[$0] }
        if let last = raw.last, out.last?.elapsedSeconds != last.elapsedSeconds {
            out.append(last)
        }
        return out
    }

    private var chartTimeDomainMinutes: ClosedRange<Double> {
        let minMin = (chartSamples.first?.elapsedSeconds ?? 0) / 60.0
        let maxMin = max(minMin + 0.05, (chartSamples.last?.elapsedSeconds ?? 60.0) / 60.0)
        return minMin...maxMin
    }

    private var chartDistanceDomain: ClosedRange<Double> {
        let minD = units.formatDistance(meters: chartSamples.first?.distanceMeters ?? 0)
        let maxD = max(minD + 0.05, units.formatDistance(meters: chartSamples.last?.distanceMeters ?? 100))
        return minD...maxD
    }

    private struct ZoneBucket: Identifiable {
        let zone: PowerZone
        let seconds: Int
        let fraction: Double
        var id: Int { zone.rawValue }
    }

    private var powerZoneBuckets: [ZoneBucket] {
        let total = max(1, ride.samples.count)
        let ftp = max(50, store.settings.ftpWatts)
        var counts: [PowerZone: Int] = [:]
        for z in PowerZone.allCases { counts[z] = 0 }
        for s in ride.samples {
            let z = PowerZone.zone(forWatts: s.powerWatts, ftp: ftp)
            counts[z, default: 0] += 1
        }
        return PowerZone.allCases.map { z in
            let secs = counts[z] ?? 0
            return ZoneBucket(zone: z, seconds: secs, fraction: Double(secs) / Double(total))
        }
    }

    private var hrZoneBuckets: [HeartRateZoneBucket] {
        let samples: [(TimeInterval, Double)] = ride.samples.compactMap { s in
            guard let bpm = s.chestHeartRateBPM ?? s.watchHeartRateBPM, bpm > 30 else { return nil }
            return (s.elapsedSeconds, Double(bpm))
        }
        return HeartRateZoneBucket.compute(from: samples, maxHR: store.settings.maxHeartRate)
    }

    private var rideRouteCoordinates: [CLLocationCoordinate2D] {
        let raw: [CLLocationCoordinate2D] = ride.samples.compactMap { s in
            guard let lat = s.latitude, let lon = s.longitude,
                  abs(lat) > 0.0001 || abs(lon) > 0.0001 else { return nil }
            return CLLocationCoordinate2D(latitude: lat, longitude: lon)
        }
        guard raw.count > 220 else { return raw }
        let step = max(1, raw.count / 220)
        var out = stride(from: 0, to: raw.count, by: step).map { raw[$0] }
        if let last = raw.last { out.append(last) }
        return out
    }

    private var rideMapRegion: MKCoordinateRegion? {
        let coords = rideRouteCoordinates
        guard coords.count >= 2 else { return nil }
        let lats = coords.map(\.latitude)
        let lons = coords.map(\.longitude)
        guard let minLat = lats.min(), let maxLat = lats.max(),
              let minLon = lons.min(), let maxLon = lons.max() else { return nil }
        return MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: (minLat + maxLat) / 2.0, longitude: (minLon + maxLon) / 2.0),
            span: MKCoordinateSpan(
                latitudeDelta: max(0.004, (maxLat - minLat) * 1.45),
                longitudeDelta: max(0.004, (maxLon - minLon) * 1.45)
            )
        )
    }

    private var hasDualHeartRate: Bool {
        ride.samples.contains { $0.chestHeartRateBPM != nil && $0.watchHeartRateBPM != nil }
    }

    public var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 20) {
                    celebrationHeroBanner
                    headlineMetricsGrid
                    if let region = rideMapRegion {
                        rideRouteMapCard(region: region)
                    }
                    if !ride.samples.isEmpty {
                        interactiveGraphsCard
                    }
                    effortScoreCard
                    detailsAndNotesCard
                    syncDestinationsCard
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
                .frame(maxWidth: .infinity)
            }
            .background(TriTheme.heroBackground)
            .scrollDismissesKeyboard(.interactively)
            .preferredColorScheme(.dark)
            .navigationTitle("Ride Complete")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Discard", role: .destructive) {
                        store.pendingSummaryRide = nil
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save & Done") {
                        Task {
                            await saveAndSync(
                                syncHealth: store.settings.autoSyncHealthKit && !ride.syncedToHealthKit,
                                syncStrava: store.settings.autoSyncStrava && !ride.syncedToStrava && store.stravaService.isConnected
                            )
                            store.pendingSummaryRide = nil
                            dismiss()
                        }
                    }
                    .bold()
                }
            }
            .onAppear {
                withAnimation(.spring(response: 0.65, dampingFraction: 0.68)) {
                    showCelebration = true
                }
                withAnimation(.easeOut(duration: 1.4).repeatForever(autoreverses: true)) {
                    pulseRing = true
                }
                withAnimation(.easeOut(duration: 0.9).delay(0.18)) {
                    animateCharts = true
                }
            }
        }
    }

    // MARK: - Celebratory Animated Banner

    private var celebrationHeroBanner: some View {
        ZStack {
            CelebrationParticlesView(triggered: showCelebration)
                .frame(height: 120)
                .allowsHitTesting(false)

            VStack(spacing: 8) {
                ZStack {
                    Circle()
                        .stroke(TriTheme.brandGradient, lineWidth: 2)
                        .frame(width: 74, height: 74)
                        .scaleEffect(pulseRing ? 1.18 : 0.95)
                        .opacity(pulseRing ? 0.15 : 0.65)

                    Circle()
                        .fill(TriTheme.brandGradient)
                        .frame(width: 58, height: 58)
                        .shadow(color: TriTheme.electricCyan.opacity(0.45), radius: 14)

                    Image(systemName: "checkmark")
                        .font(.system(size: 26, weight: .black))
                        .foregroundStyle(.white)
                }
                .scaleEffect(showCelebration ? 1.0 : 0.35)
                .opacity(showCelebration ? 1.0 : 0.0)

                Text("Great Ride\(store.settings.greetingName.isEmpty ? "!" : ", \(store.settings.greetingName)!")")
                    .font(.system(size: 24, weight: .heavy, design: .rounded))
                    .multilineTextAlignment(.center)
                    .offset(y: showCelebration ? 0 : 10)
                    .opacity(showCelebration ? 1 : 0)

                Text("\(ride.title) • \(formatDuration(ride.stats.durationSeconds))")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
            }
            .padding(.vertical, 4)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Spacious 2-Column Headline Metrics Grid

    private var headlineMetricsGrid: some View {
        let cols = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]
        return LazyVGrid(columns: cols, spacing: 12) {
            kpiTile(
                title: "AVG / NP POWER",
                value: "\(ride.stats.averagePowerWatts) / \(ride.stats.normalizedPowerWatts)",
                unit: "W",
                accent: TriTheme.electricCyan
            )
            kpiTile(
                title: "DISTANCE",
                value: String(format: "%.2f", units.formatDistance(meters: ride.stats.distanceMeters)),
                unit: units.distanceSymbol,
                accent: TriTheme.runEmerald
            )
            kpiTile(
                title: "HEART RATE",
                value: ride.stats.averageChestHeartRateBPM.map(String.init)
                    ?? ride.stats.averageWatchHeartRateBPM.map(String.init)
                    ?? "--",
                unit: "avg bpm",
                accent: TriTheme.healthPink
            )
            kpiTile(
                title: "TRAINING LOAD",
                value: String(format: "%.0f", ride.stats.trainingStressScore),
                unit: "TSS",
                accent: TriTheme.coralOrange
            )
            kpiTile(
                title: "ELEVATION GAIN",
                value: String(format: "+%.0f", units.formatElevation(meters: ride.stats.elevationGainMeters)),
                unit: units.elevationSymbol,
                accent: .orange
            )
            kpiTile(
                title: "CALORIES / WORK",
                value: String(format: "%.0f", ride.stats.workKilojoules),
                unit: "kcal",
                accent: .yellow
            )
        }
        .offset(y: showCelebration ? 0 : 14)
        .opacity(showCelebration ? 1 : 0)
    }

    private func kpiTile(title: String, value: String, unit: String, accent: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 10, weight: .bold))
                .tracking(0.6)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value)
                    .font(.system(size: 21, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(accent)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Text(unit)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(TriTheme.cardSurface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(TriTheme.cardBorder, lineWidth: 1))
    }

    // MARK: - Route Map Preview

    private func rideRouteMapCard(region: MKCoordinateRegion) -> some View {
        let coords = rideRouteCoordinates
        return TriGlassCard(accent: TriTheme.electricCyan) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("Route Map", systemImage: "map.fill")
                        .font(.subheadline.bold())
                        .foregroundStyle(TriTheme.electricCyan)
                    Spacer()
                    Text(ride.routeName ?? "Recorded Route")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Map(initialPosition: .region(region), interactionModes: [.pan, .zoom]) {
                    MapPolyline(coordinates: coords)
                        .stroke(TriTheme.electricCyan, lineWidth: 4)
                    if let start = coords.first {
                        Annotation("Start", coordinate: start) {
                            Circle()
                                .fill(TriTheme.runEmerald)
                                .frame(width: 11, height: 11)
                                .overlay(Circle().stroke(.white, lineWidth: 2))
                        }
                    }
                    if let finish = coords.last {
                        Annotation("Finish", coordinate: finish) {
                            Circle()
                                .fill(TriTheme.coralOrange)
                                .frame(width: 11, height: 11)
                                .overlay(Circle().stroke(.white, lineWidth: 2))
                        }
                    }
                }
                .mapStyle(.standard(elevation: .realistic, pointsOfInterest: .excludingAll))
                .frame(height: 175)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
        }
    }

    // MARK: - Interactive Post-Ride Graphs

    private var interactiveGraphsCard: some View {
        TriGlassCard(accent: TriTheme.electricCyan) {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Label("Ride Telemetry", systemImage: "chart.xyaxis.line")
                        .font(.headline)
                    Spacer()
                    Text(String(format: "IF %.2f", ride.stats.intensityFactor))
                        .font(.caption.bold())
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(TriTheme.electricCyan.opacity(0.2), in: Capsule())
                        .foregroundStyle(TriTheme.electricCyan)
                }

                Picker("Graph", selection: $selectedChartTab) {
                    ForEach(SummaryChartTab.allCases) { tab in
                        Text(tab.rawValue).tag(tab)
                    }
                }
                .pickerStyle(.segmented)

                Group {
                    switch selectedChartTab {
                    case .powerAndHR:
                        powerAndHRChart
                    case .zones:
                        powerZonesChart
                    case .hrZones:
                        hrZonesChart
                    case .hrCompare:
                        chestVsWatchHRChart
                    case .elevation:
                        elevationChart
                    }
                }
                .frame(height: 215)
                .opacity(animateCharts ? 1 : 0.15)
            }
        }
    }

    private var hrZonesChart: some View {
        let hasHR = hrZoneBuckets.contains { $0.seconds > 0 }
        let maxPct = (hrZoneBuckets.map { $0.fraction * 100.0 }.max() ?? 100.0)
        let xCeiling = min(100.0, max(25.0, maxPct * 1.32))
        return Group {
            if hasHR {
                Chart(hrZoneBuckets) { bucket in
                    BarMark(
                        x: .value("Pct", animateCharts ? bucket.fraction * 100.0 : 0),
                        y: .value("Zone", bucket.zone.shortCode)
                    )
                    .foregroundStyle(hrZoneColor(bucket.zone))
                    .cornerRadius(6)
                    .annotation(position: .trailing) {
                        Text("\(Int((bucket.fraction * 100).rounded()))% (\(formatShort(Int(bucket.seconds.rounded()))))")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
                .chartXScale(domain: 0...xCeiling)
                .chartXAxis(.hidden)
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "heart.slash")
                        .font(.title2)
                        .foregroundStyle(.secondary)
                    Text("Pair your Polar H10 or Apple Watch to see Heart Rate Zone distribution (Z1–Z5).")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private func hrZoneColor(_ zone: HeartRateZone) -> Color {
        switch zone {
        case .z1Recovery: return .gray
        case .z2Aerobic: return .blue
        case .z3Tempo: return TriTheme.runEmerald
        case .z4Threshold: return .orange
        case .z5Max: return TriTheme.healthPink
        }
    }

    private var powerAndHRChart: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                legendDot(color: TriTheme.electricCyan, label: "Power")
                legendDot(color: .white.opacity(0.45), label: "Target")
                legendDot(color: TriTheme.healthPink, label: "HR")
            }
            .font(.caption2)

            Chart(chartSamples, id: \.elapsedSeconds) { sample in
                AreaMark(
                    x: .value("Min", sample.elapsedSeconds / 60.0),
                    y: .value("Watts", animateCharts ? sample.powerWatts : 0)
                )
                .foregroundStyle(LinearGradient(colors: [TriTheme.electricCyan.opacity(0.40), .clear], startPoint: .top, endPoint: .bottom))

                LineMark(
                    x: .value("Min", sample.elapsedSeconds / 60.0),
                    y: .value("Watts", animateCharts ? sample.powerWatts : 0),
                    series: .value("Metric", "Power")
                )
                .foregroundStyle(TriTheme.electricCyan)
                .lineStyle(StrokeStyle(lineWidth: 2))

                if let target = sample.targetPowerWatts {
                    LineMark(
                        x: .value("Min", sample.elapsedSeconds / 60.0),
                        y: .value("Target", target),
                        series: .value("Metric", "Target")
                    )
                    .foregroundStyle(.white.opacity(0.55))
                    .lineStyle(StrokeStyle(lineWidth: 1.3, dash: [4, 4]))
                }

                if let hr = sample.chestHeartRateBPM ?? sample.watchHeartRateBPM {
                    LineMark(
                        x: .value("Min", sample.elapsedSeconds / 60.0),
                        y: .value("HR", hr),
                        series: .value("Metric", "HR")
                    )
                    .foregroundStyle(TriTheme.healthPink)
                    .lineStyle(StrokeStyle(lineWidth: 1.8))
                }
            }
            .chartXScale(domain: chartTimeDomainMinutes)
            .chartXAxisLabel("Minutes")
        }
    }

    private var powerZonesChart: some View {
        let maxPct = (powerZoneBuckets.map { $0.fraction * 100.0 }.max() ?? 100.0)
        let xCeiling = min(100.0, max(25.0, maxPct * 1.32))
        return Chart(powerZoneBuckets) { bucket in
            BarMark(
                x: .value("Pct", animateCharts ? bucket.fraction * 100.0 : 0),
                y: .value("Zone", bucket.zone.shortCode)
            )
            .foregroundStyle(zoneColor(bucket.zone))
            .cornerRadius(6)
            .annotation(position: .trailing) {
                Text("\(Int((bucket.fraction * 100).rounded()))% (\(formatShort(bucket.seconds)))")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
        .chartXScale(domain: 0...xCeiling)
        .chartXAxis(.hidden)
    }

    private var chestVsWatchHRChart: some View {
        VStack(alignment: .leading, spacing: 6) {
            if hasDualHeartRate {
                HStack(spacing: 10) {
                    legendDot(color: .red, label: "H10 (\(ride.stats.averageChestHeartRateBPM ?? 0))")
                    legendDot(color: .pink, label: "Watch (\(ride.stats.averageWatchHeartRateBPM ?? 0))")
                    Spacer()
                    if let diff = ride.stats.meanWatchVsChestHRDifference {
                        Text(String(format: "±%.1f bpm", diff))
                            .font(.caption2.bold())
                            .foregroundStyle(diff <= 3.0 ? TriTheme.runEmerald : .orange)
                    }
                }
                .font(.caption2)

                Chart(chartSamples, id: \.elapsedSeconds) { sample in
                    if let chest = sample.chestHeartRateBPM {
                        LineMark(
                            x: .value("Min", sample.elapsedSeconds / 60.0),
                            y: .value("Chest", chest),
                            series: .value("Source", "Polar H10")
                        )
                        .foregroundStyle(.red)
                        .lineStyle(StrokeStyle(lineWidth: 2.2))
                    }
                    if let watch = sample.watchHeartRateBPM {
                        LineMark(
                            x: .value("Min", sample.elapsedSeconds / 60.0),
                            y: .value("Watch", watch),
                            series: .value("Source", "Apple Watch")
                        )
                        .foregroundStyle(.pink)
                        .lineStyle(StrokeStyle(lineWidth: 1.8, dash: [4, 3]))
                    }
                }
                .chartXScale(domain: chartTimeDomainMinutes)
                .chartXAxisLabel("Minutes")
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "applewatch.radiowaves.left.and.right")
                        .font(.title2)
                        .foregroundStyle(.secondary)
                    Text("Wear Apple Watch + Polar H10 together to compare Chest vs. Wrist accuracy here.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private var elevationChart: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                legendDot(color: TriTheme.coralOrange, label: "Elevation (\(units.elevationSymbol))")
                Spacer()
                Text(String(format: "Gain +%.0f %@", units.formatElevation(meters: ride.stats.elevationGainMeters), units.elevationSymbol))
                    .font(.caption2.bold())
                    .foregroundStyle(TriTheme.coralOrange)
            }
            .font(.caption2)

            Chart(chartSamples, id: \.elapsedSeconds) { sample in
                AreaMark(
                    x: .value("Dist", units.formatDistance(meters: sample.distanceMeters)),
                    y: .value("Elev", units.formatElevation(meters: sample.altitudeMeters))
                )
                .foregroundStyle(LinearGradient(colors: [TriTheme.coralOrange.opacity(0.45), .clear], startPoint: .top, endPoint: .bottom))

                LineMark(
                    x: .value("Dist", units.formatDistance(meters: sample.distanceMeters)),
                    y: .value("Elev", units.formatElevation(meters: sample.altitudeMeters))
                )
                .foregroundStyle(TriTheme.coralOrange)
                .lineStyle(StrokeStyle(lineWidth: 2))
            }
            .chartXScale(domain: chartDistanceDomain)
            .chartXAxisLabel(units.distanceSymbol)
        }
    }

    private func legendDot(color: Color, label: String) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(label).foregroundStyle(.secondary)
        }
    }

    // MARK: - Apple Fitness Exertion Level (1–10) Slider with Exhaustion Faces

    private var effortScoreCard: some View {
        let color = effortColor(ride.effortScore)
        return TriGlassCard(accent: color) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    Text(effortEmoji(ride.effortScore))
                        .font(.system(size: 38))
                        .id(ride.effortScore)
                        .transition(.scale.combined(with: .opacity))
                        .animation(.spring(response: 0.25, dampingFraction: 0.7), value: ride.effortScore)

                    VStack(alignment: .leading, spacing: 2) {
                        Label("Exertion Level", systemImage: "flame.fill")
                            .font(.headline)
                            .foregroundStyle(color)
                        Text("\(ride.effortScore)/10 • \(effortDescriptor(ride.effortScore))")
                            .font(.subheadline.bold())
                            .foregroundStyle(.white)
                    }

                    Spacer()
                }

                VStack(spacing: 6) {
                    Slider(
                        value: Binding<Double>(
                            get: { Double(ride.effortScore) },
                            set: { newVal in
                                let rounded = max(1, min(10, Int(newVal.rounded())))
                                if rounded != ride.effortScore {
                                    withAnimation(.spring(response: 0.22)) {
                                        ride.effortScore = rounded
                                    }
                                }
                            }
                        ),
                        in: 1...10,
                        step: 1
                    )
                    .tint(color)

                    HStack {
                        Text("😌 1 Easy")
                        Spacer()
                        Text("😤 5 Moderate")
                        Spacer()
                        Text("🫠 10 All Out")
                    }
                    .font(.caption2.bold())
                    .foregroundStyle(.secondary)
                }

                Text("Estimated from IF \(String(format: "%.2f", ride.stats.intensityFactor)). Syncs directly to Apple Fitness.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func effortEmoji(_ score: Int) -> String {
        switch score {
        case 1: return "😌"
        case 2: return "🙂"
        case 3: return "😊"
        case 4: return "😅"
        case 5: return "😤"
        case 6: return "😓"
        case 7: return "😰"
        case 8: return "🥵"
        case 9: return "😵‍💫"
        default: return "🫠"
        }
    }

    // MARK: - Title & Notes

    private var detailsAndNotesCard: some View {
        TriGlassCard {
            VStack(alignment: .leading, spacing: 12) {
                Text("RIDE DETAILS")
                    .font(.caption2.bold())
                    .tracking(1.1)
                    .foregroundStyle(.secondary)
                TextField("Ride Title", text: $ride.title)
                    .textFieldStyle(.roundedBorder)
                TextField("How did your legs & pacing feel?", text: $ride.notes, axis: .vertical)
                    .lineLimit(2...4)
                    .textFieldStyle(.roundedBorder)
            }
        }
    }

    // MARK: - Sync Actions

    private var syncDestinationsCard: some View {
        TriGlassCard {
            VStack(spacing: 10) {
                Button {
                    Task { await saveAndSync(syncHealth: true, syncStrava: false) }
                } label: {
                    HStack {
                        Image(systemName: ride.syncedToHealthKit ? "checkmark.circle.fill" : "heart.text.square.fill")
                        Text(ride.syncedToHealthKit ? "Synced to Apple Health & Fitness" : "Sync to Apple Health (Effort \(ride.effortScore)/10)")
                        Spacer()
                        if isSyncingHealth { ProgressView().tint(.white) }
                    }
                    .font(.subheadline.bold())
                    .padding(12)
                    .frame(maxWidth: .infinity)
                    .background(ride.syncedToHealthKit ? TriTheme.runEmerald.opacity(0.22) : TriTheme.healthPink, in: RoundedRectangle(cornerRadius: 12))
                    .foregroundStyle(ride.syncedToHealthKit ? TriTheme.runEmerald : .white)
                }
                .buttonStyle(.plain)
                .disabled(isSyncingHealth || ride.syncedToHealthKit)

                Button {
                    Task { await saveAndSync(syncHealth: false, syncStrava: true) }
                } label: {
                    HStack {
                        Image(systemName: ride.syncedToStrava ? "checkmark.circle.fill" : "arrow.up.forward.circle.fill")
                        Text(ride.syncedToStrava ? "Uploaded FIT to Strava" : "Upload FIT to Strava")
                        Spacer()
                        if isSyncingStrava { ProgressView().tint(.white) }
                    }
                    .font(.subheadline.bold())
                    .padding(12)
                    .frame(maxWidth: .infinity)
                    .background(ride.syncedToStrava ? TriTheme.runEmerald.opacity(0.22) : TriTheme.coralOrange, in: RoundedRectangle(cornerRadius: 12))
                    .foregroundStyle(ride.syncedToStrava ? TriTheme.runEmerald : .white)
                }
                .buttonStyle(.plain)
                .disabled(isSyncingStrava || ride.syncedToStrava)

                if let statusBanner {
                    Text(statusBanner)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    // MARK: - Persistence & Sync

    private func saveAndSync(syncHealth: Bool, syncStrava: Bool) async {
        if syncHealth {
            isSyncingHealth = true
            do {
                let uuid = try await store.healthKitService.syncRide(ride)
                ride.syncedToHealthKit = true
                ride.healthKitWorkoutUUID = uuid
                statusBanner = "Saved to Apple Health & Fitness with Effort \(ride.effortScore)/10."
            } catch {
                statusBanner = error.localizedDescription
            }
            isSyncingHealth = false
        }

        if syncStrava {
            isSyncingStrava = true
            do {
                let aid = try await store.stravaService.uploadRide(ride)
                ride.syncedToStrava = true
                ride.stravaActivityID = aid
                statusBanner = store.stravaService.lastStatusMessage ?? "Uploaded FIT ride to Strava!"
            } catch {
                statusBanner = error.localizedDescription
            }
            isSyncingStrava = false
        }

        let entity = SavedRideEntity(record: ride)
        modelContext.insert(entity)
        try? modelContext.save()
    }

    private func zoneColor(_ zone: PowerZone) -> Color {
        switch zone {
        case .recovery: return .gray
        case .endurance: return .blue
        case .tempo: return .green
        case .threshold: return .yellow
        case .vo2Max: return .orange
        case .anaerobic: return .pink
        }
    }

    private func effortDescriptor(_ score: Int) -> String {
        switch score {
        case 1...3: return "Easy"
        case 4...6: return "Moderate"
        case 7...8: return "Hard"
        default: return "All Out"
        }
    }

    private func effortColor(_ score: Int) -> Color {
        switch score {
        case 1...3: return TriTheme.runEmerald
        case 4...6: return TriTheme.electricCyan
        case 7...8: return TriTheme.coralOrange
        default: return TriTheme.healthPink
        }
    }

    private func formatDuration(_ sec: TimeInterval) -> String {
        let s = Int(sec)
        return String(format: "%d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60)
    }

    private func formatShort(_ sec: Int) -> String {
        let m = sec / 60
        let s = sec % 60
        return m > 0 ? "\(m)m\(s)s" : "\(s)s"
    }
}

/// Lightweight radial celebration burst animation when completing a ride.
private struct CelebrationParticlesView: View {
    let triggered: Bool

    private let colors: [Color] = [
        TriTheme.electricCyan,
        TriTheme.coralOrange,
        TriTheme.runEmerald,
        TriTheme.swimBlue,
        .yellow,
        TriTheme.healthPink
    ]

    var body: some View {
        ZStack {
            ForEach(0..<18, id: \.self) { idx in
                let angle = Double(idx) / 18.0 * 2.0 * .pi
                let radius: CGFloat = triggered ? CGFloat(68 + (idx % 3) * 24) : 4
                let size: CGFloat = CGFloat(5 + (idx % 3) * 3)

                Circle()
                    .fill(colors[idx % colors.count])
                    .frame(width: size, height: size)
                    .offset(
                        x: cos(angle) * radius,
                        y: sin(angle) * radius * 0.65
                    )
                    .opacity(triggered ? 0.0 : 0.95)
                    .scaleEffect(triggered ? 0.4 : 1.1)
                    .animation(
                        .easeOut(duration: 1.15).delay(Double(idx % 4) * 0.04),
                        value: triggered
                    )
            }
        }
    }
}
