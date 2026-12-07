import Foundation

public struct AlertFilterService: Sendable {
    public init() {}

    public func filterAlerts(
        _ alerts: [DisasterAlert],
        using rule: AlertFilterRule,
        focusedRegionCode: String? = nil
    ) -> [DisasterAlert] {
        let baseFiltered = alerts
            .filter { shouldDisplayAlert($0, using: rule) }
            .sorted { $0.issuedAt > $1.issuedAt }

        guard let focusedRegionCode,
              let focusedRegion = rule.subscribedRegions.first(where: { $0.code == focusedRegionCode }) else {
            return baseFiltered
        }

        return baseFiltered.filter { alert in
            matchesSubscribedRegions(alert.targetRegions, subscribedRegions: [focusedRegion])
        }
    }

    public func shouldDisplayAlert(
        _ alert: DisasterAlert,
        using rule: AlertFilterRule
    ) -> Bool {
        if rule.isEmergencyOverrideEnabled && alert.severity == .emergency {
            return true
        }

        guard rule.isAlertEnabled else {
            return false
        }

        guard matchesSubscribedRegions(alert.targetRegions, subscribedRegions: rule.subscribedRegions) else {
            return false
        }

        return matchesKeywordRule(alert, using: rule)
    }

    public func matchedIncludeKeywords(
        for alert: DisasterAlert,
        in includeKeywords: [IncludeKeyword]
    ) -> [IncludeKeyword] {
        let searchableText = searchableContent(for: alert)
        return includeKeywords.filter { keyword in
            !keyword.value.isEmpty && searchableText.localizedCaseInsensitiveContains(keyword.value)
        }
    }

    /// 재난문자의 수신 지역과 실제로 겹치는 사용자의 관심 지역(생활권) 목록을 등록 순서대로 반환한다.
    public func matchedSubscribedRegions(
        for alert: DisasterAlert,
        in subscribedRegions: [SubscribedRegion]
    ) -> [SubscribedRegion] {
        guard !subscribedRegions.isEmpty else {
            return []
        }
        guard !alert.targetRegions.isEmpty else {
            return subscribedRegions
        }

        return subscribedRegions.filter { subscribed in
            alert.targetRegions.contains { target in
                regionsOverlap(target: target, subscribed: subscribed)
            }
        }
    }

    public func matchesSubscribedRegions(
        _ targetRegions: [TargetRegion],
        subscribedRegions: [SubscribedRegion]
    ) -> Bool {
        guard !subscribedRegions.isEmpty else {
            return true
        }
        guard !targetRegions.isEmpty else {
            return true
        }

        return targetRegions.contains { target in
            subscribedRegions.contains { subscribed in
                regionsOverlap(target: target, subscribed: subscribed)
            }
        }
    }

    private func regionsOverlap(
        target: TargetRegion,
        subscribed: SubscribedRegion
    ) -> Bool {
        guard target.provinceName == subscribed.provinceName else {
            return false
        }

        guard let targetDistrict = target.districtName,
              let subscribedDistrict = subscribed.districtName else {
            return true
        }

        if targetDistrict != subscribedDistrict {
            let targetCoversCity = subscribedDistrict.hasPrefix("\(targetDistrict) ")
            let subscribedCoversCity = targetDistrict.hasPrefix("\(subscribedDistrict) ")
            return targetCoversCity || subscribedCoversCity
        }

        guard let targetNeighborhood = target.neighborhoodName,
              let subscribedNeighborhood = subscribed.neighborhoodName else {
            return true
        }

        return targetNeighborhood == subscribedNeighborhood
    }

    private func matchesKeywordRule(
        _ alert: DisasterAlert,
        using rule: AlertFilterRule
    ) -> Bool {
        let searchableText = searchableContent(for: alert)
        let hasIncludeMatch = rule.includeKeywords.contains { keyword in
            !keyword.value.isEmpty && searchableText.localizedCaseInsensitiveContains(keyword.value)
        }
        let hasExcludeMatch = rule.excludeKeywords.contains { keyword in
            !keyword.value.isEmpty && searchableText.localizedCaseInsensitiveContains(keyword.value)
        }

        switch rule.keywordFilterMode {
        case .disabled:
            return true

        case .excludeMatching:
            return !hasExcludeMatch

        case .includeOnly:
            guard !rule.includeKeywords.isEmpty else {
                return true
            }
            return hasIncludeMatch

        case .includeAndExclude:
            // 핵심 도메인 정책: 포함 키워드와 제외 키워드 동시 매칭 시 반드시 포함 키워드 우선
            if hasIncludeMatch {
                return true
            }
            if hasExcludeMatch {
                return false
            }
            return true
        }
    }

    private func searchableContent(for alert: DisasterAlert) -> String {
        let rawLabel = alert.rawCategoryName ?? ""
        return "\(alert.category.displayName) \(rawLabel) \(alert.severity.displayName) " +
            "\(alert.senderName) \(alert.message)"
    }
}
