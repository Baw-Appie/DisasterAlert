import Foundation

public struct RemoteAlertRepository: AlertRepositoryProtocol {
    private let apiClient: APIClient

    public init(apiClient: APIClient = APIClient()) {
        self.apiClient = apiClient
    }

    public func fetchRecentAlerts(limit: Int = 250, refresh: Bool = false) async throws -> [DisasterAlert] {
        var queryItems = [
            URLQueryItem(name: "limit", value: String(min(max(limit, 1), 500)))
        ]
        if refresh {
            queryItems.append(URLQueryItem(name: "refresh", value: "true"))
        }

        let responseDTO: AlertListResponseDTO = try await apiClient.getJSON(
            path: "/api/alerts",
            queryItems: queryItems
        )
        return responseDTO.toDomainAlerts()
    }

    public func searchAlerts(using query: AlertSearchQuery, limit: Int = 200) async throws -> [DisasterAlert] {
        var queryItems = [
            URLQueryItem(name: "limit", value: String(min(max(limit, 1), 500)))
        ]

        if query.isDateRangeEnabled {
            let normalizedStart = min(query.startDate, query.endDate)
            let normalizedEnd = max(query.startDate, query.endDate)
            queryItems.append(
                URLQueryItem(name: "startDate", value: AlertDateFormatter.apiDateString(from: normalizedStart))
            )
            queryItems.append(
                URLQueryItem(name: "endDate", value: AlertDateFormatter.apiDateString(from: normalizedEnd))
            )
        }

        if let regionQuery = query.regionQueryText {
            queryItems.append(URLQueryItem(name: "region", value: regionQuery))
        }

        if let category = query.selectedCategory {
            queryItems.append(URLQueryItem(name: "category", value: category.rawValue))
        }

        if let severity = query.selectedSeverity {
            queryItems.append(URLQueryItem(name: "severity", value: severity.rawValue))
        }

        if let keyword = query.trimmedKeyword {
            queryItems.append(URLQueryItem(name: "keyword", value: keyword))
        }

        let responseDTO: AlertListResponseDTO = try await apiClient.getJSON(
            path: "/api/alerts/search",
            queryItems: queryItems
        )
        return responseDTO.toDomainAlerts()
    }

    public func fetchAlertsByRegion(regionQuery: String, limit: Int = 150) async throws -> [DisasterAlert] {
        let queryItems = [
            URLQueryItem(name: "region", value: regionQuery),
            URLQueryItem(name: "limit", value: String(min(max(limit, 1), 500)))
        ]

        let responseDTO: AlertListResponseDTO = try await apiClient.getJSON(
            path: "/api/alerts",
            queryItems: queryItems
        )
        return responseDTO.toDomainAlerts()
    }
}
