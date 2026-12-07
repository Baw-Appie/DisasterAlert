import Foundation

/// 서버 단건 조회가 실패했을 때 푸시 payload만으로 상세 화면에 표시할 `DisasterAlert`를 만든다.
///
/// 분류·발송 기관 추정 규칙은 서버 `safety-data-parser.service.js`와 최대한 같은 기준을 따른다.
public struct PushAlertFallbackBuilder: Sendable {
    static let fallbackSenderName = "재난문자 푸시 알림"

    private static let exactCategoryMap: [String: DisasterCategory] = [
        "지진": .earthquake, "지진해일": .earthquake,
        "태풍": .typhoon,
        "호우": .heavyRain, "홍수": .heavyRain, "산사태": .heavyRain,
        "화재": .fire,
        "산불": .forestFire,
        "대설": .heavySnow, "폭설": .heavySnow,
        "폭염": .heatWave,
        "한파": .coldWave,
        "미세먼지": .fineDust, "황사": .fineDust,
        "민방공": .civilDefense, "민방위": .civilDefense, "비상사태": .civilDefense,
        "테러": .civilDefense, "화생방사고": .civilDefense,
        "교통": .trafficControl, "교통통제": .trafficControl, "교통사고": .trafficControl
    ]

    private static let messageCategoryRules: [(category: DisasterCategory, keywords: [String])] = [
        (.earthquake, ["지진 발생", "규모 ", "여진"]),
        (.forestFire, ["산불"]),
        (.fire, ["화재 발생", "화재로 연기", "공장 화재", "건물 화재"]),
        (.typhoon, ["태풍"]),
        (.heavyRain, ["호우주의보", "호우경보", "집중호우", "하천 범람", "침수 우려"]),
        (.heavySnow, ["대설주의보", "대설경보", "강설"]),
        (.heatWave, ["폭염주의보", "폭염경보", "온열질환"]),
        (.coldWave, ["한파주의보", "한파경보", "한랭질환"]),
        (.fineDust, ["초미세먼지", "미세먼지 비상저감조치", "황사"]),
        (.civilDefense, ["민방위", "공습경보", "경계경보"]),
        (.trafficControl, ["교통통제", "차선 통제", "도로 통제", "우회 도로", "추돌사고"])
    ]

    private static let nonAgencyBracketTags: Set<String> = [
        "실제", "훈련", "테스트", "긴급", "위급", "안전", "안내", "공지", "정정", "취소", "해제", "대피명령",
        SeverityLevel.emergency.displayName, SeverityLevel.urgent.displayName, SeverityLevel.safety.displayName
    ]

    public init() {}

    public func makeAlert(from payload: PushAlertPayload, regionCatalog: RegionCatalog?) -> DisasterAlert {
        let message = payload.body.isEmpty ? payload.title : payload.body
        let targetRegions = payload.regionCodes.map { resolveRegion(code: $0, in: regionCatalog) }

        return DisasterAlert(
            id: payload.alertId ?? payload.fcmMessageId ?? "push-\(Int(payload.receivedAt.timeIntervalSince1970))",
            category: resolveCategory(rawCategoryName: payload.rawCategoryName, message: message),
            severity: payload.inferredSeverity,
            message: message,
            targetRegions: targetRegions,
            issuedAt: payload.receivedAt,
            senderName: extractSenderName(from: message, targetRegions: targetRegions),
            actionGuidelines: [],
            rawCategoryName: payload.rawCategoryName
        )
    }

    func resolveCategory(rawCategoryName: String?, message: String) -> DisasterCategory {
        if let rawCategoryName, let exactMatch = Self.exactCategoryMap[rawCategoryName] {
            return exactMatch
        }
        for rule in Self.messageCategoryRules where rule.keywords.contains(where: { message.contains($0) }) {
            return rule.category
        }
        return .other
    }

    /// `bAddrCd`(시군구 5자리)를 법정동 카탈로그의 시군구(10자리 코드 앞 5자리)에 매칭한다.
    func resolveRegion(code: String, in catalog: RegionCatalog?) -> TargetRegion {
        let fullCode = code + "00000"
        guard let catalog else {
            return TargetRegion(code: fullCode, provinceName: "지역 코드 \(code)")
        }

        for province in catalog.provinces {
            if let district = province.districts.first(where: { $0.code.hasPrefix(code) }) {
                return TargetRegion(code: district.code, provinceName: province.name, districtName: district.name)
            }
        }

        // 시도 단위 코드(예: 11000)는 시도 전체로 표시한다.
        if code.hasSuffix("000"),
           let province = catalog.provinces.first(where: { $0.code.hasPrefix(String(code.prefix(2))) }) {
            return TargetRegion(code: province.code, provinceName: province.name)
        }
        return TargetRegion(code: fullCode, provinceName: "지역 코드 \(code)")
    }

    func extractSenderName(from message: String, targetRegions: [TargetRegion]) -> String {
        let bracketCandidates = [
            firstCapture(in: message, pattern: #"\[([^\]\[]{1,30})\]\s*$"#),
            firstCapture(in: message, pattern: #"^\s*\[([^\]\[]{1,30})\]"#)
        ]
        for candidate in bracketCandidates.compactMap({ $0 }) where !Self.nonAgencyBracketTags.contains(candidate) {
            return candidate
        }

        if targetRegions.count == 1, let singleRegion = targetRegions.first, singleRegion.districtName != nil {
            return singleRegion.districtName ?? singleRegion.provinceName
        }
        return Self.fallbackSenderName
    }

    private func firstCapture(in text: String, pattern: String) -> String? {
        guard let expression = try? NSRegularExpression(pattern: pattern),
              let match = expression.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let captureRange = Range(match.range(at: 1), in: text) else {
            return nil
        }
        let captured = text[captureRange].trimmingCharacters(in: .whitespaces)
        return captured.isEmpty ? nil : captured
    }
}
