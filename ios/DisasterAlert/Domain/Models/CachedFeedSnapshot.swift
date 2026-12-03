import Foundation

/// 맞춤 피드에서 마지막으로 성공한 응답과 동기화 시각을 로컬에 보관하기 위한 스냅샷 모델.
public struct CachedFeedSnapshot: Codable, Equatable, Sendable {
    public let alerts: [DisasterAlert]
    public let syncedAt: Date
    public let totalCount: Int

    public init(
        alerts: [DisasterAlert],
        syncedAt: Date,
        totalCount: Int? = nil
    ) {
        self.alerts = alerts
        self.syncedAt = syncedAt
        self.totalCount = max(totalCount ?? alerts.count, alerts.count)
    }
}

/// 네트워크 연결 실패로 로컬 캐시를 열람 중일 때 화면에 표시할 오프라인 동기화 상태.
public struct OfflineFeedStatus: Equatable, Sendable {
    public let syncedAt: Date
    public let cachedAlertCount: Int
    public let failureReason: String?

    public init(
        syncedAt: Date,
        cachedAlertCount: Int,
        failureReason: String? = nil
    ) {
        self.syncedAt = syncedAt
        self.cachedAlertCount = max(cachedAlertCount, 0)
        self.failureReason = failureReason
    }
}
