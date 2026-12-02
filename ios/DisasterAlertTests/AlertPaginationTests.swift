import XCTest
@testable import DisasterAlert

private actor FetchGate {
    private var waitingContinuation: CheckedContinuation<Void, Never>?
    private var isOpen = false

    func wait() async {
        guard !isOpen else { return }
        await withCheckedContinuation { continuation in
            waitingContinuation = continuation
        }
    }

    func open() {
        isOpen = true
        waitingContinuation?.resume()
        waitingContinuation = nil
    }
}

private actor OffsetRecorder {
    private(set) var requestedOffsets: [Int] = []

    func record(_ offset: Int) {
        requestedOffsets.append(offset)
    }
}

private struct PageLoadFailure: LocalizedError {
    var errorDescription: String? { "추가 로드 실패" }
}

private func makeAlert(id: String) -> DisasterAlert {
    DisasterAlert(
        id: id,
        category: .fire,
        severity: .safety,
        message: "테스트 재난문자 \(id)",
        targetRegions: [TargetRegion(code: "1100000000", provinceName: "서울특별시")],
        issuedAt: Date(timeIntervalSince1970: 1_796_000_000),
        senderName: "테스트기관"
    )
}

private func makePage(ids: [String], totalCount: Int, offset: Int, limit: Int = 2) -> AlertPage {
    AlertPage(
        alerts: ids.map { makeAlert(id: $0) },
        totalCount: totalCount,
        offset: offset,
        limit: limit
    )
}

final class AlertPaginationStateTests: XCTestCase {
    func testAlertPageComputesNextOffsetAndHasMore() {
        let middlePage = makePage(ids: ["A", "B"], totalCount: 5, offset: 2)
        XCTAssertEqual(middlePage.nextOffset, 4)
        XCTAssertTrue(middlePage.hasMore)

        let lastPage = makePage(ids: ["E"], totalCount: 5, offset: 4)
        XCTAssertEqual(lastPage.nextOffset, 5)
        XCTAssertFalse(lastPage.hasMore)
    }

    func testEmptyPageEndsPaginationEvenIfTotalCountIsStale() {
        let emptyPage = makePage(ids: [], totalCount: 10, offset: 8)
        XCTAssertFalse(emptyPage.hasMore)
    }

    func testAppendDeduplicatesShiftedAlertsAndAdvancesByServerOffset() {
        var state = AlertPaginationState(firstPage: makePage(ids: ["A", "B"], totalCount: 5, offset: 0))

        // 페이지 조회 사이에 새 알림 1건이 유입되어 offset이 한 칸 밀린 상황: "B"가 다시 내려온다.
        state.append(makePage(ids: ["B", "C"], totalCount: 6, offset: 2))

        XCTAssertEqual(state.alerts.map(\.id), ["A", "B", "C"])
        XCTAssertEqual(state.loadedCount, 3)
        XCTAssertEqual(state.nextOffset, 4)
        XCTAssertEqual(state.totalCount, 6)
        XCTAssertTrue(state.hasMore)

        state.append(makePage(ids: ["D", "E"], totalCount: 6, offset: 4))
        XCTAssertFalse(state.hasMore)
        // 끝까지 넘겼지만 중간에 유입된 1건(맨 앞)은 아직 불러오지 않았으므로 전체 건수와 차이가 남는다.
        XCTAssertEqual(state.loadedCount, 5)
        XCTAssertEqual(state.displayTotalCount, 6)
    }

    func testReplaceResetsPreviouslyLoadedAlerts() {
        var state = AlertPaginationState(firstPage: makePage(ids: ["A", "B"], totalCount: 4, offset: 0))
        state.append(makePage(ids: ["C", "D"], totalCount: 4, offset: 2))
        XCTAssertFalse(state.hasMore)

        state.replace(with: makePage(ids: ["X"], totalCount: 3, offset: 0, limit: 1))

        XCTAssertEqual(state.alerts.map(\.id), ["X"])
        XCTAssertEqual(state.nextOffset, 1)
        XCTAssertTrue(state.hasMore)
    }

    func testDisplayTotalCountNeverFallsBelowLoadedCount() {
        var state = AlertPaginationState(firstPage: makePage(ids: ["A", "B"], totalCount: 4, offset: 0))
        state.append(makePage(ids: ["C"], totalCount: 2, offset: 2))

        XCTAssertEqual(state.loadedCount, 3)
        XCTAssertEqual(state.displayTotalCount, 3)
        XCTAssertFalse(state.hasMore)
    }

    func testClampedLimitStaysWithinServerBounds() {
        XCTAssertEqual(AlertPageSize.clampedLimit(0), 1)
        XCTAssertEqual(AlertPageSize.clampedLimit(50), 50)
        XCTAssertEqual(AlertPageSize.clampedLimit(10_000), 500)
    }
}

@MainActor
final class AlertPaginationControllerTests: XCTestCase {
    func testLoadsNextPagesWithIncreasingOffsetUntilExhausted() async {
        let controller = AlertPaginationController(pageSize: 3)
        let repository = SampleAlertRepository()
        let recorder = OffsetRecorder()
        let totalSampleCount = SampleAlertRepository.sampleAlerts.count

        await controller.loadFirstPage { offset, limit in
            await recorder.record(offset)
            return try await repository.fetchRecentAlerts(limit: limit, offset: offset, refresh: false)
        }
        XCTAssertEqual(controller.loadedCount, 3)
        XCTAssertEqual(controller.totalCount, totalSampleCount)
        XCTAssertTrue(controller.hasMore)

        while controller.hasMore {
            await controller.loadNextPage()
        }

        let requestedOffsets = await recorder.requestedOffsets
        XCTAssertEqual(requestedOffsets, Array(stride(from: 0, to: totalSampleCount, by: 3)))
        XCTAssertEqual(controller.alerts.map(\.id), SampleAlertRepository.sampleAlerts.map(\.id))
        XCTAssertNil(controller.loadMoreErrorMessage)
    }

    func testLoadNextPageIsIgnoredBeforeFirstPageAndAfterLastPage() async {
        let controller = AlertPaginationController(pageSize: 5)
        await controller.loadNextPage()
        XCTAssertEqual(controller.loadedCount, 0)

        await controller.loadFirstPage { offset, limit in
            makePage(ids: ["A"], totalCount: 1, offset: offset, limit: limit)
        }
        XCTAssertFalse(controller.hasMore)

        await controller.loadNextPage()
        XCTAssertEqual(controller.alerts.map(\.id), ["A"])
    }

    func testLoadMoreFailureKeepsLoadedAlertsAndAllowsRetry() async {
        let controller = AlertPaginationController(pageSize: 2)
        let failureGate = FailureSwitch()

        await controller.loadFirstPage { offset, limit in
            if offset > 0, await failureGate.shouldFail() {
                throw PageLoadFailure()
            }
            return makePage(
                ids: offset == 0 ? ["A", "B"] : ["C", "D"],
                totalCount: 4,
                offset: offset,
                limit: limit
            )
        }

        await controller.loadNextPage()
        XCTAssertEqual(controller.alerts.map(\.id), ["A", "B"])
        XCTAssertEqual(controller.loadMoreErrorMessage, "추가 로드 실패")
        XCTAssertNil(controller.firstPageErrorMessage)
        XCTAssertTrue(controller.hasMore)
        XCTAssertFalse(controller.isLoadingMore)

        await failureGate.disable()
        await controller.loadNextPage()
        XCTAssertEqual(controller.alerts.map(\.id), ["A", "B", "C", "D"])
        XCTAssertNil(controller.loadMoreErrorMessage)
        XCTAssertFalse(controller.hasMore)
    }

    func testStaleFirstPageResponseIsDiscardedAfterNewSearch() async {
        let controller = AlertPaginationController(pageSize: 2)
        let gate = FetchGate()

        let staleSearch = Task { @MainActor in
            await controller.loadFirstPage { offset, limit in
                await gate.wait()
                return makePage(ids: ["OLD-1"], totalCount: 1, offset: offset, limit: limit)
            }
        }
        while !controller.isLoadingFirstPage {
            await Task.yield()
        }

        await controller.loadFirstPage { offset, limit in
            makePage(ids: ["NEW-1", "NEW-2"], totalCount: 5, offset: offset, limit: limit)
        }
        await gate.open()
        let isStaleResultApplied = await staleSearch.value

        XCTAssertFalse(isStaleResultApplied)
        XCTAssertEqual(controller.alerts.map(\.id), ["NEW-1", "NEW-2"])
        XCTAssertEqual(controller.totalCount, 5)
        XCTAssertFalse(controller.isLoadingFirstPage)
    }

    func testCancelledFirstPageIsNotReportedAsError() async {
        let controller = AlertPaginationController(pageSize: 2)
        await controller.loadFirstPage { offset, limit in
            makePage(ids: offset == 0 ? ["A", "B"] : ["C", "D"], totalCount: 4, offset: offset, limit: limit)
        }
        let gate = FetchGate()

        // 당겨서 새로고침 도중 Task가 취소되어 URLSession 오류가 올라온 상황.
        let cancelledRefresh = Task { @MainActor in
            await controller.loadFirstPage { _, _ in
                await gate.wait()
                throw AlertRepositoryError.networkUnavailable
            }
        }
        while !controller.isLoadingFirstPage {
            await Task.yield()
        }
        cancelledRefresh.cancel()
        await gate.open()
        let isApplied = await cancelledRefresh.value

        XCTAssertFalse(isApplied)
        XCTAssertNil(controller.firstPageErrorMessage)
        XCTAssertFalse(controller.isLoadingFirstPage)
        XCTAssertEqual(controller.alerts.map(\.id), ["A", "B"])

        // 기존 조건으로 다음 페이지를 이어서 불러올 수 있어야 한다.
        await controller.loadNextPage()
        XCTAssertEqual(controller.loadedCount, 4)
    }

    func testFailedNewQueryKeepsPreviousFetcherForLoadMore() async {
        let controller = AlertPaginationController(pageSize: 2)
        await controller.loadFirstPage { offset, limit in
            makePage(
                ids: offset == 0 ? ["A", "B"] : ["C"],
                totalCount: 3,
                offset: offset,
                limit: limit
            )
        }

        await controller.loadFirstPage { _, _ in
            throw PageLoadFailure()
        }
        XCTAssertEqual(controller.firstPageErrorMessage, "추가 로드 실패")
        XCTAssertEqual(controller.alerts.map(\.id), ["A", "B"])

        // 실패한 새 조건이 아니라, 화면에 남아 있는 목록의 조건으로 이어서 불러온다.
        await controller.loadNextPage()
        XCTAssertEqual(controller.alerts.map(\.id), ["A", "B", "C"])
    }

    func testStaleNextPageIsNotAppendedAfterRefresh() async {
        let controller = AlertPaginationController(pageSize: 2)
        let gate = FetchGate()

        await controller.loadFirstPage { offset, limit in
            if offset > 0 {
                await gate.wait()
                return makePage(ids: ["OLD-3", "OLD-4"], totalCount: 6, offset: offset, limit: limit)
            }
            return makePage(ids: ["OLD-1", "OLD-2"], totalCount: 6, offset: offset, limit: limit)
        }

        let staleLoadMore = Task { @MainActor in
            await controller.loadNextPage()
        }
        while !controller.isLoadingMore {
            await Task.yield()
        }

        await controller.loadFirstPage { offset, limit in
            makePage(ids: ["NEW-1", "NEW-2"], totalCount: 3, offset: offset, limit: limit)
        }
        await gate.open()
        await staleLoadMore.value

        XCTAssertEqual(controller.alerts.map(\.id), ["NEW-1", "NEW-2"])
        XCTAssertEqual(controller.state.nextOffset, 2)
        XCTAssertFalse(controller.isLoadingMore)
    }

}

@MainActor
final class AlertListViewModelPaginationTests: XCTestCase {
    func testSearchLoadMoreUsesQuerySnapshotFromLastSearch() async {
        let viewModel = AlertSearchViewModel(
            alertRepository: SampleAlertRepository(),
            regionCatalogProvider: RegionCatalogRepository(),
            pageSize: 1
        )
        viewModel.query.selectedSeverity = .urgent
        await viewModel.executeSearch()
        let urgentAlertCount = SampleAlertRepository.sampleAlerts.filter { $0.severity == .urgent }.count
        XCTAssertGreaterThan(urgentAlertCount, 1)
        XCTAssertEqual(viewModel.pagination.totalCount, urgentAlertCount)
        XCTAssertEqual(viewModel.results.count, 1)

        // 검색 후 조건만 바꾸고 재검색하지 않은 채 추가 로드하면, 마지막 검색 조건을 그대로 이어간다.
        viewModel.query.selectedSeverity = .emergency
        while viewModel.pagination.hasMore {
            await viewModel.loadMoreResults()
        }
        XCTAssertEqual(viewModel.results.count, urgentAlertCount)
        XCTAssertTrue(viewModel.results.allSatisfy { $0.severity == .urgent })
    }

    func testFeedKeepsListVisibleWhenLoadedPageHasNoMatchesButMorePagesRemain() async {
        let viewModel = AlertFeedViewModel(alertRepository: SampleAlertRepository(), pageSize: 1)
        let unmatchedRule = AlertFilterRule(
            subscribedRegions: [
                SubscribedRegion(code: "5000000000", provinceName: "제주특별자치도")
            ],
            isEmergencyOverrideEnabled: false
        )
        XCTAssertEqual(viewModel.viewState(for: [], rule: unmatchedRule), .loading)

        await viewModel.loadAlerts()
        let firstPageMatches = viewModel.filteredAlerts(using: unmatchedRule)
        XCTAssertTrue(firstPageMatches.isEmpty)
        XCTAssertEqual(viewModel.viewState(for: firstPageMatches, rule: unmatchedRule), .loaded)

        while viewModel.pagination.hasMore {
            await viewModel.loadMoreAlerts()
        }
        let allMatches = viewModel.filteredAlerts(using: unmatchedRule)
        XCTAssertEqual(
            viewModel.viewState(for: allMatches, rule: unmatchedRule),
            .empty(reason: .noMatchingAlerts)
        )
    }
}

private actor FailureSwitch {
    private var isFailing = true

    func shouldFail() -> Bool {
        isFailing
    }

    func disable() {
        isFailing = false
    }
}
