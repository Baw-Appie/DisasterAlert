import Foundation
import Observation

@Observable
@MainActor
final class NearbyAlertsViewModel {
    let pagination: AlertPaginationController
    @ObservationIgnored private var lastLoadedRegionQuery: String?

    private let alertRepository: AlertRepositoryProtocol

    init(alertRepository: AlertRepositoryProtocol, pageSize: Int = AlertPageSize.nearby) {
        self.alertRepository = alertRepository
        self.pagination = AlertPaginationController(pageSize: pageSize)
    }

    var nearbyAlerts: [DisasterAlert] {
        pagination.alerts
    }

    var isLoadingAlerts: Bool {
        pagination.isLoadingFirstPage
    }

    var errorMessage: String? {
        pagination.firstPageErrorMessage
    }

    /// 아직 목록을 한 번도 받지 못했거나, 빈 목록 상태에서 첫 페이지를 다시 불러오는 중인지 여부.
    var isAwaitingFirstPage: Bool {
        if isLoadingAlerts && nearbyAlerts.isEmpty {
            return true
        }
        return !pagination.hasLoadedFirstPage && errorMessage == nil
    }

    func loadAlerts(for location: CurrentLocation, force: Bool = false) async {
        let regionQuery = location.serverRegionQuery
        if !force && lastLoadedRegionQuery == regionQuery && !nearbyAlerts.isEmpty {
            return
        }

        let repository = alertRepository
        let isApplied = await pagination.loadFirstPage { offset, limit in
            try await repository.fetchAlertsByRegion(
                regionQuery: regionQuery,
                limit: limit,
                offset: offset
            )
        }
        // 더 새로운 위치 조회에 밀려 버려진 응답이면 캐시 키를 갱신하지 않는다.
        if isApplied && pagination.firstPageErrorMessage == nil {
            lastLoadedRegionQuery = regionQuery
        }
    }

    func loadMoreAlerts() async {
        await pagination.loadNextPage()
    }
}
