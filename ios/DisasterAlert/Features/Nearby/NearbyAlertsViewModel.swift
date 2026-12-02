import Foundation
import Observation

@Observable
@MainActor
final class NearbyAlertsViewModel {
    private(set) var nearbyAlerts: [DisasterAlert] = []
    private(set) var isLoadingAlerts = false
    private(set) var errorMessage: String?
    private var lastLoadedRegionQuery: String?

    private let alertRepository: AlertRepositoryProtocol

    init(alertRepository: AlertRepositoryProtocol) {
        self.alertRepository = alertRepository
    }

    func loadAlerts(for location: CurrentLocation, force: Bool = false) async {
        let regionQuery = location.serverRegionQuery
        if !force && lastLoadedRegionQuery == regionQuery && !nearbyAlerts.isEmpty {
            return
        }

        isLoadingAlerts = true
        errorMessage = nil

        do {
            nearbyAlerts = try await alertRepository.fetchAlertsByRegion(
                regionQuery: regionQuery,
                limit: 150
            )
            lastLoadedRegionQuery = regionQuery
        } catch {
            errorMessage = error.localizedDescription
        }

        isLoadingAlerts = false
    }
}
