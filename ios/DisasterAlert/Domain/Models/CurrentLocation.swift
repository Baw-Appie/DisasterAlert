import Foundation

public struct CurrentLocation: Equatable, Sendable {
    public let provinceName: String
    public let districtName: String?
    public let neighborhoodName: String?
    public let updatedAt: Date

    public init(
        provinceName: String,
        districtName: String? = nil,
        neighborhoodName: String? = nil,
        updatedAt: Date = Date()
    ) {
        self.provinceName = provinceName
        self.districtName = districtName
        self.neighborhoodName = neighborhoodName
        self.updatedAt = updatedAt
    }

    public var displayName: String {
        if let districtName, let neighborhoodName {
            return "\(provinceName) \(districtName) \(neighborhoodName)"
        }
        if let districtName {
            return "\(provinceName) \(districtName)"
        }
        return provinceName
    }

    public var serverRegionQuery: String {
        if let districtName {
            return "\(provinceName) \(districtName)"
        }
        return provinceName
    }
}
