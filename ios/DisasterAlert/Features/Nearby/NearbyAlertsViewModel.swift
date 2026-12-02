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

    func loadAlerts(for location: CurrentLocation, force: Bool = false) async {
        let regionQuery = location.serverRegionQuery
        if !force && lastLoadedRegionQuery == regionQuery && !nearbyAlerts.isEmpty {
            return
        }

        let repository = alertRepository
        await pagination.loadFirstPage { offset, limit in
            try await repository.fetchAlertsByRegion(
                regionQuery: regionQuery,
                limit: limit,
                offset: offset
            )
        }
        if pagination.firstPageErrorMessage == nil {
            lastLoadedRegionQuery = regionQuery
        }
    }

    func loadMoreAlerts() async {
        await pagination.loadNextPage()
    }
}
