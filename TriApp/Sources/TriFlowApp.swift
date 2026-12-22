import SwiftUI
import SwiftData
import TriCore

@main
struct TriFlowApp: App {
    @StateObject private var store = TriFlowStore()

    private var sharedModelContainer: ModelContainer = {
        let schema = Schema([
            SavedRideEntity.self,
            SavedRouteEntity.self,
            SavedWorkoutEntity.self
        ])
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)
        do {
            return try ModelContainer(for: schema, configurations: [config])
        } catch {
            fatalError("Could not create SwiftData ModelContainer: \(error)")
        }
    }()

    var body: some Scene {
        WindowGroup {
            Group {
                if store.settings.hasCompletedOnboarding {
                    MainNavigationView()
                } else {
                    OnboardingFlowView()
                }
            }
            .environmentObject(store)
            .environment(\.locale, store.settings.language.locale)
            #if os(macOS)
            .frame(minWidth: 960, minHeight: 640)
            #endif
        }
        .modelContainer(sharedModelContainer)
    }
}
