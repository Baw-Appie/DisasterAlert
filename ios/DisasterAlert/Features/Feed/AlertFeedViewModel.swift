import Foundation
import Observation

@Observable
@MainActor
final class AlertFeedViewModel {
    var isLocationPermissionDenied = false
    var selectedRegionCode: String?
    private(set) var offlineStatus: OfflineFeedStatus?
    private(set) var lastSyncedAt: Date?

    let pagination: AlertPaginationController
    private let alertRepository: AlertRepositoryProtocol
    private let feedCache: any AlertFeedCacheProtocol
    private let filterService: AlertFilterService
    private let nowProvider: @Sendable () -> Date

    init(
        alertRepository: AlertRepositoryProtocol,
        feedCache: any AlertFeedCacheProtocol = InMemoryAlertFeedCache(),
        filterService: AlertFilterService = AlertFilterService(),
        pageSize: Int = AlertPageSize.feed,
        nowProvider: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.alertRepository = alertRepository
        self.feedCache = feedCache
        self.filterService = filterService
        self.pagination = AlertPaginationController(pageSize: pageSize)
        self.nowProvider = nowProvider
    }

    var allAlerts: [DisasterAlert] {
        pagination.alerts
    }

    var isLoading: Bool {
        pagination.isLoadingFirstPage
    }

    var errorMessage: String? {
        pagination.firstPageErrorMessage
    }

    var isShowingOfflineCache: Bool {
        offlineStatus != nil
    }

    /// 최초 진입 시 자동 로드가 필요한지 여부. 탭 전환·상세 화면 복귀 시 불필요한 재요청을 막는다.
    var needsInitialLoad: Bool {
        !pagination.hasLoadedFirstPage && !isLoading && errorMessage == nil
    }

    func loadAlerts(forceRefresh: Bool = false) async {
        let repository = alertRepository
        let isApplied = await pagination.loadFirstPage { offset, limit in
            try await repository.fetchRecentAlerts(
                limit: limit,
                offset: offset,
                refresh: forceRefresh && offset == 0
            )
        }
        guard isApplied else { return }

        if let failureMessage = pagination.firstPageErrorMessage {
            applyOfflineFallbackIfAvailable(failureMessage: failureMessage)
            return
        }

        let resolvedSyncedAt = pagination.lastSyncedAt ?? nowProvider()
        lastSyncedAt = resolvedSyncedAt
        offlineStatus = nil
        persistCurrentFeedSnapshot(syncedAt: resolvedSyncedAt)
    }

    func loadMoreAlerts() async {
        guard !isShowingOfflineCache else { return }
        let previousLoadedCount = pagination.loadedCount
        await pagination.loadNextPage()

        if pagination.loadMoreErrorMessage == nil, pagination.loadedCount > previousLoadedCount {
            let resolvedSyncedAt = pagination.lastSyncedAt ?? lastSyncedAt ?? nowProvider()
            lastSyncedAt = resolvedSyncedAt
            persistCurrentFeedSnapshot(syncedAt: resolvedSyncedAt)
        }
    }

    func resolvedSelectedRegion(in rule: AlertFilterRule) -> SubscribedRegion? {
        guard let selectedRegionCode else {
            return nil
        }
        return rule.subscribedRegions.first { $0.code == selectedRegionCode }
    }

    func syncSelectedRegionIfNeeded(with rule: AlertFilterRule) {
        if selectedRegionCode != nil, resolvedSelectedRegion(in: rule) == nil {
            selectedRegionCode = nil
        }
    }

    func filteredAlerts(using rule: AlertFilterRule) -> [DisasterAlert] {
        filterService.filterAlerts(
            allAlerts,
            using: rule,
            focusedRegionCode: selectedRegionCode
        )
    }

    func matchedRegions(
        for alert: DisasterAlert,
        using rule: AlertFilterRule
    ) -> [SubscribedRegion] {
        filterService.matchedSubscribedRegions(
            for: alert,
            in: rule.subscribedRegions
        )
    }

    func matchedKeywords(
        for alert: DisasterAlert,
        using rule: AlertFilterRule
    ) -> [IncludeKeyword] {
        guard rule.keywordFilterMode == .includeOnly || rule.keywordFilterMode == .includeAndExclude else {
            return []
        }
        return filterService.matchedIncludeKeywords(for: alert, in: rule.includeKeywords)
    }

    func viewState(for filteredList: [DisasterAlert], rule: AlertFilterRule) -> FeedViewState {
        if isLoading && allAlerts.isEmpty && !isShowingOfflineCache {
            return .loading
        }
        if let errorMessage {
            return .error(message: errorMessage)
        }
        if !pagination.hasLoadedFirstPage {
            return .loading
        }
        if isLocationPermissionDenied {
            return .permissionDenied
        }
        if filteredList.isEmpty {
            guard rule.isAlertEnabled else {
                return .empty(reason: .alertsMuted)
            }
            // 불러온 페이지에는 맞춤 조건 일치 항목이 없지만 서버에 이전 알림이 남아 있으면
            // 목록 화면을 유지해 "더 보기"로 이어서 확인할 수 있게 한다.
            if pagination.hasMore {
                return .loaded
            }
            if let selectedRegion = resolvedSelectedRegion(in: rule) {
                return .empty(reason: .noAlertsForSelectedRegion(regionLabel: selectedRegion.lifestyleLabel))
            }
            return .empty(reason: .noMatchingAlerts)
        }
        return .loaded
    }

    private func applyOfflineFallbackIfAvailable(failureMessage: String) {
        if pagination.hasLoadedFirstPage {
            let preservedSyncedAt = lastSyncedAt
                ?? pagination.lastSyncedAt
                ?? feedCache.loadSnapshot()?.syncedAt
                ?? nowProvider()
            let retainedSnapshot = CachedFeedSnapshot(
                alerts: pagination.alerts,
                syncedAt: preservedSyncedAt,
                totalCount: pagination.totalCount
            )
            pagination.restoreCachedSnapshot(retainedSnapshot)
            lastSyncedAt = preservedSyncedAt
            offlineStatus = OfflineFeedStatus(
                syncedAt: preservedSyncedAt,
                cachedAlertCount: retainedSnapshot.alerts.count,
                failureReason: failureMessage
            )
            return
        }

        guard let cachedSnapshot = feedCache.loadSnapshot() else {
            offlineStatus = nil
            return
        }

        pagination.restoreCachedSnapshot(cachedSnapshot)
        lastSyncedAt = cachedSnapshot.syncedAt
        offlineStatus = OfflineFeedStatus(
            syncedAt: cachedSnapshot.syncedAt,
            cachedAlertCount: cachedSnapshot.alerts.count,
            failureReason: failureMessage
        )
    }

    private func persistCurrentFeedSnapshot(syncedAt: Date) {
        let snapshot = CachedFeedSnapshot(
            alerts: pagination.alerts,
            syncedAt: syncedAt,
            totalCount: pagination.totalCount
        )
        feedCache.saveSnapshot(snapshot)
    }
}
