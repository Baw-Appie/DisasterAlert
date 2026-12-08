import SwiftUI

/// 푸시 알림 탭으로 연 재난문자 상세 화면.
///
/// 푸시 payload로 만든 내용을 즉시 보여주고, 서버 단건 조회(`smsTrsmSn`)에 성공하면 행동 요령·정확한 수신 지역이
/// 포함된 서버 상세로 교체한다. 조회에 실패하면 푸시 내용을 유지하고 상단에 출처를 안내한다.
struct PushAlertDetailView: View {
    @State private var viewModel: PushAlertDetailViewModel
    var bookmarkStore: AlertBookmarkStore
    private let matchedRegions: (DisasterAlert) -> [SubscribedRegion]
    private let matchedKeywords: (DisasterAlert) -> [IncludeKeyword]

    /// - Parameters:
    ///   - matchedRegions: 표시 중인 알림(폴백 또는 서버 상세)에 매칭되는 관심 지역. 피드와 같은 기준을 쓰도록 호출 측이 넘긴다.
    ///   - matchedKeywords: 표시 중인 알림에 매칭되는 포함 키워드.
    init(
        request: AlertDeepLinkRequest,
        alertRepository: AlertRepositoryProtocol,
        regionCatalogProvider: RegionCatalogProviding,
        bookmarkStore: AlertBookmarkStore? = nil,
        matchedRegions: @escaping (DisasterAlert) -> [SubscribedRegion] = { _ in [] },
        matchedKeywords: @escaping (DisasterAlert) -> [IncludeKeyword] = { _ in [] }
    ) {
        self.bookmarkStore = bookmarkStore ?? AlertBookmarkStore()
        self.matchedRegions = matchedRegions
        self.matchedKeywords = matchedKeywords
        self._viewModel = State(
            initialValue: PushAlertDetailViewModel(
                payload: request.payload,
                alertRepository: alertRepository,
                regionCatalog: try? regionCatalogProvider.loadCatalog()
            )
        )
    }

    var body: some View {
        AlertDetailView(
            alert: viewModel.alert,
            matchedRegions: matchedRegions(viewModel.alert),
            matchedKeywords: matchedKeywords(viewModel.alert),
            sourceNotice: sourceNotice,
            bookmarkStore: bookmarkStore
        )
        .task {
            await viewModel.loadServerDetailIfNeeded()
        }
    }

    private var sourceNotice: AlertDetailSourceNotice? {
        switch viewModel.source {
        case .loadingServerDetail:
            return AlertDetailSourceNotice(
                message: "푸시로 받은 내용을 먼저 표시하고 있습니다. 서버에서 상세 정보를 불러오는 중입니다.",
                isLoading: true
            )
        case .server:
            return nil
        case .pushPayloadFallback(let reason):
            return AlertDetailSourceNotice(message: reason, isLoading: false)
        }
    }
}
