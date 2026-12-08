import Foundation
import Observation

/// 앱 전역(맞춤 알림·주변 알림·통합 검색·푸시 상세)에서 공유하는 중요 알림 보관함 상태 스토어.
@Observable
@MainActor
public final class AlertBookmarkStore {
    public private(set) var bookmarks: [BookmarkedAlert]

    @ObservationIgnored private let repository: any AlertBookmarkRepositoryProtocol
    @ObservationIgnored private let nowProvider: @Sendable () -> Date

    public init(
        repository: any AlertBookmarkRepositoryProtocol = InMemoryAlertBookmarkRepository(),
        nowProvider: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.repository = repository
        self.nowProvider = nowProvider
        self.bookmarks = repository.loadBookmarks()
    }

    public var bookmarkedAlerts: [DisasterAlert] {
        bookmarks.map(\.alert)
    }

    public var count: Int {
        bookmarks.count
    }

    public var isEmpty: Bool {
        bookmarks.isEmpty
    }

    public func isBookmarked(alertId: String) -> Bool {
        bookmarks.contains { $0.id == alertId }
    }

    public func isBookmarked(_ alert: DisasterAlert) -> Bool {
        isBookmarked(alertId: alert.id)
    }

    /// 북마크 상태를 토글하고 변경 후 보관 여부(`true`: 보관됨, `false`: 해제됨)를 반환한다.
    @discardableResult
    public func toggleBookmark(for alert: DisasterAlert) -> Bool {
        if isBookmarked(alertId: alert.id) {
            removeBookmark(alertId: alert.id)
            return false
        }
        addBookmark(alert)
        return true
    }

    public func addBookmark(_ alert: DisasterAlert) {
        if let existingIndex = bookmarks.firstIndex(where: { $0.id == alert.id }) {
            let preservedDate = bookmarks[existingIndex].bookmarkedAt
            bookmarks[existingIndex] = BookmarkedAlert(alert: alert, bookmarkedAt: preservedDate)
            persistAndReload()
            return
        }

        let newEntry = BookmarkedAlert(alert: alert, bookmarkedAt: nowProvider())
        bookmarks.insert(newEntry, at: 0)
        persistAndReload()
    }

    public func removeBookmark(alertId: String) {
        guard bookmarks.contains(where: { $0.id == alertId }) else {
            return
        }
        bookmarks.removeAll { $0.id == alertId }
        repository.saveBookmarks(bookmarks)
    }

    /// 이미 보관된 알림에 대해 더 풍부한 상세 정보(예: 푸시 폴백 → 서버 단건 상세)가 도착했을 때
    /// 최초 보관 시각은 유지한 채 알림 스냅샷만 최신화한다.
    public func refreshAlertSnapshotIfBookmarked(_ alert: DisasterAlert) {
        guard let existingIndex = bookmarks.firstIndex(where: { $0.id == alert.id }),
              bookmarks[existingIndex].alert != alert else {
            return
        }
        let preservedDate = bookmarks[existingIndex].bookmarkedAt
        bookmarks[existingIndex] = BookmarkedAlert(alert: alert, bookmarkedAt: preservedDate)
        repository.saveBookmarks(bookmarks)
    }

    private func persistAndReload() {
        repository.saveBookmarks(bookmarks)
        bookmarks = repository.loadBookmarks()
    }
}
