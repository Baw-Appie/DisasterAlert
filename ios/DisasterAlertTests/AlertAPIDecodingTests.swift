import XCTest
@testable import DisasterAlert

private struct StubHTTPClient: HTTPDataFetching {
    let statusCode: Int
    let responseJSON: String
    let recorder: RequestRecorder

    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        await recorder.record(request)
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

private actor RequestRecorder {
    private(set) var lastURL: URL?

    func record(_ request: URLRequest) {
        lastURL = request.url
    }
}

final class AlertAPIDecodingTests: XCTestCase {
    private static let sampleServerJSON = """
    {
      "alerts": [
        {
          "id": "270404",
          "category": "forestFire",
          "rawCategoryName": "산불",
          "severity": "urgent",
          "message": "(대피명령 발령) 03:09 금산리산70-1 산불 확산. 인근주민 즉시 대피. [강릉시]",
          "targetRegions": [
            {
              "code": "5115034000",
              "provinceName": "강원특별자치도",
              "districtName": "강릉시",
              "neighborhoodName": "성산면"
            }
          ],
          "issuedAt": "2026-12-01T04:01:30+09:00",
          "senderName": "강릉시",
          "actionGuidelines": [
            "산림 인접 지역 주민은 안내에 따라 지정 대피소로 신속히 이동하세요."
          ]
        },
        {
          "id": "270425",
          "category": "other",
          "rawCategoryName": "환경오염사고",
          "severity": "safety",
          "message": "암모니아 누출사고 발생. 창문 닫고 외출자제 바랍니다. [증평군]",
          "targetRegions": [
            {
              "code": "4374500000",
              "provinceName": "충청북도",
              "districtName": "증평군",
              "neighborhoodName": null
            }
          ],
          "issuedAt": "2026-12-02T07:05:41+09:00",
          "senderName": "증평군",
          "actionGuidelines": []
        }
      ],
      "totalCount": 2,
      "limit": 100,
      "offset": 0,
      "syncedAt": "2026-12-02T04:55:00.000Z"
    }
    """

    func testRemoteAlertRepositoryDecodesServerResponse() async throws {
        let recorder = RequestRecorder()
        let stubSession = StubHTTPClient(
            statusCode: 200,
            responseJSON: Self.sampleServerJSON,
            recorder: recorder
        )
        let baseURL = try XCTUnwrap(URL(string: APIConfiguration.defaultBaseURLString))
        let apiClient = APIClient(session: stubSession, baseURLProvider: { baseURL })
        let repository = RemoteAlertRepository(apiClient: apiClient)

        let query = AlertSearchQuery(
            isDateRangeEnabled: true,
            startDate: Date(timeIntervalSince1970: 1_796_050_800),
            endDate: Date(timeIntervalSince1970: 1_796_137_200),
            selectedProvinceName: "강원특별자치도",
            selectedDistrictName: "강릉시",
            selectedCategory: .forestFire,
            selectedSeverity: .urgent,
            keyword: "산불"
        )

        let alerts = try await repository.searchAlerts(using: query, limit: 50, offset: 0).alerts
        XCTAssertEqual(alerts.count, 2)
        XCTAssertEqual(alerts[0].id, "270404")
        XCTAssertEqual(alerts[0].category, .forestFire)
        XCTAssertEqual(alerts[0].severity, .urgent)
        XCTAssertEqual(alerts[0].senderName, "강릉시")
        XCTAssertEqual(alerts[1].categoryDetailText, "기타안전 (환경오염사고)")

        let recordedURL = await recorder.lastURL
        let urlString = try XCTUnwrap(recordedURL?.absoluteString)
        XCTAssertTrue(urlString.hasPrefix("https://disasteralert.appie.dev/api/alerts/search"))
        XCTAssertTrue(urlString.contains("category=forestFire"))
        XCTAssertTrue(urlString.contains("severity=urgent"))
    }

    func testRemoteAlertRepositorySendsPagingParametersForSearch() async throws {
        let pagedServerJSON = """
        {
          "alerts": [],
          "totalCount": 320,
          "limit": 50,
          "offset": 100,
          "syncedAt": null
        }
        """
        let recorder = RequestRecorder()
        let stubSession = StubHTTPClient(statusCode: 200, responseJSON: pagedServerJSON, recorder: recorder)
        let baseURL = try XCTUnwrap(URL(string: APIConfiguration.defaultBaseURLString))
        let repository = RemoteAlertRepository(
            apiClient: APIClient(session: stubSession, baseURLProvider: { baseURL })
        )

        let page = try await repository.searchAlerts(
            using: AlertSearchQuery(keyword: "호우"),
            limit: 50,
            offset: 100
        )
        XCTAssertEqual(page.totalCount, 320)
        XCTAssertEqual(page.offset, 100)
        XCTAssertEqual(page.limit, 50)

        let recordedSearchURL = await recorder.lastURL
        let searchURL = try XCTUnwrap(recordedSearchURL)
        let searchItems = try XCTUnwrap(URLComponents(url: searchURL, resolvingAgainstBaseURL: false)?.queryItems)
        XCTAssertEqual(searchURL.path, "/api/alerts/search")
        XCTAssertTrue(searchItems.contains(URLQueryItem(name: "limit", value: "50")))
        XCTAssertTrue(searchItems.contains(URLQueryItem(name: "offset", value: "100")))
        XCTAssertTrue(searchItems.contains(URLQueryItem(name: "keyword", value: "호우")))
    }

    func testRemoteAlertRepositorySendsPagingParametersForRecentAndRegionLists() async throws {
        let pagedServerJSON = """
        {
          "alerts": [],
          "totalCount": 1234,
          "limit": 100,
          "offset": 200,
          "syncedAt": null
        }
        """
        let recorder = RequestRecorder()
        let stubSession = StubHTTPClient(statusCode: 200, responseJSON: pagedServerJSON, recorder: recorder)
        let baseURL = try XCTUnwrap(URL(string: APIConfiguration.defaultBaseURLString))
        let repository = RemoteAlertRepository(
            apiClient: APIClient(session: stubSession, baseURLProvider: { baseURL })
        )

        let recentPage = try await repository.fetchRecentAlerts(limit: 100, offset: 200, refresh: false)
        XCTAssertEqual(recentPage.totalCount, 1234)
        XCTAssertEqual(recentPage.offset, 200)
        XCTAssertFalse(recentPage.hasMore)
        let recordedRecentURL = await recorder.lastURL
        let recentURL = try XCTUnwrap(recordedRecentURL)
        let recentItems = try XCTUnwrap(URLComponents(url: recentURL, resolvingAgainstBaseURL: false)?.queryItems)
        XCTAssertEqual(recentURL.path, "/api/alerts")
        XCTAssertTrue(recentItems.contains(URLQueryItem(name: "limit", value: "100")))
        XCTAssertTrue(recentItems.contains(URLQueryItem(name: "offset", value: "200")))
        XCTAssertFalse(recentItems.contains { $0.name == "refresh" })

        _ = try await repository.fetchAlertsByRegion(regionQuery: "서울특별시 강남구", limit: 9_999, offset: -5)
        let recordedRegionURL = await recorder.lastURL
        let regionURL = try XCTUnwrap(recordedRegionURL)
        let regionItems = try XCTUnwrap(URLComponents(url: regionURL, resolvingAgainstBaseURL: false)?.queryItems)
        XCTAssertTrue(regionItems.contains(URLQueryItem(name: "region", value: "서울특별시 강남구")))
        XCTAssertTrue(regionItems.contains(URLQueryItem(name: "limit", value: "500")))
        XCTAssertTrue(regionItems.contains(URLQueryItem(name: "offset", value: "0")))
    }

    func testRemoteAlertRepositoryMaps503And502ToFriendlyErrors() async {
        let recorder = RequestRecorder()
        let baseURL = URL(string: APIConfiguration.defaultBaseURLString) ?? URL(fileURLWithPath: "/")

        let unavailableSession = StubHTTPClient(
            statusCode: 503,
            responseJSON: #"{"error":"Service Unavailable","message":"Alert feed is temporarily unavailable"}"#,
            recorder: recorder
        )
        let unavailableRepo = RemoteAlertRepository(
            apiClient: APIClient(session: unavailableSession, baseURLProvider: { baseURL })
        )

        do {
            _ = try await unavailableRepo.fetchRecentAlerts()
            XCTFail("Expected 503 Service Unavailable to throw")
        } catch let error as AlertRepositoryError {
            XCTAssertEqual(
                error,
                .serviceUnavailable(detail: "Alert feed is temporarily unavailable")
            )
            XCTAssertEqual(
                error.localizedDescription,
                "현재 재난문자 서비스를 일시적으로 이용할 수 없습니다. 잠시 후 다시 시도해주세요."
            )
        } catch {
            XCTFail("Unexpected error type: \(error)")
        }
    }

    func testCityPrefixAndNationwideRegionMatchingInAlertFilterService() {
        let filterService = AlertFilterService()
        let suwonYeongtongSubscription = SubscribedRegion(
            code: "4111700000",
            provinceName: "경기도",
            districtName: "수원시 영통구"
        )
        let rule = AlertFilterRule(
            subscribedRegions: [suwonYeongtongSubscription],
            isEmergencyOverrideEnabled: false
        )

        let suwonCityWideAlert = DisasterAlert(
            id: "SUWON-1",
            category: .heavySnow,
            severity: .safety,
            message: "수원시 대설주의보 발효",
            targetRegions: [
                TargetRegion(code: "4111000000", provinceName: "경기도", districtName: "수원시")
            ],
            issuedAt: Date(),
            senderName: "경기도청"
        )

        let nationwideAlert = DisasterAlert(
            id: "NATION-1",
            category: .civilDefense,
            severity: .safety,
            message: "전국 민방위 안내",
            targetRegions: [],
            issuedAt: Date(),
            senderName: "행정안전부"
        )

        XCTAssertTrue(filterService.shouldDisplayAlert(suwonCityWideAlert, using: rule))
        XCTAssertTrue(filterService.shouldDisplayAlert(nationwideAlert, using: rule))
    }
}
