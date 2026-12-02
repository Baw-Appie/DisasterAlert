import Foundation
import Observation

@Observable
@MainActor
final class AlertSearchViewModel {
    var query = AlertSearchQuery()
    private(set) var provinces: [ProvinceNode] = []

    let pagination: AlertPaginationController
    private let alertRepository: AlertRepositoryProtocol
    private let regionCatalogProvider: RegionCatalogProviding

    init(
        alertRepository: AlertRepositoryProtocol,
        regionCatalogProvider: RegionCatalogProviding,
        pageSize: Int = AlertPageSize.search
    ) {
        self.alertRepository = alertRepository
        self.regionCatalogProvider = regionCatalogProvider
        self.pagination = AlertPaginationController(pageSize: pageSize)
        loadProvincesIfNeeded()
    }

    var results: [DisasterAlert] {
        pagination.alerts
    }

    var isLoading: Bool {
        pagination.isLoadingFirstPage
    }

    var errorMessage: String? {
        pagination.firstPageErrorMessage
    }

    /// 화면 진입 시 자동 검색이 필요한지 여부. 최초 검색이 탭 전환 등으로 취소되었으면 다시 진입할 때 재시도한다.
    var needsInitialSearch: Bool {
        !pagination.hasLoadedFirstPage && !isLoading && errorMessage == nil
    }

    var availableDistricts: [DistrictNode] {
        guard let provinceName = query.selectedProvinceName,
              let province = provinces.first(where: { $0.name == provinceName }) else {
            return []
        }
        return province.districts
    }

    func selectProvince(_ provinceName: String?) {
        query.selectedProvinceName = provinceName
        query.selectedDistrictName = nil
    }

    func resetFilters() {
        query = AlertSearchQuery()
    }

    /// 현재 조건으로 첫 페이지부터 다시 검색한다. 추가 로드는 이 시점의 조건 스냅샷을 그대로 사용하므로,
    /// 검색 후 필터를 바꾸기만 하고 다시 검색하지 않으면 이전 조건의 다음 페이지가 이어서 로드된다.
    func executeSearch() async {
        let repository = alertRepository
        let searchQuery = query
        await pagination.loadFirstPage { offset, limit in
            try await repository.searchAlerts(using: searchQuery, limit: limit, offset: offset)
        }
    }

    func loadMoreResults() async {
        await pagination.loadNextPage()
    }

    private func loadProvincesIfNeeded() {
        guard provinces.isEmpty else { return }
        if let catalog = try? regionCatalogProvider.loadCatalog() {
            provinces = catalog.provinces
        }
    }
}
