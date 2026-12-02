import Foundation
import Observation

@Observable
@MainActor
final class AlertFeedViewModel {
    var isLocationPermissionDenied = false

    let pagination: AlertPaginationController
    private let alertRepository: AlertRepositoryProtocol
    private let filterService: AlertFilterService

    init(
        alertRepository: AlertRepositoryProtocol,
        filterService: AlertFilterService = AlertFilterService(),
        pageSize: Int = AlertPageSize.feed
    ) {
        self.alertRepository = alertRepository
        self.filterService = filterService
        self.pagination = AlertPaginationController(pageSize: pageSize)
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

    func loadAlerts(forceRefresh: Bool = false) async {
        let repository = alertRepository
        await pagination.loadFirstPage { offset, limit in
            try await repository.fetchRecentAlerts(
                limit: limit,
                offset: offset,
                refresh: forceRefresh && offset == 0
            )
        }
    }

    func loadMoreAlerts() async {
        await pagination.loadNextPage()
    }

    func filteredAlerts(using rule: AlertFilterRule) -> [DisasterAlert] {
        filterService.filterAlerts(allAlerts, using: rule)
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
        if isLoading && allAlerts.isEmpty {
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
            return pagination.hasMore ? .loaded : .empty(reason: .noMatchingAlerts)
        }
        return .loaded
    }
}
