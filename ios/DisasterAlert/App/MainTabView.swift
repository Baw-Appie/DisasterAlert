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
    var bookmarkStore: AlertBookmarkStore
    let alertRepository: AlertRepositoryProtocol
    let regionCatalogProvider: RegionCatalogProviding
    var feedCache: any AlertFeedCacheProtocol = FileAlertFeedCache()
    let deepLinkRouter: AlertDeepLinkRouter

    @State private var selectedTab: AppTab = .feed

    var body: some View {
        TabView(selection: $selectedTab) {
            AlertFeedView(
                settingsStore: settingsStore,
                pushNotificationManager: pushNotificationManager,
                bookmarkStore: bookmarkStore,
                alertRepository: alertRepository,
                regionCatalogProvider: regionCatalogProvider,
                feedCache: feedCache,
                deepLinkRouter: deepLinkRouter
            )
            .tabItem {
                Label("맞춤 알림", systemImage: "bell.badge")
            }
            .tag(AppTab.feed)

            NearbyAlertsView(
                alertRepository: alertRepository,
                subscribedRegions: settingsStore.rule.subscribedRegions,
                bookmarkStore: bookmarkStore,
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
                subscribedRegions: settingsStore.rule.subscribedRegions,
                bookmarkStore: bookmarkStore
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
        .onChange(of: deepLinkRouter.latestRequestID, initial: true) { _, requestID in
            // 푸시 알림을 탭하면 어느 탭에 있든 맞춤 알림 탭으로 전환한다. 상세 이동은 맞춤 알림 탭이 처리한다.
            guard requestID != nil else { return }
            selectedTab = .feed
        }
    }
}
