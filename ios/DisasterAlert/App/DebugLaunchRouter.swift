#if DEBUG
import SwiftUI

enum DebugLaunchRoute: String {
    case detail
    case settings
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
}

struct DebugLaunchRouteView: View {
    let route: DebugLaunchRoute
    let alertRepository: AlertRepositoryProtocol
    let regionCatalogProvider: RegionCatalogProviding

    var body: some View {
        switch route {
        case .detail:
            NavigationStack {
                if let sampleAlert = SampleAlertRepository.sampleAlerts.first {
                    AlertDetailView(alert: sampleAlert)
                }
            }

        case .settings:
            NavigationStack {
                SettingsView(
                    settingsStore: makeSampleSettingsStore(developerModeEnabled: false),
                    pushNotificationManager: makeSamplePushManager(),
                    regionCatalogProvider: regionCatalogProvider
                )
            }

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
                    neighborhoodName: "역삼동"
                ),
                SubscribedRegion(
                    code: "3611025000",
                    provinceName: "세종특별자치시",
                    districtName: "세종시",
                    neighborhoodName: "조치원읍"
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
}
#endif
