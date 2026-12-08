import Foundation

/// 재난문자 상세 정보를 가족·지인에게 즉시 전달할 수 있는 텍스트 포맷으로 변환하는 포맷터.
public enum AlertShareFormatter {
    /// 공유 시트 미리보기 및 메시지 첫 줄에 사용되는 헤더 문자열.
    ///
    /// 예: `[긴급재난 · 화재] (부모님 댁)` 또는 매칭 생활권이 없을 때 `[위급재난 · 지진]`
    public static func headerLine(
        for alert: DisasterAlert,
        matchedRegions: [SubscribedRegion] = []
    ) -> String {
        let baseHeader = "[\(alert.severity.displayName) · \(alert.categoryDetailText)]"
        let regionLabels = deduplicatedLifestyleLabels(from: matchedRegions)
        guard !regionLabels.isEmpty else {
            return baseHeader
        }
        return "\(baseHeader) (\(regionLabels.joined(separator: ", ")))"
    }

    /// 수신 지역 목록을 공유용 단일 문자열로 정리한다.
    public static func targetRegionsText(for alert: DisasterAlert) -> String {
        guard !alert.targetRegions.isEmpty else {
            return "전국"
        }
        var seenNames = Set<String>()
        var orderedNames: [String] = []
        for region in alert.targetRegions where seenNames.insert(region.displayName).inserted {
            orderedNames.append(region.displayName)
        }
        return orderedNames.joined(separator: ", ")
    }

    /// `[긴급재난 · 화재] (부모님 댁) / 발송 시각 / 대상 지역 / 본문 / 행동 요령` 포맷의 전체 공유 문자열을 생성한다.
    public static func shareText(
        for alert: DisasterAlert,
        matchedRegions: [SubscribedRegion] = []
    ) -> String {
        let header = headerLine(for: alert, matchedRegions: matchedRegions)
        let issuedAtText = AlertDateFormatter.detailString(from: alert.issuedAt)
        let regionsText = targetRegionsText(for: alert)

        let metadataBlock = [
            header,
            "발송 시각: \(issuedAtText)",
            "대상 지역: \(regionsText)"
        ].joined(separator: "\n")

        var blocks: [String] = [metadataBlock]

        let trimmedMessage = alert.message.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedMessage.isEmpty {
            blocks.append(trimmedMessage)
        }

        let cleanedGuidelines = alert.actionGuidelines
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        if !cleanedGuidelines.isEmpty {
            let bulletLines = cleanedGuidelines.map { "• \($0)" }.joined(separator: "\n")
            blocks.append("행동 요령:\n\(bulletLines)")
        }

        return blocks.joined(separator: "\n\n")
    }

    private static func deduplicatedLifestyleLabels(from regions: [SubscribedRegion]) -> [String] {
        var seenLabels = Set<String>()
        var orderedLabels: [String] = []
        for region in regions where seenLabels.insert(region.lifestyleLabel).inserted {
            orderedLabels.append(region.lifestyleLabel)
        }
        return orderedLabels
    }
}
