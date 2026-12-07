import Foundation

/// 서버(안전디딤돌 FCM 재배포)가 APNs payload의 `data`에 실어 보내는 재난문자 메타데이터.
///
/// 서버 `didimdol-push-receiver.service.js`의 `APNS_METADATA_KEYS`와 키 이름을 맞춘다.
/// - `smsTrsmSn`: 재난문자 일련번호 → 서버 단건 조회(`GET /api/alerts/:id`)에 사용
/// - `dsstrSeNm`: 재난 구분명(호우·지진 등)
/// - `bAddrCd`: 수신 지역 시군구 코드(5자리, 쉼표 구분)
/// - `fcmMessageId`: FCM 메시지 식별자(일련번호가 없을 때 폴백 식별자)
public struct PushAlertPayload: Equatable, Hashable, Sendable {
    public static let dataKey = "data"

    public let alertId: String?
    public let rawCategoryName: String?
    public let regionCodes: [String]
    public let fcmMessageId: String?
    public let title: String
    public let body: String
    public let receivedAt: Date

    public init(
        alertId: String?,
        rawCategoryName: String? = nil,
        regionCodes: [String] = [],
        fcmMessageId: String? = nil,
        title: String,
        body: String,
        receivedAt: Date
    ) {
        self.alertId = alertId
        self.rawCategoryName = rawCategoryName
        self.regionCodes = regionCodes
        self.fcmMessageId = fcmMessageId
        self.title = title
        self.body = body
        self.receivedAt = receivedAt
    }

    /// 알림 `userInfo`에서 재난문자 payload를 해석한다. `data` 객체가 없으면 재난문자 푸시가 아니므로 `nil`.
    public init?(
        userInfo: [AnyHashable: Any],
        title: String,
        body: String,
        receivedAt: Date
    ) {
        guard let metadata = userInfo[Self.dataKey] as? [AnyHashable: Any] else {
            return nil
        }

        self.init(
            alertId: Self.normalizedText(metadata["smsTrsmSn"]),
            rawCategoryName: Self.normalizedText(metadata["dsstrSeNm"]),
            regionCodes: Self.parseRegionCodes(metadata["bAddrCd"]),
            fcmMessageId: Self.normalizedText(metadata["fcmMessageId"]),
            title: title.trimmingCharacters(in: .whitespacesAndNewlines),
            body: body.trimmingCharacters(in: .whitespacesAndNewlines),
            receivedAt: receivedAt
        )
    }

    /// 서버 상세 조회에 쓸 수 있는 식별자. 서버 라우트 검증(1~64자)과 경로 안전 문자만 허용한다.
    public var serverLookupId: String? {
        guard let alertId, alertId.count <= 64 else {
            return nil
        }
        let allowedCharacters = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_."))
        let isPathSafe = alertId.unicodeScalars.allSatisfy { allowedCharacters.contains($0) }
        return isPathSafe ? alertId : nil
    }

    /// 제목의 `[위급재난]`·`[긴급재난]` 표기로 긴급 등급을 추정한다. 서버 `resolveEffectiveAlertMode`와 같은 기준.
    public var inferredSeverity: SeverityLevel {
        let normalizedTitle = title.precomposedStringWithCompatibilityMapping
        if normalizedTitle.contains(SeverityLevel.emergency.displayName) {
            return .emergency
        }
        if normalizedTitle.contains(SeverityLevel.urgent.displayName) {
            return .urgent
        }
        return .safety
    }

    static func normalizedText(_ rawValue: Any?) -> String? {
        let text: String
        switch rawValue {
        case let stringValue as String:
            text = stringValue
        case let numberValue as NSNumber:
            text = numberValue.stringValue
        default:
            return nil
        }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    /// 서버 `parseIncomingRegionCodes`와 동일하게 5자리 숫자 코드만 순서를 유지하며 중복 없이 남긴다.
    static func parseRegionCodes(_ rawValue: Any?) -> [String] {
        let rawSegments: [String]
        switch rawValue {
        case let stringValue as String:
            rawSegments = stringValue.components(separatedBy: ",")
        case let arrayValue as [Any]:
            rawSegments = arrayValue.compactMap { $0 as? String }
        default:
            return []
        }

        var seenCodes = Set<String>()
        var orderedCodes: [String] = []
        for segment in rawSegments {
            let trimmedCode = segment.trimmingCharacters(in: .whitespacesAndNewlines)
            let isFiveDigitCode = trimmedCode.count == 5 && trimmedCode.allSatisfy { $0.isASCII && $0.isNumber }
            if isFiveDigitCode, seenCodes.insert(trimmedCode).inserted {
                orderedCodes.append(trimmedCode)
            }
        }
        return orderedCodes
    }
}
