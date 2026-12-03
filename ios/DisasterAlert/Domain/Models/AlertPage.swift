import Foundation

/// 화면별 페이지 크기. 서버 `MAX_PAGE_LIMIT`(500)을 넘지 않도록 `clampedLimit`로 보정한다.
public enum AlertPageSize {
    public static let serverMaximum = 500

    public static var feed: Int {
        debugOverride ?? 100
    }

    public static var search: Int {
        debugOverride ?? 50
    }

    public static var nearby: Int {
        debugOverride ?? 50
    }

    public static func clampedLimit(_ requestedLimit: Int) -> Int {
        min(max(requestedLimit, 1), serverMaximum)
    }

    /// DEBUG 빌드에서 `UI_TEST_PAGE_SIZE` 환경 변수로 페이지 크기를 줄여 샘플 데이터로도 추가 로드를 검증한다.
    private static var debugOverride: Int? {
        #if DEBUG
        guard let rawValue = ProcessInfo.processInfo.environment["UI_TEST_PAGE_SIZE"],
              let parsedValue = Int(rawValue),
              parsedValue > 0 else {
            return nil
        }
        return clampedLimit(parsedValue)
        #else
        return nil
        #endif
    }
}

/// 서버 `offset`·`limit` 페이지네이션 응답 한 페이지를 표현하는 도메인 모델.
public struct AlertPage: Equatable, Sendable {
    public let alerts: [DisasterAlert]
    public let totalCount: Int
    public let offset: Int
    public let limit: Int
    public let syncedAt: Date?

    public init(
        alerts: [DisasterAlert],
        totalCount: Int,
        offset: Int,
        limit: Int,
        syncedAt: Date? = nil
    ) {
        self.alerts = alerts
        self.totalCount = max(totalCount, 0)
        self.offset = max(offset, 0)
        self.limit = max(limit, 0)
        self.syncedAt = syncedAt
    }

    /// 다음 페이지 요청에 사용할 서버 기준 offset.
    public var nextOffset: Int {
        offset + alerts.count
    }

    /// 서버 기준으로 아직 내려받지 않은 항목이 남아 있는지 여부.
    public var hasMore: Bool {
        !alerts.isEmpty && nextOffset < totalCount
    }
}

/// 여러 페이지를 이어 붙인 목록 상태. View 밖에서 테스트할 수 있도록 순수 값 타입으로 분리한다.
public struct AlertPaginationState: Equatable, Sendable {
    public private(set) var alerts: [DisasterAlert] = []
    public private(set) var totalCount = 0
    public private(set) var nextOffset = 0
    public private(set) var hasMore = false
    private var loadedAlertIDs: Set<String> = []

    public init() {}

    public init(firstPage: AlertPage) {
        replace(with: firstPage)
    }

    /// 불러온(중복 제거된) 항목 수.
    public var loadedCount: Int {
        alerts.count
    }

    /// 화면 표시에 사용할 전체 건수. 페이지 사이에 서버 건수가 줄어도 불러온 수보다 작게 보이지 않도록 보정한다.
    public var displayTotalCount: Int {
        max(totalCount, loadedCount)
    }

    /// 첫 페이지(새로고침·새 검색) 결과로 목록을 교체한다.
    public mutating func replace(with firstPage: AlertPage) {
        alerts = []
        loadedAlertIDs = []
        appendUnique(firstPage.alerts)
        totalCount = firstPage.totalCount
        nextOffset = firstPage.nextOffset
        hasMore = firstPage.hasMore
    }

    /// 다음 페이지를 이어 붙인다. 페이지 조회 사이에 새 재난문자가 유입되어 offset이 밀리면
    /// 같은 항목이 다시 내려올 수 있으므로 ID 기준으로 중복을 제거한다.
    public mutating func append(_ nextPage: AlertPage) {
        appendUnique(nextPage.alerts)
        totalCount = nextPage.totalCount
        nextOffset = max(nextOffset, nextPage.nextOffset)
        hasMore = nextPage.hasMore
    }

    public mutating func reset() {
        self = AlertPaginationState()
    }

    private mutating func appendUnique(_ incomingAlerts: [DisasterAlert]) {
        for alert in incomingAlerts where loadedAlertIDs.insert(alert.id).inserted {
            alerts.append(alert)
        }
    }
}
