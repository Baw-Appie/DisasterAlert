import Foundation

public struct AlertSearchQuery: Equatable, Sendable {
    public var isDateRangeEnabled: Bool
    public var startDate: Date
    public var endDate: Date
    public var selectedProvinceName: String?
    public var selectedDistrictName: String?
    public var selectedCategory: DisasterCategory?
    public var selectedSeverity: SeverityLevel?
    public var keyword: String

    public init(
        isDateRangeEnabled: Bool = false,
        startDate: Date = Calendar.current.date(byAdding: .day, value: -30, to: Date()) ?? Date(),
        endDate: Date = Date(),
        selectedProvinceName: String? = nil,
        selectedDistrictName: String? = nil,
        selectedCategory: DisasterCategory? = nil,
        selectedSeverity: SeverityLevel? = nil,
        keyword: String = ""
    ) {
        self.isDateRangeEnabled = isDateRangeEnabled
        self.startDate = startDate
        self.endDate = endDate
        self.selectedProvinceName = selectedProvinceName
        self.selectedDistrictName = selectedDistrictName
        self.selectedCategory = selectedCategory
        self.selectedSeverity = selectedSeverity
        self.keyword = keyword
    }

    public var regionQueryText: String? {
        guard let province = selectedProvinceName, !province.isEmpty else {
            return nil
        }
        if let district = selectedDistrictName, !district.isEmpty {
            return "\(province) \(district)"
        }
        return province
    }

    public var trimmedKeyword: String? {
        let trimmed = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    public var hasActiveFilters: Bool {
        isDateRangeEnabled ||
            regionQueryText != nil ||
            selectedCategory != nil ||
            selectedSeverity != nil ||
            trimmedKeyword != nil
    }
}
