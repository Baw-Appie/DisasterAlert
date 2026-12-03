import Foundation

public struct AlertListResponseDTO: Decodable, Sendable {
    public let alerts: [DisasterAlertDTO]
    public let totalCount: Int
    public let limit: Int
    public let offset: Int
    public let syncedAt: String?

    public func toDomainAlerts() -> [DisasterAlert] {
        alerts.map { $0.toDomainModel() }
    }

    public func toDomainPage(fallbackSyncedAt: Date? = nil) -> AlertPage {
        let resolvedSyncedAt = syncedAt.flatMap(APIClient.parseISO8601Date) ?? fallbackSyncedAt
        return AlertPage(
            alerts: toDomainAlerts(),
            totalCount: totalCount,
            offset: offset,
            limit: limit,
            syncedAt: resolvedSyncedAt
        )
    }
}

public struct SingleAlertResponseDTO: Decodable, Sendable {
    public let alert: DisasterAlertDTO
}

public struct DisasterAlertDTO: Decodable, Sendable {
    public let id: String
    public let category: String
    public let rawCategoryName: String?
    public let severity: String
    public let message: String
    public let targetRegions: [TargetRegionDTO]
    public let issuedAt: Date
    public let senderName: String
    public let actionGuidelines: [String]?

    public func toDomainModel() -> DisasterAlert {
        let resolvedCategory = DisasterCategory(rawValue: category) ?? .other
        let resolvedSeverity = SeverityLevel(rawValue: severity) ?? .safety
        return DisasterAlert(
            id: id,
            category: resolvedCategory,
            severity: resolvedSeverity,
            message: message,
            targetRegions: targetRegions.map { $0.toDomainModel() },
            issuedAt: issuedAt,
            senderName: senderName,
            actionGuidelines: actionGuidelines ?? [],
            rawCategoryName: rawCategoryName
        )
    }
}

public struct TargetRegionDTO: Decodable, Sendable {
    public let code: String
    public let provinceName: String
    public let districtName: String?
    public let neighborhoodName: String?

    public func toDomainModel() -> TargetRegion {
        TargetRegion(
            code: code,
            provinceName: provinceName,
            districtName: districtName,
            neighborhoodName: neighborhoodName
        )
    }
}
