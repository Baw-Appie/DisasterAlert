import XCTest
@testable import DisasterAlert

private actor StubAlertDetailRepository: AlertRepositoryProtocol {
    enum DetailResult {
        case found(DisasterAlert)
        case notFound
        case failure(AlertRepositoryError)
    }

    private let detailResult: DetailResult
    private(set) var requestedDetailIds: [String] = []

    init(detailResult: DetailResult) {
        self.detailResult = detailResult
    }

    func fetchRecentAlerts(limit: Int, offset: Int, refresh: Bool) async throws -> AlertPage {
        AlertPage(alerts: [], totalCount: 0, offset: offset, limit: limit)
    }

    func searchAlerts(using query: AlertSearchQuery, limit: Int, offset: Int) async throws -> AlertPage {
        AlertPage(alerts: [], totalCount: 0, offset: offset, limit: limit)
    }

    func fetchAlertsByRegion(regionQuery: String, limit: Int, offset: Int) async throws -> AlertPage {
        AlertPage(alerts: [], totalCount: 0, offset: offset, limit: limit)
    }

    func fetchAlertDetail(id: String) async throws -> DisasterAlert? {
        requestedDetailIds.append(id)
        switch detailResult {
        case .found(let alert):
            return alert
        case .notFound:
            return nil
        case .failure(let error):
            throw error
        }
    }
}

private actor DetailRequestRecorder {
    private(set) var requestedPaths: [String] = []

    func record(_ request: URLRequest) {
        requestedPaths.append(request.url?.path ?? "")
    }
}

private struct DetailStubHTTPClient: HTTPDataFetching {
    let statusCode: Int
    let responseJSON: String
    let recorder: DetailRequestRecorder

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

final class RemoteAlertDetailTests: XCTestCase {
    private let baseURL = URL(string: "https://example.test") ?? URL(fileURLWithPath: "/")

    func testFetchAlertDetailDecodesSingleAlertResponse() async throws {
        let recorder = DetailRequestRecorder()
        let responseJSON = """
        {
          "alert": {
            "id": "20261204001",
            "category": "heavyRain",
            "rawCategoryName": "호우",
            "severity": "emergency",
            "message": "극한 호우로 즉시 대피 바랍니다. [강서구청]",
            "targetRegions": [
              { "code": "1150000000", "provinceName": "서울특별시", "districtName": "강서구", "neighborhoodName": null }
            ],
            "issuedAt": "2026-12-04T14:10:00+09:00",
            "senderName": "강서구청",
            "actionGuidelines": ["저지대 거주민은 즉시 대피하세요."]
          }
        }
        """
        let repository = RemoteAlertRepository(
            apiClient: APIClient(
                session: DetailStubHTTPClient(statusCode: 200, responseJSON: responseJSON, recorder: recorder),
                baseURLProvider: { [baseURL] in baseURL }
            )
        )

        let alert = try await repository.fetchAlertDetail(id: "20261204001")

        XCTAssertEqual(alert?.id, "20261204001")
        XCTAssertEqual(alert?.category, .heavyRain)
        XCTAssertEqual(alert?.severity, .emergency)
        XCTAssertEqual(alert?.targetRegions.first?.districtName, "강서구")
        XCTAssertEqual(alert?.actionGuidelines, ["저지대 거주민은 즉시 대피하세요."])
        let requestedPaths = await recorder.requestedPaths
        XCTAssertEqual(requestedPaths, ["/api/alerts/20261204001"])
    }

    func testFetchAlertDetailReturnsNilForNotFound() async throws {
        let recorder = DetailRequestRecorder()
        let repository = RemoteAlertRepository(
            apiClient: APIClient(
                session: DetailStubHTTPClient(
                    statusCode: 404,
                    responseJSON: #"{"error":"Not Found","message":"DisasterAlert \"1\" was not found"}"#,
                    recorder: recorder
                ),
                baseURLProvider: { [baseURL] in baseURL }
            )
        )

        let alert = try await repository.fetchAlertDetail(id: "1")

        XCTAssertNil(alert)
    }
}

final class PushAlertPayloadTests: XCTestCase {
    private let receivedAt = Date(timeIntervalSince1970: 1_796_000_000)

    func testParsesServerMetadataFromUserInfo() throws {
        let userInfo: [AnyHashable: Any] = [
            "aps": ["alert": ["title": "ignored"]],
            "data": [
                "dsstrSeId": "02",
                "type": "DISASTER",
                "dsstrSeNm": "호우",
                "smsTrsmSn": "20261204001",
                "bAddrCd": "11500, 11500, invalid, 36110",
                "fcmMessageId": "fcm-msg-1"
            ]
        ]

        let payload = try XCTUnwrap(
            PushAlertPayload(
                userInfo: userInfo,
                title: " [위급재난] 서울 강서구 극한 호우 대피 명령 ",
                body: "실제 대피 발령입니다.",
                receivedAt: receivedAt
            )
        )

        XCTAssertEqual(payload.alertId, "20261204001")
        XCTAssertEqual(payload.serverLookupId, "20261204001")
        XCTAssertEqual(payload.rawCategoryName, "호우")
        XCTAssertEqual(payload.regionCodes, ["11500", "36110"])
        XCTAssertEqual(payload.fcmMessageId, "fcm-msg-1")
        XCTAssertEqual(payload.title, "[위급재난] 서울 강서구 극한 호우 대피 명령")
        XCTAssertEqual(payload.inferredSeverity, .emergency)
        XCTAssertEqual(payload.receivedAt, receivedAt)
    }

    func testAcceptsNumericSerialNumber() throws {
        let userInfo: [AnyHashable: Any] = ["data": ["smsTrsmSn": NSNumber(value: 223_344)]]

        let payload = try XCTUnwrap(
            PushAlertPayload(userInfo: userInfo, title: "", body: "본문", receivedAt: receivedAt)
        )

        XCTAssertEqual(payload.alertId, "223344")
    }

    func testReturnsNilWhenDataObjectIsMissing() {
        let userInfo: [AnyHashable: Any] = ["aps": ["alert": ["title": "일반 알림"]]]

        XCTAssertNil(PushAlertPayload(userInfo: userInfo, title: "일반 알림", body: "", receivedAt: receivedAt))
    }

    func testServerLookupIdRejectsUnsafeOrTooLongIdentifiers() {
        let pathTraversal = PushAlertPayload(alertId: "../devices", title: "", body: "", receivedAt: receivedAt)
        let tooLong = PushAlertPayload(
            alertId: String(repeating: "1", count: 65),
            title: "",
            body: "",
            receivedAt: receivedAt
        )
        let missing = PushAlertPayload(alertId: nil, title: "", body: "", receivedAt: receivedAt)

        XCTAssertNil(pathTraversal.serverLookupId)
        XCTAssertNil(tooLong.serverLookupId)
        XCTAssertNil(missing.serverLookupId)
    }

    func testInfersSeverityFromTitleMarker() {
        func severity(for title: String) -> SeverityLevel {
            PushAlertPayload(alertId: nil, title: title, body: "", receivedAt: receivedAt).inferredSeverity
        }

        XCTAssertEqual(severity(for: "[긴급재난] 산불 확산"), .urgent)
        XCTAssertEqual(severity(for: "[안전안내] 교통 통제"), .safety)
        XCTAssertEqual(severity(for: "안내 문자"), .safety)
    }
}

final class PushAlertFallbackBuilderTests: XCTestCase {
    private let builder = PushAlertFallbackBuilder()
    private let receivedAt = Date(timeIntervalSince1970: 1_796_000_000)
    private let catalog = RegionCatalog(
        source: "test",
        provinces: [
            ProvinceNode(
                code: "1100000000",
                name: "서울특별시",
                districts: [DistrictNode(code: "1150000000", name: "강서구", neighborhoods: [])]
            ),
            ProvinceNode(
                code: "3600000000",
                name: "세종특별자치시",
                districts: [DistrictNode(code: "3611000000", name: "세종시", neighborhoods: [])]
            )
        ]
    )

    func testBuildsAlertFromPayloadWithResolvedRegions() {
        let payload = PushAlertPayload(
            alertId: "20261204001",
            rawCategoryName: "호우",
            regionCodes: ["11500", "36110", "99999"],
            fcmMessageId: "fcm-msg-1",
            title: "[위급재난] 서울 강서구 극한 호우 대피 명령",
            body: "[강서구청] 저지대 거주민은 즉시 대피 바랍니다.",
            receivedAt: receivedAt
        )

        let alert = builder.makeAlert(from: payload, regionCatalog: catalog)

        XCTAssertEqual(alert.id, "20261204001")
        XCTAssertEqual(alert.category, .heavyRain)
        XCTAssertEqual(alert.rawCategoryName, "호우")
        XCTAssertEqual(alert.severity, .emergency)
        XCTAssertEqual(alert.message, "[강서구청] 저지대 거주민은 즉시 대피 바랍니다.")
        XCTAssertEqual(alert.issuedAt, receivedAt)
        XCTAssertEqual(alert.senderName, "강서구청")
        XCTAssertEqual(alert.actionGuidelines, [])
        XCTAssertEqual(alert.targetRegions, [
            TargetRegion(code: "1150000000", provinceName: "서울특별시", districtName: "강서구"),
            TargetRegion(code: "3611000000", provinceName: "세종특별자치시", districtName: "세종시"),
            TargetRegion(code: "9999900000", provinceName: "지역 코드 99999")
        ])
    }

    func testFallsBackToTitleAndMessageBasedCategoryWhenBodyAndCategoryNameAreMissing() {
        let payload = PushAlertPayload(
            alertId: nil,
            fcmMessageId: "fcm-msg-2",
            title: "[긴급재난] 인근 야산 산불 확산 중",
            body: "",
            receivedAt: receivedAt
        )

        let alert = builder.makeAlert(from: payload, regionCatalog: nil)

        XCTAssertEqual(alert.id, "fcm-msg-2")
        XCTAssertEqual(alert.message, "[긴급재난] 인근 야산 산불 확산 중")
        XCTAssertEqual(alert.category, .forestFire)
        XCTAssertEqual(alert.severity, .urgent)
        XCTAssertEqual(alert.senderName, PushAlertFallbackBuilder.fallbackSenderName)
        XCTAssertEqual(alert.targetRegions, [])
    }

    func testSenderNameUsesSingleResolvedDistrictWhenMessageHasNoAgencyTag() {
        let payload = PushAlertPayload(
            alertId: "1",
            regionCodes: ["11500"],
            title: "[안전안내] 교통 통제",
            body: "[안내] 오늘 강서구 일대 도로 통제",
            receivedAt: receivedAt
        )

        let alert = builder.makeAlert(from: payload, regionCatalog: catalog)

        XCTAssertEqual(alert.senderName, "강서구")
        XCTAssertEqual(alert.category, .trafficControl)
    }
}

@MainActor
final class PushAlertDetailViewModelTests: XCTestCase {
    private let payload = PushAlertPayload(
        alertId: "20261204001",
        rawCategoryName: "호우",
        title: "[위급재난] 극한 호우",
        body: "즉시 대피 바랍니다.",
        receivedAt: Date(timeIntervalSince1970: 1_796_000_000)
    )

    func testReplacesFallbackWithServerDetail() async {
        let serverAlert = DisasterAlert(
            id: "20261204001",
            category: .heavyRain,
            severity: .emergency,
            message: "서버 상세 본문",
            targetRegions: [],
            issuedAt: Date(timeIntervalSince1970: 1_795_999_000),
            senderName: "행정안전부",
            actionGuidelines: ["즉시 대피"]
        )
        let repository = StubAlertDetailRepository(detailResult: .found(serverAlert))
        let viewModel = PushAlertDetailViewModel(payload: payload, alertRepository: repository, regionCatalog: nil)

        XCTAssertEqual(viewModel.source, .loadingServerDetail)
        XCTAssertEqual(viewModel.alert.message, "즉시 대피 바랍니다.")

        await viewModel.loadServerDetailIfNeeded()
        await viewModel.loadServerDetailIfNeeded()

        XCTAssertEqual(viewModel.source, .server)
        XCTAssertEqual(viewModel.alert, serverAlert)
        let requestedIds = await repository.requestedDetailIds
        XCTAssertEqual(requestedIds, ["20261204001"])
    }

    func testKeepsPayloadFallbackWhenServerHasNoMatchingAlert() async {
        let repository = StubAlertDetailRepository(detailResult: .notFound)
        let viewModel = PushAlertDetailViewModel(payload: payload, alertRepository: repository, regionCatalog: nil)

        await viewModel.loadServerDetailIfNeeded()

        XCTAssertEqual(viewModel.source, .pushPayloadFallback(reason: PushAlertDetailViewModel.notFoundReason))
        XCTAssertEqual(viewModel.alert.message, "즉시 대피 바랍니다.")
    }

    func testKeepsPayloadFallbackWhenNetworkFails() async {
        let repository = StubAlertDetailRepository(detailResult: .failure(.networkUnavailable))
        let viewModel = PushAlertDetailViewModel(payload: payload, alertRepository: repository, regionCatalog: nil)

        await viewModel.loadServerDetailIfNeeded()

        guard case .pushPayloadFallback(let reason) = viewModel.source else {
            return XCTFail("Expected push payload fallback, got \(viewModel.source)")
        }
        XCTAssertTrue(reason.contains("네트워크"))
        XCTAssertEqual(viewModel.alert.severity, .emergency)
    }

    func testSkipsServerLookupWhenSerialNumberIsMissing() async {
        let payloadWithoutId = PushAlertPayload(
            alertId: nil,
            fcmMessageId: "fcm-msg-3",
            title: "[안전안내] 안내",
            body: "본문",
            receivedAt: Date()
        )
        let repository = StubAlertDetailRepository(detailResult: .notFound)
        let viewModel = PushAlertDetailViewModel(
            payload: payloadWithoutId,
            alertRepository: repository,
            regionCatalog: nil
        )

        await viewModel.loadServerDetailIfNeeded()

        XCTAssertEqual(
            viewModel.source,
            .pushPayloadFallback(reason: PushAlertDetailViewModel.missingIdentifierReason)
        )
        let requestedIds = await repository.requestedDetailIds
        XCTAssertEqual(requestedIds, [])
    }
}

@MainActor
final class AlertDeepLinkRouterTests: XCTestCase {
    func testPendingRequestIsConsumedOnceWhileLatestRequestIDRemains() throws {
        let router = AlertDeepLinkRouter()
        let payload = PushAlertPayload(alertId: "1", title: "제목", body: "본문", receivedAt: Date())

        router.receive(payload)
        let requestID = try XCTUnwrap(router.latestRequestID)

        let consumed = router.consumePendingRequest()
        XCTAssertEqual(consumed?.id, requestID)
        XCTAssertEqual(consumed?.payload, payload)
        XCTAssertNil(router.pendingRequest)
        XCTAssertNil(router.consumePendingRequest())
        XCTAssertEqual(router.latestRequestID, requestID)
    }

    func testNewTapReplacesUnconsumedRequest() {
        let router = AlertDeepLinkRouter()
        router.receive(PushAlertPayload(alertId: "1", title: "", body: "첫 번째", receivedAt: Date()))
        router.receive(PushAlertPayload(alertId: "2", title: "", body: "두 번째", receivedAt: Date()))

        XCTAssertEqual(router.consumePendingRequest()?.payload.alertId, "2")
        XCTAssertNil(router.consumePendingRequest())
    }
}
