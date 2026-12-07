import SwiftUI

enum AppTab: Hashable {
    case feed
    case nearby
    case search
    case settings
}

struct MainTabView: View {
    @Bindable var settingsStore: SettingsStore
    var pushNotificationManager: PushNotificationManager
    let alertRepository: AlertRepositoryProtocol
    let regionCatalogProvider: RegionCatalogProviding
    var feedCache: any AlertFeedCacheProtocol = FileAlertFeedCache()

    @State private var selectedTab: AppTab = .feed

    var body: some View {
        TabView(selection: $selectedTab) {
            AlertFeedView(
                settingsStore: settingsStore,
                pushNotificationManager: pushNotificationManager,
                alertRepository: alertRepository,
                regionCatalogProvider: regionCatalogProvider,
                feedCache: feedCache
            )
            .tabItem {
                Label("맞춤 알림", systemImage: "bell.badge")
            }
            .tag(AppTab.feed)

            NearbyAlertsView(
                alertRepository: alertRepository,
                subscribedRegions: settingsStore.rule.subscribedRegions,
                onSwitchToSettingsTab: {
                    selectedTab = .settings
                }
            )
            .tabItem {
                Label("주변 알림", systemImage: "location.fill")
            }
            .tag(AppTab.nearby)

            AlertSearchView(
                alertRepository: alertRepository,
                regionCatalogProvider: regionCatalogProvider,
                subscribedRegions: settingsStore.rule.subscribedRegions
            )
            .tabItem {
                Label("통합 검색", systemImage: "magnifyingglass")
            }
            .tag(AppTab.search)

            NavigationStack {
                SettingsView(
                    settingsStore: settingsStore,
                    pushNotificationManager: pushNotificationManager,
                    regionCatalogProvider: regionCatalogProvider
                )
            }
            .tabItem {
                Label("설정", systemImage: "gearshape")
            }
            .tag(AppTab.settings)
        }
    }
}
