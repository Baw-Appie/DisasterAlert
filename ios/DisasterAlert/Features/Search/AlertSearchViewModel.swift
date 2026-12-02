import Foundation
import Observation

@Observable
@MainActor
final class AlertSearchViewModel {
    var query = AlertSearchQuery()
    private(set) var results: [DisasterAlert] = []
    private(set) var isLoading = false
    private(set) var errorMessage: String?
    private(set) var hasSearched = false
    private(set) var provinces: [ProvinceNode] = []

    private let alertRepository: AlertRepositoryProtocol
    private let regionCatalogProvider: RegionCatalogProviding

    init(
        alertRepository: AlertRepositoryProtocol,
        regionCatalogProvider: RegionCatalogProviding
    ) {
        self.alertRepository = alertRepository
        self.regionCatalogProvider = regionCatalogProvider
        loadProvincesIfNeeded()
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

    func executeSearch() async {
        isLoading = true
        errorMessage = nil
        hasSearched = true

        do {
            results = try await alertRepository.searchAlerts(using: query, limit: 200)
        } catch {
            errorMessage = error.localizedDescription
        }

        isLoading = false
    }

    private func loadProvincesIfNeeded() {
        guard provinces.isEmpty else { return }
        if let catalog = try? regionCatalogProvider.loadCatalog() {
            provinces = catalog.provinces
        }
    }
}
