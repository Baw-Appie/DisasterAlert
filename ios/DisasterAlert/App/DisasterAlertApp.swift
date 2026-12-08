import SwiftUI

@main
struct DisasterAlertApp: App {
    @UIApplicationDelegateAdaptor(PushNotificationAppDelegate.self) private var appDelegate
    @Environment(\.scenePhase) private var scenePhase
    @State private var settingsStore: SettingsStore
    @State private var pushNotificationManager: PushNotificationManager
    @State private var bookmarkStore: AlertBookmarkStore
    @State private var hasCompletedInitialPushSetup = false

    private let alertRepository: AlertRepositoryProtocol
    private let feedCache: any AlertFeedCacheProtocol
    private let regionCatalogRepository = RegionCatalogRepository()
    private let shouldAutoSyncPushOnLaunch: Bool

    init() {
        let environment = ProcessInfo.processInfo.environment
        let useSampleMode = environment["USE_SAMPLE_ALERTS"] == "1"
        let isRunningUnitTests = environment["XCTestConfigurationFilePath"] != nil

        let initialSettingsStore = SettingsStore(
            repository: UserDefaultsSettingsRepository()
        )
        let initialPushManager = PushNotificationManager()
        initialSettingsStore.onRuleChanged = { [weak initialPushManager] updatedRule in
            initialPushManager?.scheduleRuleSync(updatedRule)
        }
        let bookmarkRepository = FileAlertBookmarkRepository(
            fileName: useSampleMode ? "bookmarked-alerts-sample-v1.json" : "bookmarked-alerts-v1.json"
        )
        self._settingsStore = State(initialValue: initialSettingsStore)
        self._pushNotificationManager = State(initialValue: initialPushManager)
        self._bookmarkStore = State(initialValue: AlertBookmarkStore(repository: bookmarkRepository))
        self.shouldAutoSyncPushOnLaunch = !useSampleMode && !isRunningUnitTests

        let resolvedFeedCache = FileAlertFeedCache(
            fileName: useSampleMode ? "recent-feed-sample-v1.json" : "recent-feed-v1.json"
        )
        self.feedCache = resolvedFeedCache
        if useSampleMode {
            self.alertRepository = SampleAlertRepository()
        } else {
            self.alertRepository = RemoteAlertRepository(feedCache: resolvedFeedCache)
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
            pushNotificationManager: pushNotificationManager,
            bookmarkStore: bookmarkStore,
            alertRepository: alertRepository,
            regionCatalogProvider: regionCatalogRepository,
            feedCache: feedCache,
            deepLinkRouter: appDelegate.deepLinkRouter
        )
        .task {
            appDelegate.attach(manager: pushNotificationManager)
            guard shouldAutoSyncPushOnLaunch else {
                return
            }
            await pushNotificationManager.prepareOnLaunchOrForeground(
                rule: settingsStore.rule,
                requestPermissionIfNotDetermined: true
            )
            hasCompletedInitialPushSetup = true
        }
        .onChange(of: scenePhase) { _, newPhase in
            guard newPhase == .active,
                  hasCompletedInitialPushSetup,
                  shouldAutoSyncPushOnLaunch else {
                return
            }
            Task {
                await pushNotificationManager.prepareOnLaunchOrForeground(
                    rule: settingsStore.rule,
                    requestPermissionIfNotDetermined: false
                )
            }
        }
    }
}
