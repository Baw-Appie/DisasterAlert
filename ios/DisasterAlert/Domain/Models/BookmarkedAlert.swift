import Foundation

/// 사용자가 보관함에 저장한 재난문자 스냅샷과 저장 시각.
///
/// 네트워크 연결이 없거나 최근 피드 캐시가 갱신된 뒤에도 전문·수신 지역·행동 요령을 그대로 다시 열람할 수 있도록
/// `DisasterAlert` 전체 스냅샷을 함께 보관한다.
public struct BookmarkedAlert: Codable, Equatable, Hashable, Identifiable, Sendable {
    public let alert: DisasterAlert
    public let bookmarkedAt: Date

    public var id: String { alert.id }

    public init(alert: DisasterAlert, bookmarkedAt: Date) {
        self.alert = alert
        self.bookmarkedAt = bookmarkedAt
    }
}
