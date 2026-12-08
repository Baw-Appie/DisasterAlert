#if DEBUG
import SwiftUI

enum DebugLaunchRoute: String {
    case feed
    case bookmarks
    case bookmarksEmpty
    case detail
    case pushDetail
    case settings
    case subscribedRegions
    case aliasEditor
    case developerSettings
    case regionPicker
    case keywordFilter
    case search
    case nearby

    static var current: DebugLaunchRoute? {
        if let envValue = ProcessInfo.processInfo.environment["UI_TEST_ROUTE"],
           let route = DebugLaunchRoute(rawValue: envValue) {
            return route
        }
        for arg in ProcessInfo.processInfo.arguments {
            let prefix = "route="
            if arg.hasPrefix(prefix) {
                let rawRoute = String(arg.dropFirst(prefix.count))
                return DebugLaunchRoute(rawValue: rawRoute)
            }
        }
        return nil
    }

    static var selectedRegionCodeArgument: String? {
        for arg in ProcessInfo.processInfo.arguments {
            let prefix = "chip="
            if arg.hasPrefix(prefix) {
                let code = String(arg.dropFirst(prefix.count))
                return code.isEmpty ? nil : code
            }
        }
        return nil
    }
}

struct DebugLaunchRouteView: View {
    let route: DebugLaunchRoute
    let alertRepository: AlertRepositoryProtocol
    let regionCatalogProvider: RegionCatalogProviding
    @State private var debugDeepLinkRouter = AlertDeepLinkRouter()

    var body: some View {
        switch route {
        case .feed:
            AlertFeedView(
                settingsStore: makeSampleSettingsStore(developerModeEnabled: false),
                pushNotificationManager: makeSamplePushManager(),
                bookmarkStore: makeSampleBookmarkStore(seeded: true),
                alertRepository: SampleAlertRepository(),
                regionCatalogProvider: regionCatalogProvider,
                deepLinkRouter: debugDeepLinkRouter,
                initialSelectedRegionCode: DebugLaunchRoute.selectedRegionCodeArgument
            )

        case .bookmarks:
            AlertFeedView(
                settingsStore: makeSampleSettingsStore(developerModeEnabled: false),
                pushNotificationManager: makeSamplePushManager(),
                bookmarkStore: makeSampleBookmarkStore(seeded: true),
                alertRepository: SampleAlertRepository(),
                regionCatalogProvider: regionCatalogProvider,
                deepLinkRouter: debugDeepLinkRouter,
                initialSection: .bookmarks
            )

        case .bookmarksEmpty:
            AlertFeedView(
                settingsStore: makeSampleSettingsStore(developerModeEnabled: false),
                pushNotificationManager: makeSamplePushManager(),
                bookmarkStore: makeSampleBookmarkStore(seeded: false),
                alertRepository: SampleAlertRepository(),
                regionCatalogProvider: regionCatalogProvider,
                deepLinkRouter: debugDeepLinkRouter,
                initialSection: .bookmarks
            )

        case .detail:
            NavigationStack {
                let sampleStore = makeSampleSettingsStore()
                let sampleBookmarks = makeSampleBookmarkStore(seeded: true)
                let filterService = AlertFilterService()
                if let sampleAlert = SampleAlertRepository.sampleAlerts.first {
                    AlertDetailView(
                        alert: sampleAlert,
                        matchedRegions: filterService.matchedSubscribedRegions(
                            for: sampleAlert,
                            in: sampleStore.rule.subscribedRegions
                        ),
                        matchedKeywords: filterService.matchedIncludeKeywords(
                            for: sampleAlert,
                            in: sampleStore.rule.includeKeywords
                        ),
                        bookmarkStore: sampleBookmarks
                    )
                }
            }

        case .pushDetail:
            NavigationStack {
                PushAlertDetailView(
                    request: AlertDeepLinkRequest(payload: Self.samplePushPayload),
                    alertRepository: alertRepository,
                    regionCatalogProvider: regionCatalogProvider
                )
            }

        case .settings:
            NavigationStack {
                SettingsView(
                    settingsStore: makeSampleSettingsStore(developerModeEnabled: false),
                    pushNotificationManager: makeSamplePushManager(),
                    regionCatalogProvider: regionCatalogProvider
                )
            }

        case .subscribedRegions:
            NavigationStack {
                SubscribedRegionsView(
                    settingsStore: makeSampleSettingsStore(developerModeEnabled: false),
                    regionCatalogProvider: regionCatalogProvider
                )
            }

        case .aliasEditor:
            RegionAliasEditorSheet(
                region: SubscribedRegion(
                    code: "3611025000",
                    provinceName: "세종특별자치시",
                    districtName: "세종시",
                    neighborhoodName: "조치원읍",
                    alias: "부모님 댁"
                ),
                mode: .add,
                onConfirm: { _ in }
            )

        case .developerSettings:
            NavigationStack {
                DeveloperSettingsView(
                    settingsStore: makeSampleSettingsStore(developerModeEnabled: true),
                    pushNotificationManager: makeSamplePushManager(),
                    userDefaults: previewDefaults
                )
            }

        case .regionPicker:
            regionPickerDestination

        case .keywordFilter:
            NavigationStack {
                KeywordFilterSettingsView(settingsStore: makeSampleSettingsStore())
            }

        case .search:
            AlertSearchView(
                alertRepository: alertRepository,
                regionCatalogProvider: regionCatalogProvider
            )

        case .nearby:
            NearbyAlertsView(
                alertRepository: alertRepository,
                onSwitchToSettingsTab: {}
            )
        }
    }

    /// 서버에 없는 일련번호를 넣어 푸시 payload 폴백 화면(출처 안내 포함)을 확인한다.
    private static let samplePushPayload = PushAlertPayload(
        alertId: "20261204001",
        rawCategoryName: "호우",
        regionCodes: ["11500", "36110"],
        fcmMessageId: "debug-fcm-message",
        title: "[위급재난] 서울 강서구 극한 호우 대피 명령",
        body: "[강서구청] 오늘 14:10 강서구 일대 시간당 80mm 이상 극한 호우. " +
            "저지대·반지하 거주민은 즉시 인근 대피소로 대피 바랍니다.",
        receivedAt: Date()
    )

    private var previewDefaults: UserDefaults {
        UserDefaults(suiteName: "com.undefined.DisasterAlert.preview") ?? .standard
    }

    @ViewBuilder
    private var regionPickerDestination: some View {
        NavigationStack {
            if let catalog = try? regionCatalogProvider.loadCatalog(),
               let seoul = catalog.provinces.first(where: { $0.name == "서울특별시" }),
               let gangnam = seoul.districts.first(where: { $0.name == "강남구" }) {
                NeighborhoodSelectionView(
                    province: seoul,
                    district: gangnam,
                    settingsStore: makeSampleSettingsStore(),
                    onRegionSelected: {}
                )
            }
        }
    }

    @MainActor
    private func makeSampleSettingsStore(developerModeEnabled: Bool? = nil) -> SettingsStore {
        let repository = UserDefaultsSettingsRepository(userDefaults: previewDefaults)
        if let developerModeEnabled {
            repository.saveDeveloperModeEnabled(developerModeEnabled)
        }
        let sampleRule = AlertFilterRule(
            isAlertEnabled: true,
            subscribedRegions: [
                SubscribedRegion(
                    code: "1168010100",
                    provinceName: "서울특별시",
                    districtName: "강남구",
                    neighborhoodName: "역삼동",
                    alias: "우리 집"
                ),
                SubscribedRegion(
                    code: "3611025000",
                    provinceName: "세종특별자치시",
                    districtName: "세종시",
                    neighborhoodName: "조치원읍",
                    alias: "부모님 댁"
                )
            ],
            isEmergencyOverrideEnabled: true,
            keywordFilterMode: .includeAndExclude,
            includeKeywords: [IncludeKeyword(value: "화재"), IncludeKeyword(value: "지진")],
            excludeKeywords: [ExcludeKeyword(value: "훈련"), ExcludeKeyword(value: "교통통제")]
        )
        repository.saveRule(sampleRule)
        return SettingsStore(repository: repository)
    }

    @MainActor
    private func makeSamplePushManager() -> PushNotificationManager {
        let previewDefaults = UserDefaults(suiteName: "com.undefined.DisasterAlert.preview") ?? .standard
        return PushNotificationManager(
            tokenStore: UserDefaultsDeviceTokenStore(userDefaults: previewDefaults)
        )
    }

    @MainActor
    private func makeSampleBookmarkStore(seeded: Bool) -> AlertBookmarkStore {
        guard seeded else {
            return AlertBookmarkStore(repository: InMemoryAlertBookmarkRepository())
        }
        let sampleAlerts = SampleAlertRepository.sampleAlerts
        var entries: [BookmarkedAlert] = []
        if let first = sampleAlerts.first {
            entries.append(
                BookmarkedAlert(
                    alert: first,
                    bookmarkedAt: Date(timeIntervalSince1970: 1_796_400_000)
                )
            )
        }
        if let parentsAlert = sampleAlerts.first(where: { $0.id == "MD101-2026-112403" }) {
            entries.append(
                BookmarkedAlert(
                    alert: parentsAlert,
                    bookmarkedAt: Date(timeIntervalSince1970: 1_796_399_000)
                )
            )
        }
        return AlertBookmarkStore(
            repository: InMemoryAlertBookmarkRepository(initialBookmarks: entries)
        )
    }
}
#endif
