import Foundation
import Observation

/// 화면별 ViewModel이 공유하는 offset 기반 페이지 로더.
///
/// - 첫 페이지 조회(새로고침·새 검색) 시 요청 세대(`requestGeneration`)를 올려,
///   이전 조건으로 진행 중이던 응답이 늦게 도착해도 새 목록에 섞이지 않게 한다.
/// - 다음 페이지는 첫 페이지와 같은 조회 조건(`activeFetcher`)으로만 요청한다.
@Observable
@MainActor
final class AlertPaginationController {
    typealias PageFetcher = @Sendable (_ offset: Int, _ limit: Int) async throws -> AlertPage

    private(set) var state = AlertPaginationState()
    private(set) var isLoadingFirstPage = false
    private(set) var isLoadingMore = false
    private(set) var firstPageErrorMessage: String?
    private(set) var loadMoreErrorMessage: String?
    private(set) var hasLoadedFirstPage = false

    let pageSize: Int

    @ObservationIgnored private var activeFetcher: PageFetcher?
    @ObservationIgnored private var requestGeneration = 0

    init(pageSize: Int) {
        self.pageSize = AlertPageSize.clampedLimit(pageSize)
    }

    var alerts: [DisasterAlert] {
        state.alerts
    }

    var loadedCount: Int {
        state.loadedCount
    }

    var totalCount: Int {
        state.displayTotalCount
    }

    var hasMore: Bool {
        state.hasMore
    }

    /// 조회 조건으로 첫 페이지를 불러와 목록을 교체한다. 실패 시 기존 목록은 유지한다.
    func loadFirstPage(using fetcher: @escaping PageFetcher) async {
        requestGeneration += 1
        let generation = requestGeneration
        activeFetcher = fetcher
        isLoadingFirstPage = true
        isLoadingMore = false
        firstPageErrorMessage = nil
        loadMoreErrorMessage = nil

        do {
            let firstPage = try await fetcher(0, pageSize)
            guard generation == requestGeneration else { return }
            state.replace(with: firstPage)
            hasLoadedFirstPage = true
        } catch {
            guard generation == requestGeneration else { return }
            firstPageErrorMessage = error.localizedDescription
        }

        isLoadingFirstPage = false
    }

    /// 마지막 조회 조건으로 다음 페이지를 이어 불러온다. 이미 로드 중이거나 남은 페이지가 없으면 무시한다.
    func loadNextPage() async {
        guard let fetcher = activeFetcher,
              state.hasMore,
              !isLoadingFirstPage,
              !isLoadingMore else {
            return
        }

        let generation = requestGeneration
        isLoadingMore = true
        loadMoreErrorMessage = nil

        do {
            let nextPage = try await fetcher(state.nextOffset, pageSize)
            guard generation == requestGeneration else { return }
            state.append(nextPage)
        } catch {
            guard generation == requestGeneration else { return }
            loadMoreErrorMessage = error.localizedDescription
        }

        isLoadingMore = false
    }
}
