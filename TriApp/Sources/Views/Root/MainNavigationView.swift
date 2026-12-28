import SwiftUI
import TriCore

/// Adaptive multiplatform root navigation: TabView on iPhone, NavigationSplitView sidebar on Mac/iPad.
public struct MainNavigationView: View {
    @EnvironmentObject private var store: TriFlowStore
    @Environment(\.scenePhase) private var scenePhase

    public init() {}

    public var body: some View {
        ZStack(alignment: .top) {
            #if os(macOS)
            NavigationSplitView {
                List(TriFlowStore.AppSection.allCases, selection: Binding(
                    get: { Optional(store.selectedTab) },
                    set: { if let val = $0 { store.selectedTab = val } }
                )) { section in
                    Label(section.rawValue, systemImage: section.icon)
                        .tag(section)
                }
                .navigationTitle("TriFlow")
            } detail: {
                sectionView(store.selectedTab)
            }
            #else
            TabView(selection: $store.selectedTab) {
                ForEach(TriFlowStore.AppSection.allCases) { section in
                    NavigationStack {
                        sectionView(section)
                    }
                    .tabItem {
                        Label(section.rawValue, systemImage: section.icon)
                    }
                    .tag(section)
                }
            }
            #endif

            if let toast = store.globalToast {
                Text(toast)
                    .font(.subheadline.weight(.medium))
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(.ultraThinMaterial, in: Capsule())
                    .shadow(radius: 6)
                    .padding(.top, 12)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .preferredColorScheme(.dark)
        .sheet(item: $store.pendingSummaryRide) { ride in
            RideSummarySheet(ride: ride)
                .environmentObject(store)
                #if os(macOS)
                .frame(minWidth: 520, minHeight: 620)
                #endif
        }
        .sheet(isPresented: $store.showSpotifySheet) {
            SpotifyControllerSheet(spotify: store.spotifyService)
                #if os(macOS)
                .frame(minWidth: 460, minHeight: 620)
                #endif
        }
        .onOpenURL { url in
            store.handleIncomingURL(url)
        }
        .task {
            store.publishWidgetSnapshot()
            if store.cloudSync.isConfigured && store.cloudSync.autoSyncEnabled {
                await store.syncWithCloudMCP(forceLocalCalendar: false)
            }
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                store.publishWidgetSnapshot()
                if store.cloudSync.isConfigured && store.cloudSync.autoSyncEnabled {
                    Task { await store.syncWithCloudMCP(forceLocalCalendar: false) }
                }
            }
        }
    }

    @ViewBuilder
    private func sectionView(_ section: TriFlowStore.AppSection) -> some View {
        switch section {
        case .dashboard:
            TriathlonDashboardView()
        case .ride:
            RideCockpitView(engine: store.rideEngine, sensors: store.sensorManager)
                #if os(iOS)
                .navigationBarHidden(true)
                #endif
        case .settings:
            SettingsView(strava: store.stravaService)
        }
    }
}
