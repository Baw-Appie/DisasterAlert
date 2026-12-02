import SwiftUI

enum AlertPaginationText {
    /// "전체 N건 중 M건 표시" 형식의 진행 문구.
    static func progress(loadedCount: Int, totalCount: Int, verb: String = "표시") -> String {
        "전체 \(totalCount.formatted())건 중 \(loadedCount.formatted())건 \(verb)"
    }
}

/// 목록 하단 페이지네이션 행.
///
/// List가 이 행을 표시(또는 스크롤 직전에 미리 준비)할 때 다음 페이지를 자동 요청한다(무한 스크롤).
/// 중복 요청은 `AlertPaginationController`가 막으며, 자동 로드 뒤에도 행이 보이거나 실패하면
/// "더 보기"·"다시 시도" 버튼으로 이어서 불러올 수 있다.
struct AlertPaginationFooter: View {
    let loadedCount: Int
    let totalCount: Int
    let hasMore: Bool
    let isLoadingMore: Bool
    let errorMessage: String?
    var progressVerb = "표시"
    var completionText = "재난문자를 모두 불러왔습니다"
    let onLoadMore: () -> Void

    var body: some View {
        content
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
            .onAppear {
                guard hasMore, !isLoadingMore, errorMessage == nil else { return }
                onLoadMore()
            }
    }

    @ViewBuilder
    private var content: some View {
        if isLoadingMore {
            HStack(spacing: 8) {
                ProgressView()
                Text("이전 재난문자를 더 불러오는 중입니다...")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
        } else if let errorMessage {
            VStack(spacing: 8) {
                Label("다음 목록을 불러오지 못했습니다", systemImage: "exclamationmark.triangle")
                    .font(.footnote.weight(.semibold))
                Text(errorMessage)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Button("다시 시도", action: onLoadMore)
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("paginationRetryButton")
            }
        } else if hasMore {
            Button(action: onLoadMore) {
                VStack(spacing: 2) {
                    Label("더 보기", systemImage: "chevron.down")
                        .font(.subheadline.weight(.semibold))
                    // 버튼 tint(파란색)를 물려받지 않도록 다른 보조 문구와 같은 시스템 회색을 명시한다.
                    Text(
                        AlertPaginationText.progress(
                            loadedCount: loadedCount,
                            totalCount: totalCount,
                            verb: progressVerb
                        )
                    )
                    .font(.caption)
                    .foregroundStyle(Color(uiColor: .secondaryLabel))
                }
                .frame(maxWidth: .infinity)
            }
            .accessibilityIdentifier("paginationLoadMoreButton")
        } else if loadedCount < totalCount {
            // 페이지를 넘기는 사이 새 재난문자가 등록되어 offset이 밀린 경우: 끝까지 확인했지만 최신 항목이 남아 있다.
            Text("목록 확인 중 새로 등록된 재난문자 \((totalCount - loadedCount).formatted())건은 새로고침하면 볼 수 있습니다.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        } else {
            Text("\(completionText) (총 \(totalCount.formatted())건)")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
    }
}
