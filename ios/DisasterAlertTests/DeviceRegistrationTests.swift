import XCTest
@testable import DisasterAlert

private actor HTTPRequestCapture {
    struct RecordedRequest: Sendable {
        let method: String?
        let url: URL?
        let contentType: String?
        let body: Data?
    }

    private(set) var requests: [RecordedRequest] = []

    func record(_ request: URLRequest) {
        requests.append(
            RecordedRequest(
                method: request.httpMethod,
                url: request.url,
                contentType: request.value(forHTTPHeaderField: "Content-Type"),
                body: request.httpBody
            )
        )
    }
}

private struct MockDeviceHTTPSession: HTTPDataFetching {
    let statusCode: Int
    let responseBody: String
    let capture: HTTPRequestCapture

    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        await capture.record(request)
        let url = request.url ?? URL(fileURLWithPath: "/")
        guard let response = HTTPURLResponse(
            url: url,
            statusCode: statusCode,
            httpVersion: "HTTP/1.1",
            headerFields: ["Content-Type": "application/json"]
        ) else {
            throw AlertRepositoryError.invalidResponse
        }
        return (Data(responseBody.utf8), response)
    }
}

final class DeviceRegistrationTests: XCTestCase {
    private static let validToken = String(repeating: "ab", count: 32)

    func testHexTokenFormattingAndValidation() {
        let tokenBytes = Data((0..<32).map { UInt8($0) })
        let formatted = APNsTokenFormatter.hexString(from: tokenBytes)
        XCTAssertEqual(formatted.count, 64)
        XCTAssertTrue(formatted.hasPrefix("00010203"))
        XCTAssertEqual(APNsTokenFormatter.normalizeHexToken(formatted.uppercased()), formatted)

        XCTAssertNil(APNsTokenFormatter.normalizeHexToken("0123"))
        XCTAssertNil(APNsTokenFormatter.normalizeHexToken(String(repeating: "a", count: 65)))
        XCTAssertNil(APNsTokenFormatter.normalizeHexToken(String(repeating: "zz", count: 32)))
    }

    func testMobileProvisionEnvironmentDetection() {
        let devProvision = Data(
            """
            BINARY_HEADER<?xml version="1.0" encoding="UTF-8"?>
            <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
            <plist version="1.0">
            <dict>
                <key>Entitlements</key>
                <dict>
                    <key>aps-environment</key>
                    <string>development</string>
                </dict>
            </dict>
            </plist>BINARY_FOOTER
            """.utf8
        )
        let prodProvision = Data(
            """
            CMS_PREFIX<?xml version="1.0" encoding="UTF-8"?>
            <plist version="1.0">
            <dict>
                <key>Entitlements</key>
                <dict>
                    <key>aps-environment</key>
                    <string>production</string>
                </dict>
            </dict>
            </plist>CMS_SUFFIX
            """.utf8
        )

        XCTAssertEqual(
            APNsEnvironmentDetector.detect(
                environmentVariables: [:],
                mobileProvisionData: devProvision,
                isDebugBuild: false
            ),
            .sandbox
        )
        XCTAssertEqual(
            APNsEnvironmentDetector.detect(
                environmentVariables: [:],
                mobileProvisionData: prodProvision,
                isDebugBuild: true
            ),
            .production
        )
        XCTAssertEqual(
            APNsEnvironmentDetector.detect(
                environmentVariables: ["DISASTER_ALERT_APNS_ENVIRONMENT": "sandbox"],
                mobileProvisionData: prodProvision,
                isDebugBuild: false
            ),
            .sandbox
        )
    }

    func testRegionCodeMappingDeduplicatesNeighborhoodsAndDefaultsToAllRegions() {
        XCTAssertEqual(DeviceRegistrationPayloadBuilder.resolveRegionCodes(from: []), ["00000"])

        let regions = [
            SubscribedRegion(
                code: "1168010100",
                provinceName: "서울특별시",
                districtName: "강남구",
                neighborhoodName: "역삼동"
            ),
            SubscribedRegion(
                code: "1168010300",
                provinceName: "서울특별시",
                districtName: "강남구",
                neighborhoodName: "개포동"
            ),
            SubscribedRegion(
                code: "3611025000",
                provinceName: "세종특별자치시",
                districtName: "세종시",
                neighborhoodName: "조치원읍"
            )
        ]
        XCTAssertEqual(
            DeviceRegistrationPayloadBuilder.resolveRegionCodes(from: regions),
            ["11680", "36110"]
        )

        let overLimitRegions = (10...50).map { index in
            SubscribedRegion(code: String(format: "%05d00000", index), provinceName: "테스트")
        }
        let cappedCodes = DeviceRegistrationPayloadBuilder.resolveRegionCodes(from: overLimitRegions)
        XCTAssertEqual(cappedCodes.count, 32)
    }

    func testKeywordFilterAndCriticalModeMappingMatchesServerContract() throws {
        let disabledWithSavedKeywords = AlertFilterRule(
            isEmergencyOverrideEnabled: true,
            keywordFilterMode: .disabled,
            includeKeywords: [IncludeKeyword(value: "호우")],
            excludeKeywords: [ExcludeKeyword(value: "훈련")]
        )
        let disabledDTO = try XCTUnwrap(
            DeviceRegistrationPayloadBuilder.makeRegistrationDTO(
                rawToken: Self.validToken,
                environment: .sandbox,
                rule: disabledWithSavedKeywords,
                isCriticalAlertAuthorized: false
            )
        )
        XCTAssertEqual(disabledDTO.keywordFilterMode, "none")
        XCTAssertNil(disabledDTO.includeKeywords)
        XCTAssertNil(disabledDTO.excludeKeywords)
        XCTAssertEqual(disabledDTO.alertMode, .normal)
        XCTAssertNil(disabledDTO.criticalVolume)
        XCTAssertTrue(disabledDTO.isEmergencyOverrideEnabled)

        let emptyBlockRule = AlertFilterRule(keywordFilterMode: .excludeMatching)
        let emptyBlockDTO = try XCTUnwrap(
            DeviceRegistrationPayloadBuilder.makeRegistrationDTO(
                rawToken: Self.validToken,
                environment: .sandbox,
                rule: emptyBlockRule
            )
        )
        XCTAssertEqual(emptyBlockDTO.keywordFilterMode, "none")
        XCTAssertNil(emptyBlockDTO.excludeKeywords)

        let combinedRule = AlertFilterRule(
            isEmergencyOverrideEnabled: true,
            keywordFilterMode: .includeAndExclude,
            includeKeywords: [IncludeKeyword(value: "침수"), IncludeKeyword(value: "화재")],
            excludeKeywords: [ExcludeKeyword(value: "훈련"), ExcludeKeyword(value: "ＴＥＳＴ"), ExcludeKeyword(value: "test")]
        )
        let criticalDTO = try XCTUnwrap(
            DeviceRegistrationPayloadBuilder.makeRegistrationDTO(
                rawToken: Self.validToken,
                environment: .production,
                rule: combinedRule,
                isCriticalAlertAuthorized: true
            )
        )
        XCTAssertEqual(criticalDTO.keywordFilterMode, "include_and_exclude")
        XCTAssertEqual(criticalDTO.includeKeywords, ["침수", "화재"])
        XCTAssertEqual(criticalDTO.excludeKeywords, ["훈련", "ＴＥＳＴ"])
        XCTAssertEqual(criticalDTO.alertMode, .critical)
        XCTAssertEqual(criticalDTO.criticalVolume, 1.0)
    }

    func testRemoteDeviceRegistrationRepositorySendsServerCompatibleRequests() async throws {
        let capture = HTTPRequestCapture()
        let session = MockDeviceHTTPSession(statusCode: 204, responseBody: "", capture: capture)
        let baseURL = try XCTUnwrap(URL(string: "http://127.0.0.1:3000"))
        let repository = RemoteDeviceRegistrationRepository(
            apiClient: APIClient(session: session, baseURLProvider: { baseURL })
        )

        let rule = AlertFilterRule(
            subscribedRegions: [
                SubscribedRegion(code: "1150000000", provinceName: "서울특별시", districtName: "강서구")
            ],
            isEmergencyOverrideEnabled: true,
            keywordFilterMode: .includeAndExclude,
            includeKeywords: [IncludeKeyword(value: "침수")],
            excludeKeywords: [ExcludeKeyword(value: "훈련")]
        )
        let dto = try XCTUnwrap(
            DeviceRegistrationPayloadBuilder.makeRegistrationDTO(
                rawToken: Self.validToken,
                environment: .sandbox,
                rule: rule
            )
        )

        try await repository.registerDevice(dto)
        try await repository.unregisterDevice(token: Self.validToken)

        let recorded = await capture.requests
        XCTAssertEqual(recorded.count, 2)
        XCTAssertEqual(recorded[0].method, "PUT")
        XCTAssertEqual(recorded[0].url?.path, "/v1/devices")
        XCTAssertEqual(recorded[0].contentType, "application/json")

        let putBodyData = try XCTUnwrap(recorded[0].body)
        let jsonObject = try XCTUnwrap(
            JSONSerialization.jsonObject(with: putBodyData) as? [String: Any]
        )
        let allowedServerKeys: Set<String> = [
            "token", "environment", "regionCodes", "alertMode", "soundName",
            "criticalVolume", "keywordFilterMode", "keywords",
            "includeKeywords", "excludeKeywords", "isEmergencyOverrideEnabled"
        ]
        XCTAssertTrue(Set(jsonObject.keys).isSubset(of: allowedServerKeys))
        XCTAssertEqual(jsonObject["regionCodes"] as? [String], ["11500"])
        XCTAssertEqual(jsonObject["keywordFilterMode"] as? String, "include_and_exclude")

        XCTAssertEqual(recorded[1].method, "DELETE")
        XCTAssertEqual(recorded[1].url?.path, "/v1/devices")
    }

    func testRemoteDeviceRegistrationRepositoryMapsErrorStatusCodes() async throws {
        let capture = HTTPRequestCapture()
        let baseURL = try XCTUnwrap(URL(string: "http://127.0.0.1:3000"))
        let rateLimitedSession = MockDeviceHTTPSession(
            statusCode: 429,
            responseBody: #"{"error":"Too Many Requests","message":"Rate limit exceeded"}"#,
            capture: capture
        )
        let repository = RemoteDeviceRegistrationRepository(
            apiClient: APIClient(session: rateLimitedSession, baseURLProvider: { baseURL })
        )

        do {
            try await repository.unregisterDevice(token: Self.validToken)
            XCTFail("Expected rateLimited error")
        } catch let error as DeviceRegistrationError {
            XCTAssertEqual(error, .rateLimited)
        }
    }
}
