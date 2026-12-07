import XCTest
@testable import DisasterAlert

private actor ToggleableAlertRepository: AlertRepositoryProtocol {
    private var pagesByOffset: [Int: AlertPage]
    private var failureError: AlertRepositoryError?

    init(pagesByOffset: [Int: AlertPage], failureError: AlertRepositoryError? = nil) {
        self.pagesByOffset = pagesByOffset
        self.failureError = failureError
    }

    func setFailure(_ error: AlertRepositoryError?) {
        self.failureError = error
    }

    func setPages(_ updatedPages: [Int: AlertPage]) {
        self.pagesByOffset = updatedPages
    }

    func fetchRecentAlerts(limit: Int, offset: Int, refresh: Bool) async throws -> AlertPage {
        if let failureError {
            throw failureError
        }
        return pagesByOffset[offset] ?? AlertPage(alerts: [], totalCount: 0, offset: offset, limit: limit)
    }

    func searchAlerts(using query: AlertSearchQuery, limit: Int, offset: Int) async throws -> AlertPage {
        if let failureError {
            throw failureError
        }
        return AlertPage(alerts: [], totalCount: 0, offset: offset, limit: limit)
    }

    func fetchAlertsByRegion(regionQuery: String, limit: Int, offset: Int) async throws -> AlertPage {
        if let failureError {
            throw failureError
        }
        return AlertPage(alerts: [], totalCount: 0, offset: offset, limit: limit)
    }

    func fetchAlertDetail(id: String) async throws -> DisasterAlert? {
        if let failureError {
            throw failureError
        }
        return nil
    }
}

private struct FixedHTTPClient: HTTPDataFetching {
    let statusCode: Int
    let responseJSON: String

    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        let targetURL = request.url ?? URL(fileURLWithPath: "/")
        guard let httpResponse = HTTPURLResponse(
            url: targetURL,
            statusCode: statusCode,
            httpVersion: "HTTP/1.1",
            headerFields: ["Content-Type": "application/json"]
        ) else {
            throw AlertRepositoryError.invalidResponse
        }
        return (Data(responseJSON.utf8), httpResponse)
    }
}

final class AlertFeedCacheTests: XCTestCase {
    private var cacheDirectoryURL: URL!
    private var cacheFileURL: URL!

    override func setUpWithError() throws {
        try super.setUpWithError()
        let baseURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("DisasterAlertFeedCacheTests-\(UUID().uuidString)", isDirectory: true)
        cacheDirectoryURL = baseURL
        cacheFileURL = baseURL.appendingPathComponent("recent-feed-v1.json", isDirectory: false)
    }

    override func tearDownWithError() throws {
        if let cacheDirectoryURL {
            try? FileManager.default.removeItem(at: cacheDirectoryURL)
        }
        cacheDirectoryURL = nil
        cacheFileURL = nil
        try super.tearDownWithError()
    }

    func testFileAlertFeedCachePersistsAndReloadsSnapshotAcrossInstances() throws {
        let syncedDate = try XCTUnwrap(APIClient.parseISO8601Date("2026-12-03T00:42:15.250Z"))
        let sampleAlerts = Array(SampleAlertRepository.sampleAlerts.prefix(3))
        let writerCache = FileAlertFeedCache(fileURL: cacheFileURL)

        writerCache.saveSnapshot(
            CachedFeedSnapshot(alerts: sampleAlerts, syncedAt: syncedDate, totalCount: 25)
        )

        let readerCache = FileAlertFeedCache(fileURL: cacheFileURL)
        let loadedSnapshot = try XCTUnwrap(readerCache.loadSnapshot())
        XCTAssertEqual(loadedSnapshot.alerts, sampleAlerts)
        XCTAssertEqual(loadedSnapshot.syncedAt, syncedDate)
        XCTAssertEqual(loadedSnapshot.totalCount, 25)

        readerCache.clearSnapshot()
        XCTAssertNil(readerCache.loadSnapshot())
    }

    func testFileAlertFeedCacheHandlesCorruptedJSONGracefully() throws {
        try FileManager.default.createDirectory(at: cacheDirectoryURL, withIntermediateDirectories: true)
        try Data("{corrupted-json".utf8).write(to: cacheFileURL)

        let fileCache = FileAlertFeedCache(fileURL: cacheFileURL)
        XCTAssertNil(fileCache.loadSnapshot())

        let syncedDate = Date(timeIntervalSince1970: 1_796_256_000)
        let recoveryAlert = SampleAlertRepository.sampleAlerts[0]
        fileCache.saveSnapshot(CachedFeedSnapshot(alerts: [recoveryAlert], syncedAt: syncedDate))

        let recoveredSnapshot = try XCTUnwrap(fileCache.loadSnapshot())
        XCTAssertEqual(recoveredSnapshot.alerts, [recoveryAlert])
    }

    func testRemoteAlertRepositoryPersistsFirstPageSnapshotWithServerSyncedAt() async throws {
        let serverResponseJSON = """
        {
          "alerts": [
            {
              "id": "270501",
              "category": "heavySnow",
              "rawCategoryName": "대설",
              "severity": "safety",
              "message": "[서울특별시] 대설주의보 발효. 출근길 대중교통 이용 바랍니다.",
              "targetRegions": [
                {
                  "code": "1100000000",
                  "provinceName": "서울특별시",
                  "districtName": null,
                  "neighborhoodName": null
                }
              ],
              "issuedAt": "2026-12-03T07:30:00+09:00",
              "senderName": "서울특별시",
              "actionGuidelines": []
            }
          ],
          "totalCount": 14,
          "limit": 100,
          "offset": 0,
          "syncedAt": "2026-12-03T00:40:00.000Z"
        }
        """

        let fileCache = FileAlertFeedCache(fileURL: cacheFileURL)
        let baseURL = try XCTUnwrap(URL(string: "http://127.0.0.1:3000"))
        let apiClient = APIClient(
            session: FixedHTTPClient(statusCode: 200, responseJSON: serverResponseJSON),
            baseURLProvider: { baseURL }
        )
        let repository = RemoteAlertRepository(apiClient: apiClient, feedCache: fileCache)

        let firstPage = try await repository.fetchRecentAlerts(limit: 100, offset: 0, refresh: false)
        let expectedSyncedAt = try XCTUnwrap(APIClient.parseISO8601Date("2026-12-03T00:40:00.000Z"))
        XCTAssertEqual(firstPage.syncedAt, expectedSyncedAt)

        let cachedSnapshot = try XCTUnwrap(fileCache.loadSnapshot())
        XCTAssertEqual(cachedSnapshot.alerts.map(\.id), ["270501"])
        XCTAssertEqual(cachedSnapshot.syncedAt, expectedSyncedAt)
        XCTAssertEqual(cachedSnapshot.totalCount, 14)
    }

    @MainActor
    func testColdLaunchOfflineRestoresCachedAlertsAndAppliesFilterPolicy() async throws {
        let syncedDate = try XCTUnwrap(APIClient.parseISO8601Date("2026-12-03T00:30:00.000Z"))
        let sampleAlerts = Array(SampleAlertRepository.sampleAlerts.prefix(4))
        let fileCache = FileAlertFeedCache(fileURL: cacheFileURL)

        let onlinePage = AlertPage(
            alerts: sampleAlerts,
            totalCount: sampleAlerts.count,
            offset: 0,
            limit: 100,
            syncedAt: syncedDate
        )
        let onlineRepo = ToggleableAlertRepository(pagesByOffset: [0: onlinePage])
        let initialViewModel = AlertFeedViewModel(alertRepository: onlineRepo, feedCache: fileCache)

        await initialViewModel.loadAlerts()
        XCTAssertFalse(initialViewModel.isShowingOfflineCache)
        XCTAssertEqual(initialViewModel.allAlerts.count, 4)

        // 앱 재실행(새 ViewModel 인스턴스) 시 서버 연결 불가 상황 재현
        let offlineRepo = ToggleableAlertRepository(
            pagesByOffset: [:],
            failureError: .networkUnavailable
        )
        let relaunchedViewModel = AlertFeedViewModel(alertRepository: offlineRepo, feedCache: fileCache)

        await relaunchedViewModel.loadAlerts()

        XCTAssertTrue(relaunchedViewModel.isShowingOfflineCache)
        XCTAssertEqual(relaunchedViewModel.offlineStatus?.syncedAt, syncedDate)
        XCTAssertEqual(relaunchedViewModel.offlineStatus?.cachedAlertCount, 4)
        XCTAssertEqual(relaunchedViewModel.allAlerts.map(\.id), sampleAlerts.map(\.id))

        // 오프라인 보기 상태에서도 포함 키워드 우선(Include > Exclude) 정책이 그대로 동작해야 한다.
        let priorityRule = AlertFilterRule(
            isAlertEnabled: true,
            subscribedRegions: [],
            isEmergencyOverrideEnabled: false,
            keywordFilterMode: .includeAndExclude,
            includeKeywords: [IncludeKeyword(value: "화재")],
            excludeKeywords: [ExcludeKeyword(value: "교통통제")]
        )
        let filteredOfflineList = relaunchedViewModel.filteredAlerts(using: priorityRule)
        XCTAssertEqual(
            relaunchedViewModel.viewState(for: filteredOfflineList, rule: priorityRule),
            .loaded
        )
        XCTAssertTrue(filteredOfflineList.contains { $0.id == "MD101-2026-112608" })
        XCTAssertFalse(filteredOfflineList.contains { $0.id == "MD101-2026-112505" })
    }

    @MainActor
    func testColdLaunchOfflineWithoutSavedCacheShowsErrorState() async {
        let emptyCache = FileAlertFeedCache(fileURL: cacheFileURL)
        let offlineRepo = ToggleableAlertRepository(
            pagesByOffset: [:],
            failureError: .networkUnavailable
        )
        let viewModel = AlertFeedViewModel(alertRepository: offlineRepo, feedCache: emptyCache)
        let defaultRule = AlertFilterRule()

        await viewModel.loadAlerts()

        XCTAssertFalse(viewModel.isShowingOfflineCache)
        XCTAssertNil(viewModel.offlineStatus)
        let filteredList = viewModel.filteredAlerts(using: defaultRule)
        XCTAssertEqual(
            viewModel.viewState(for: filteredList, rule: defaultRule),
            .error(message: AlertRepositoryError.networkUnavailable.localizedDescription)
        )
    }

    @MainActor
    func testPullToRefreshFailurePreservesOriginalSyncTimestampAndRecoveryClearsBanner() async throws {
        let initialSyncDate = try XCTUnwrap(APIClient.parseISO8601Date("2026-12-03T00:15:00.000Z"))
        let recoveredSyncDate = try XCTUnwrap(APIClient.parseISO8601Date("2026-12-03T00:50:00.000Z"))
        let failedRetryClockDate = try XCTUnwrap(APIClient.parseISO8601Date("2026-12-03T00:45:00.000Z"))

        let firstAlert = SampleAlertRepository.sampleAlerts[0]
        let updatedAlerts = Array(SampleAlertRepository.sampleAlerts.prefix(2))
        let fileCache = FileAlertFeedCache(fileURL: cacheFileURL)

        let repository = ToggleableAlertRepository(
            pagesByOffset: [
                0: AlertPage(
                    alerts: [firstAlert],
                    totalCount: 1,
                    offset: 0,
                    limit: 100,
                    syncedAt: initialSyncDate
                )
            ]
        )
        let viewModel = AlertFeedViewModel(
            alertRepository: repository,
            feedCache: fileCache,
            nowProvider: { failedRetryClockDate }
        )

        await viewModel.loadAlerts()
        XCTAssertFalse(viewModel.isShowingOfflineCache)
        XCTAssertEqual(viewModel.lastSyncedAt, initialSyncDate)

        // 새로고침 실패 시 기존 목록과 최초 성공 동기화 시각을 유지하고 오프라인 배너를 띄운다.
        await repository.setFailure(.networkUnavailable)
        await viewModel.loadAlerts(forceRefresh: true)

        XCTAssertTrue(viewModel.isShowingOfflineCache)
        XCTAssertEqual(viewModel.offlineStatus?.syncedAt, initialSyncDate)
        XCTAssertEqual(viewModel.allAlerts, [firstAlert])

        // 서버 복구 후 다시 시도하면 오프라인 배너가 해제되고 최신 스냅샷으로 갱신된다.
        await repository.setFailure(nil)
        await repository.setPages([
            0: AlertPage(
                alerts: updatedAlerts,
                totalCount: 2,
                offset: 0,
                limit: 100,
                syncedAt: recoveredSyncDate
            )
        ])
        await viewModel.loadAlerts(forceRefresh: true)

        XCTAssertFalse(viewModel.isShowingOfflineCache)
        XCTAssertNil(viewModel.offlineStatus)
        XCTAssertEqual(viewModel.allAlerts, updatedAlerts)
        XCTAssertEqual(fileCache.loadSnapshot()?.syncedAt, recoveredSyncDate)
    }
}
