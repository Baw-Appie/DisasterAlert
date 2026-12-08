import XCTest
@testable import DisasterAlert

final class AlertShareFormatterTests: XCTestCase {
    private func makeFixedAlert(
        category: DisasterCategory = .fire,
        rawCategoryName: String? = nil,
        severity: SeverityLevel = .urgent,
        targetRegions: [TargetRegion]? = nil,
        actionGuidelines: [String] = [
            "연기가 유입되지 않도록 창문을 즉시 닫아주세요.",
            "소방차 진입로 확보를 위해 우회 도로를 이용해주세요."
        ]
    ) -> DisasterAlert {
        var components = DateComponents()
        components.calendar = Calendar(identifier: .gregorian)
        components.timeZone = TimeZone(identifier: "Asia/Seoul")
        components.year = 2026
        components.month = 11
        components.day = 26
        components.hour = 13
        components.minute = 48
        components.second = 0
        let issuedAt = components.date ?? Date(timeIntervalSince1970: 1_795_668_480)

        let resolvedRegions = targetRegions ?? [
            TargetRegion(
                code: "3611025000",
                provinceName: "세종특별자치시",
                districtName: "세종시",
                neighborhoodName: "조치원읍"
            )
        ]

        return DisasterAlert(
            id: "MD101-2026-112608",
            category: category,
            severity: severity,
            message: "[세종특별자치시청] 조치원읍 인근 상가 화재 발생. 인근 주민은 안전에 유의 바랍니다.",
            targetRegions: resolvedRegions,
            issuedAt: issuedAt,
            senderName: "세종특별자치시청",
            actionGuidelines: actionGuidelines,
            rawCategoryName: rawCategoryName
        )
    }

    func testShareTextIncludesLifestyleAliasIssuedTimeRegionsBodyAndGuidelines() {
        let alert = makeFixedAlert()
        let parentsHome = SubscribedRegion(
            code: "3611025000",
            provinceName: "세종특별자치시",
            districtName: "세종시",
            neighborhoodName: "조치원읍",
            alias: "부모님 댁"
        )

        let shareText = AlertShareFormatter.shareText(for: alert, matchedRegions: [parentsHome])
        let expectedIssuedAt = AlertDateFormatter.detailString(from: alert.issuedAt)

        let expected = """
        [긴급재난 · 화재] (부모님 댁)
        발송 시각: \(expectedIssuedAt)
        대상 지역: 세종특별자치시 세종시 조치원읍

        [세종특별자치시청] 조치원읍 인근 상가 화재 발생. 인근 주민은 안전에 유의 바랍니다.

        행동 요령:
        • 연기가 유입되지 않도록 창문을 즉시 닫아주세요.
        • 소방차 진입로 확보를 위해 우회 도로를 이용해주세요.
        """
        XCTAssertEqual(shareText, expected)
    }

    func testHeaderAndRegionsHandleMultipleOrEmptyMatchesAndNationwideTarget() {
        let nationwideAlert = makeFixedAlert(
            category: .other,
            rawCategoryName: "산사태",
            severity: .emergency,
            targetRegions: [],
            actionGuidelines: []
        )

        XCTAssertEqual(
            AlertShareFormatter.headerLine(for: nationwideAlert, matchedRegions: []),
            "[위급재난 · 기타안전 (산사태)]"
        )

        let home = SubscribedRegion(
            code: "1168010100",
            provinceName: "서울특별시",
            districtName: "강남구",
            neighborhoodName: "역삼동",
            alias: "우리 집"
        )
        let paternalParents = SubscribedRegion(
            code: "3611025000",
            provinceName: "세종특별자치시",
            districtName: "세종시",
            neighborhoodName: "조치원읍",
            alias: "부모님 댁"
        )
        let maternalParents = SubscribedRegion(
            code: "2635010500",
            provinceName: "부산광역시",
            districtName: "해운대구",
            neighborhoodName: "우동",
            alias: "부모님 댁"
        )

        XCTAssertEqual(
            AlertShareFormatter.headerLine(
                for: nationwideAlert,
                matchedRegions: [home, paternalParents, maternalParents]
            ),
            "[위급재난 · 기타안전 (산사태)] (우리 집, 부모님 댁)"
        )

        let textWithoutGuidelines = AlertShareFormatter.shareText(
            for: nationwideAlert,
            matchedRegions: []
        )
        XCTAssertTrue(textWithoutGuidelines.contains("대상 지역: 전국"))
        XCTAssertFalse(textWithoutGuidelines.contains("행동 요령:"))
    }
}

final class AlertMessageLinkFormatterTests: XCTestCase {
    func testDetectsShelterURLsAndTrimsKoreanParticlesAndClosingParentheses() {
        let message = "[강서구청] 대피소 위치(https://safekorea.go.kr/shelter)를 확인하시고 " +
            "https://www.sejong.go.kr에서 추가 안내를 참고 바랍니다. (참고: https://example.com/map_(1))"

        let links = AlertMessageLinkFormatter.detectedLinks(in: message)
        XCTAssertEqual(links.count, 3)

        XCTAssertEqual(links[0].kind, .url)
        XCTAssertEqual(links[0].matchedText, "https://safekorea.go.kr/shelter")
        XCTAssertEqual(links[0].destinationURL.absoluteString, "https://safekorea.go.kr/shelter")

        XCTAssertEqual(links[1].kind, .url)
        XCTAssertEqual(links[1].matchedText, "https://www.sejong.go.kr")
        XCTAssertEqual(links[1].destinationURL.absoluteString, "https://www.sejong.go.kr")

        XCTAssertEqual(links[2].kind, .url)
        XCTAssertEqual(links[2].matchedText, "https://example.com/map_(1)")
        XCTAssertEqual(links[2].destinationURL.absoluteString, "https://example.com/map_(1)")

        let attributed = AlertMessageLinkFormatter.makeAttributedString(from: message)
        XCTAssertEqual(String(attributed.characters), message)

        let linkedRuns = attributed.runs.compactMap { run -> (String, URL)? in
            guard let link = run.link else { return nil }
            return (String(attributed[run.range].characters), link)
        }
        XCTAssertEqual(linkedRuns.map(\.0), [
            "https://safekorea.go.kr/shelter",
            "https://www.sejong.go.kr",
            "https://example.com/map_(1)"
        ])
    }

    func testDetectsKoreanPhoneNumbersAndEmergencyShortCodesInReportingContext() {
        let message = "[서울특별시청] 상가 화재 발생. 즉시 119 또는 112로 신고하시고, " +
            "민원 상담은 02-120, 세종시 재난상황실 044-300-4949, 대표안내 1588-3650, " +
            "질병관리청 콜센터(1339)로 문의 바랍니다."

        let links = AlertMessageLinkFormatter.detectedLinks(in: message)
        let detectedPairs = links.map { ($0.matchedText, $0.destinationURL.absoluteString) }

        XCTAssertEqual(detectedPairs.map(\.0), [
            "119",
            "112",
            "02-120",
            "044-300-4949",
            "1588-3650",
            "1339"
        ])
        XCTAssertEqual(detectedPairs.map(\.1), [
            "tel:119",
            "tel:112",
            "tel:02120",
            "tel:0443004949",
            "tel:15883650",
            "tel:1339"
        ])
    }

    func testIgnoresDatesTimesMeasurementsAddressesAndDocumentIdentifiers() {
        let message = "[기상청] 2026-11-26 오늘 13:45 역삼로 119번길 인근 규모 4.3 지진 및 시간당 110mm 호우. " +
            "대피 인원 119명, 120세대 확인 완료. 신고 접수 종료. 120번 국도 우회 바랍니다. (문서 MD101-2026-112608)"

        let links = AlertMessageLinkFormatter.detectedLinks(in: message)
        XCTAssertTrue(
            links.isEmpty,
            "날짜·시각·도로명·인원수·강수량·문서번호는 전화번호로 오탐지되지 않아야 합니다. 감지됨: \(links)"
        )
    }
}

final class AlertBookmarkStoreAndRepositoryTests: XCTestCase {
    private var tempDirectoryURL: URL!
    private var bookmarkFileURL: URL!

    override func setUpWithError() throws {
        try super.setUpWithError()
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("DisasterAlertBookmarkTests-\(UUID().uuidString)", isDirectory: true)
        tempDirectoryURL = directory
        bookmarkFileURL = directory.appendingPathComponent("bookmarked-alerts-v1.json", isDirectory: false)
    }

    override func tearDownWithError() throws {
        if let tempDirectoryURL {
            try? FileManager.default.removeItem(at: tempDirectoryURL)
        }
        tempDirectoryURL = nil
        bookmarkFileURL = nil
        try super.tearDownWithError()
    }

    func testFileBookmarkRepositoryPersistsAcrossInstancesAndRecoversFromCorruption() throws {
        try FileManager.default.createDirectory(at: tempDirectoryURL, withIntermediateDirectories: true)
        try Data("invalid-json".utf8).write(to: bookmarkFileURL)

        let initialRepo = FileAlertBookmarkRepository(fileURL: bookmarkFileURL)
        XCTAssertTrue(initialRepo.loadBookmarks().isEmpty)

        let firstAlert = SampleAlertRepository.sampleAlerts[0]
        let secondAlert = SampleAlertRepository.sampleAlerts[1]
        let olderDate = Date(timeIntervalSince1970: 1_796_000_000)
        let newerDate = Date(timeIntervalSince1970: 1_796_000_500)

        initialRepo.saveBookmarks([
            BookmarkedAlert(alert: firstAlert, bookmarkedAt: olderDate),
            BookmarkedAlert(alert: secondAlert, bookmarkedAt: newerDate)
        ])

        let reloadedRepo = FileAlertBookmarkRepository(fileURL: bookmarkFileURL)
        let loaded = reloadedRepo.loadBookmarks()
        XCTAssertEqual(loaded.map(\.id), [secondAlert.id, firstAlert.id])
        XCTAssertEqual(loaded[0].alert.actionGuidelines, secondAlert.actionGuidelines)
        XCTAssertEqual(loaded[1].alert.targetRegions, firstAlert.targetRegions)
    }

    @MainActor
    func testBookmarkStoreTogglesPersistsOfflineAndRefreshesUpgradedServerDetail() {
        let repository = FileAlertBookmarkRepository(fileURL: bookmarkFileURL)
        var currentClock = Date(timeIntervalSince1970: 1_796_100_000)
        let store = AlertBookmarkStore(
            repository: repository,
            nowProvider: { currentClock }
        )

        let fallbackPushAlert = DisasterAlert(
            id: "20261204001",
            category: .heavyRain,
            severity: .emergency,
            message: "[강서구청] 극한 호우 대피 바랍니다.",
            targetRegions: [],
            issuedAt: currentClock,
            senderName: "강서구청",
            actionGuidelines: []
        )

        XCTAssertFalse(store.isBookmarked(fallbackPushAlert))
        XCTAssertTrue(store.toggleBookmark(for: fallbackPushAlert))
        XCTAssertTrue(store.isBookmarked(alertId: "20261204001"))
        XCTAssertEqual(store.count, 1)

        // 서버 단건 조회 완료로 행동 요령과 수신 지역이 보강되면 보관 시각은 유지한 채 스냅샷만 최신화한다.
        currentClock = Date(timeIntervalSince1970: 1_796_100_999)
        let upgradedServerAlert = DisasterAlert(
            id: "20261204001",
            category: .heavyRain,
            severity: .emergency,
            message: "[강서구청] 극한 호우 대피 바랍니다. 대피소 https://safekorea.go.kr",
            targetRegions: [
                TargetRegion(code: "1150000000", provinceName: "서울특별시", districtName: "강서구")
            ],
            issuedAt: fallbackPushAlert.issuedAt,
            senderName: "강서구청",
            actionGuidelines: ["저지대·반지하 거주민은 즉시 대피소로 이동하세요."]
        )
        store.refreshAlertSnapshotIfBookmarked(upgradedServerAlert)

        // 오프라인 재실행(새 Store 인스턴스)에서도 최신화된 전문·행동 요령을 그대로 열람할 수 있어야 한다.
        let offlineRelaunchedStore = AlertBookmarkStore(repository: repository)
        XCTAssertEqual(offlineRelaunchedStore.count, 1)
        XCTAssertEqual(
            offlineRelaunchedStore.bookmarks.first?.bookmarkedAt,
            Date(timeIntervalSince1970: 1_796_100_000)
        )
        XCTAssertEqual(
            offlineRelaunchedStore.bookmarkedAlerts.first?.actionGuidelines,
            ["저지대·반지하 거주민은 즉시 대피소로 이동하세요."]
        )

        // 다시 토글하면 보관함에서 즉시 제거되고 디스크에도 반영된다.
        XCTAssertFalse(offlineRelaunchedStore.toggleBookmark(for: upgradedServerAlert))
        XCTAssertTrue(offlineRelaunchedStore.isEmpty)
        XCTAssertTrue(FileAlertBookmarkRepository(fileURL: bookmarkFileURL).loadBookmarks().isEmpty)
    }
}
