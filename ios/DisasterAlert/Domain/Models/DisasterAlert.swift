import Foundation

public struct DisasterAlert: Codable, Equatable, Hashable, Identifiable, Sendable {
    public let id: String
    public let category: DisasterCategory
    public let rawCategoryName: String?
    public let severity: SeverityLevel
    public let message: String
    public let targetRegions: [TargetRegion]
    public let issuedAt: Date
    public let senderName: String
    public let actionGuidelines: [String]

    public init(
        id: String,
        category: DisasterCategory,
        severity: SeverityLevel,
        message: String,
        targetRegions: [TargetRegion],
        issuedAt: Date,
        senderName: String,
        actionGuidelines: [String] = [],
        rawCategoryName: String? = nil
    ) {
        self.id = id
        self.category = category
        self.rawCategoryName = rawCategoryName
        self.severity = severity
        self.message = message
        self.targetRegions = targetRegions
        self.issuedAt = issuedAt
        self.senderName = senderName
        self.actionGuidelines = actionGuidelines
    }

    public var categoryDetailText: String {
        guard let rawCategoryName,
              !rawCategoryName.isEmpty,
              rawCategoryName != "기타",
              rawCategoryName != category.displayName else {
            return category.displayName
        }
        return "\(category.displayName) (\(rawCategoryName))"
    }

    public var primaryRegionSummary: String {
        guard let firstRegion = targetRegions.first else {
            return "전국"
        }
        if targetRegions.count == 1 {
            return firstRegion.displayName
        }
        return "\(firstRegion.displayName) 외 \(targetRegions.count - 1)곳"
    }
}
