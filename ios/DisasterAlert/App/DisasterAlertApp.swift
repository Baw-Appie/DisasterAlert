import SwiftUI

@main
struct DisasterAlertApp: App {
    @State private var settingsStore = SettingsStore(
        repository: UserDefaultsSettingsRepository()
    )
    private let alertRepository: AlertRepositoryProtocol
    private let regionCatalogRepository = RegionCatalogRepository()

    init() {
        let useSampleMode = ProcessInfo.processInfo.environment["USE_SAMPLE_ALERTS"] == "1"
        if useSampleMode {
            self.alertRepository = SampleAlertRepository()
        } else {
            self.alertRepository = RemoteAlertRepository()
        }
    }

    var body: some Scene {
        WindowGroup {
            rootContent
        }
    }

    @ViewBuilder
    private var rootContent: some View {
        #if DEBUG
        if let debugRoute = DebugLaunchRoute.current {
            DebugLaunchRouteView(
                route: debugRoute,
                alertRepository: alertRepository,
                regionCatalogProvider: regionCatalogRepository
            )
        } else {
            defaultRootView
        }
        #else
        defaultRootView
        #endif
    }

    private var defaultRootView: some View {
        MainTabView(
            settingsStore: settingsStore,
            alertRepository: alertRepository,
            regionCatalogProvider: regionCatalogRepository
        )
    }
}
