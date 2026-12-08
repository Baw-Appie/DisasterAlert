import SwiftUI

enum FeedSectionMode: String, CaseIterable, Identifiable {
    case recent
    case bookmarks

    var id: String { rawValue }

    var title: String {
        switch self {
        case .recent:
            return "최근 알림"
        case .bookmarks:
            return "보관함"
        }
    }
}

struct FeedTopHeaderBar: View {
    @Binding var selectedSection: FeedSectionMode
    let shouldShowRegionFilterBar: Bool
    let subscribedRegions: [SubscribedRegion]
    @Binding var selectedRegionCode: String?

    var body: some View {
        VStack(spacing: 0) {
            Picker("목록 구분", selection: $selectedSection) {
                ForEach(FeedSectionMode.allCases) { mode in
                    Text(mode.title).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, selectedSection == .recent && shouldShowRegionFilterBar ? 4 : 10)
            .accessibilityIdentifier("feedSectionPicker")

            if selectedSection == .recent && shouldShowRegionFilterBar {
                FeedRegionFilterBar(
                    subscribedRegions: subscribedRegions,
                    selectedRegionCode: $selectedRegionCode,
                    showsContainerBackground: false
                )
            }
        }
        .background(.bar)
        .overlay(alignment: .bottom) {
            Divider()
        }
    }
}

struct BookmarkedAlertsContentView: View {
    var bookmarkStore: AlertBookmarkStore
    let matchedRegions: (DisasterAlert) -> [SubscribedRegion]
    let matchedKeywords: (DisasterAlert) -> [IncludeKeyword]
    let onSwitchToRecent: () -> Void

    var body: some View {
        if bookmarkStore.isEmpty {
            emptyBookmarksView
        } else {
            bookmarksList
        }
    }

    private var emptyBookmarksView: some View {
        ContentUnavailableView {
            Label("보관한 안전 알림이 없습니다", systemImage: "bookmark")
        } description: {
            Text("중요한 재난문자 상세 화면이나 목록에서 북마크해두면 오프라인에서도 언제든 다시 확인할 수 있습니다.")
        } actions: {
            Button("최근 알림 보기", action: onSwitchToRecent)
                .buttonStyle(.bordered)
                .accessibilityIdentifier("switchToRecentAlertsButton")
        }
    }

    private var bookmarksList: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Label("오프라인 보관함", systemImage: "bookmark.fill")
                            .font(.subheadline.weight(.semibold))
                        Spacer()
                        Text("저장 \(bookmarkStore.count.formatted())건")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Text("기기에 저장된 중요 알림은 네트워크 연결이나 맞춤 필터 변경과 관계없이 언제든 열람할 수 있습니다.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 2)
            }

            Section("보관한 알림 (\(bookmarkStore.count.formatted())건)") {
                ForEach(bookmarkStore.bookmarks) { entry in
                    NavigationLink(value: entry.alert) {
                        AlertRowView(
                            alert: entry.alert,
                            matchedRegions: matchedRegions(entry.alert),
                            matchedKeywords: matchedKeywords(entry.alert),
                            isBookmarked: true
                        )
                    }
                    .alertSeverityRowBackground(entry.alert.severity)
                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                        Button(role: .destructive) {
                            bookmarkStore.removeBookmark(alertId: entry.id)
                        } label: {
                            Label("보관 해제", systemImage: "bookmark.slash")
                        }
                    }
                }
            }
        }
    }
}

struct FeedFilterSummaryRow: View {
    let displayedCount: Int
    let activeRegionSummary: String
    let keywordSummary: String
    let isEmergencyOverrideEnabled: Bool
    let sourceProgressText: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label("적용 중인 맞춤 필터", systemImage: "line.3.horizontal.decrease.circle")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text("표시 \(displayedCount.formatted())건")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Text(
                "지역: \(activeRegionSummary) · " +
                "키워드: \(keywordSummary) · " +
                "긴급알림: \(isEmergencyOverrideEnabled ? "켜짐" : "꺼짐")"
            )
            .font(.caption)
            .foregroundStyle(.secondary)

            Text(sourceProgressText)
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("feedPaginationProgressText")
        }
        .padding(.vertical, 2)
    }
}

struct FeedUnmatchedLoadedPagesRow: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("불러온 알림 중 맞춤 필터에 맞는 항목이 아직 없습니다.")
                .font(.subheadline.weight(.medium))
            Text("아래 '더 보기'로 이전 알림을 이어서 확인해보세요.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }
}
