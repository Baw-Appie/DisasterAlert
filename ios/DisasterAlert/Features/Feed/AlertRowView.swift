import SwiftUI

struct AlertRowView: View {
    let alert: DisasterAlert
    var matchedRegions: [SubscribedRegion] = []
    let matchedKeywords: [IncludeKeyword]
    var isBookmarked = false

    private var hasMatchBadges: Bool {
        !matchedRegions.isEmpty || !matchedKeywords.isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 8) {
                AlertCategoryLabel(category: alert.category, severity: alert.severity)
                AlertSeverityBadge(
                    severity: alert.severity,
                    isFilled: alert.severity.isRowHighlighted
                )
                Spacer()
                if isBookmarked {
                    Image(systemName: "bookmark.fill")
                        .font(.caption)
                        .foregroundStyle(Color.indigo)
                        .accessibilityLabel("보관됨")
                }
            }

            if hasMatchBadges {
                AlertMatchBadgesRow(
                    matchedRegions: matchedRegions,
                    matchedKeywords: matchedKeywords,
                    isOnHighlightedRow: alert.severity.isRowHighlighted
                )
            }

            Text(alert.message)
                .font(.body)
                .foregroundStyle(.primary)
                .lineLimit(3)

            HStack(spacing: 12) {
                Label(alert.primaryRegionSummary, systemImage: "mappin.and.ellipse")
                    .lineLimit(1)

                Spacer(minLength: 4)

                Text(AlertDateFormatter.listString(from: alert.issuedAt))
                    .monospacedDigit()
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }
}

extension View {
    /// 목록 셀 우측 스와이프 액션으로 중요 재난문자 보관·해제를 제공한다.
    func alertBookmarkSwipeAction(
        for alert: DisasterAlert,
        in bookmarkStore: AlertBookmarkStore
    ) -> some View {
        let isSaved = bookmarkStore.isBookmarked(alert)
        return swipeActions(edge: .trailing) {
            Button {
                bookmarkStore.toggleBookmark(for: alert)
            } label: {
                Label(
                    isSaved ? "보관 해제" : "보관",
                    systemImage: isSaved ? "bookmark.slash" : "bookmark.fill"
                )
            }
            .tint(isSaved ? .gray : .indigo)
        }
    }
}
