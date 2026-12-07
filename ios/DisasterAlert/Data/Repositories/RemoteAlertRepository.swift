import Foundation

public struct RemoteAlertRepository: AlertRepositoryProtocol {
    private let apiClient: APIClient
    private let feedCache: (any AlertFeedCacheProtocol)?
    private let nowProvider: @Sendable () -> Date

    public init(
        apiClient: APIClient = APIClient(),
        feedCache: (any AlertFeedCacheProtocol)? = nil,
        nowProvider: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.apiClient = apiClient
        self.feedCache = feedCache
        self.nowProvider = nowProvider
    }

    public func fetchRecentAlerts(limit: Int, offset: Int, refresh: Bool) async throws -> AlertPage {
        var queryItems = Self.pagingQueryItems(limit: limit, offset: offset)
        if refresh {
            queryItems.append(URLQueryItem(name: "refresh", value: "true"))
        }

        let responseDTO: AlertListResponseDTO = try await apiClient.getJSON(
            path: "/api/alerts",
            queryItems: queryItems
        )
        let fetchedAt = nowProvider()
        let domainPage = responseDTO.toDomainPage(fallbackSyncedAt: fetchedAt)

        if offset == 0 {
            let resolvedSyncedAt = domainPage.syncedAt ?? fetchedAt
            feedCache?.saveSnapshot(
                CachedFeedSnapshot(
                    alerts: domainPage.alerts,
                    syncedAt: resolvedSyncedAt,
                    totalCount: domainPage.totalCount
                )
            )
        }
        return domainPage
    }

    public func searchAlerts(using query: AlertSearchQuery, limit: Int, offset: Int) async throws -> AlertPage {
        var queryItems = Self.pagingQueryItems(limit: limit, offset: offset)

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
        return responseDTO.toDomainPage()
    }

    public func fetchAlertsByRegion(regionQuery: String, limit: Int, offset: Int) async throws -> AlertPage {
        var queryItems = [URLQueryItem(name: "region", value: regionQuery)]
        queryItems.append(contentsOf: Self.pagingQueryItems(limit: limit, offset: offset))

        let responseDTO: AlertListResponseDTO = try await apiClient.getJSON(
            path: "/api/alerts",
            queryItems: queryItems
        )
        return responseDTO.toDomainPage()
    }

    public func fetchAlertDetail(id: String) async throws -> DisasterAlert? {
        do {
            let responseDTO: SingleAlertResponseDTO = try await apiClient.getJSON(path: "/api/alerts/\(id)")
            return responseDTO.alert.toDomainModel()
        } catch AlertRepositoryError.serverError(statusCode: 404) {
            return nil
        }
    }

    private static func pagingQueryItems(limit: Int, offset: Int) -> [URLQueryItem] {
        [
            URLQueryItem(name: "limit", value: String(AlertPageSize.clampedLimit(limit))),
            URLQueryItem(name: "offset", value: String(max(offset, 0)))
        ]
    }
}
