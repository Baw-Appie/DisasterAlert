import XCTest
@testable import DisasterAlert

final class SubscribedRegionAliasTests: XCTestCase {
    func testAliasNormalizationPresetsAndLabels() {
        XCTAssertEqual(
            SubscribedRegion.presetAliases,
            ["우리 집", "부모님 댁", "직장", "학교"]
        )

        let whitespaceAliasRegion = SubscribedRegion(
            code: "1168010100",
            provinceName: "서울특별시",
            districtName: "강남구",
            neighborhoodName: "역삼동",
            alias: "   \n  "
        )
        XCTAssertNil(whitespaceAliasRegion.alias)
        XCTAssertEqual(whitespaceAliasRegion.lifestyleLabel, "강남구 역삼동")
        XCTAssertEqual(whitespaceAliasRegion.summaryDisplayName, "서울특별시 강남구 역삼동")

        let homeRegion = whitespaceAliasRegion.updatingAlias("  우리 집 ")
        XCTAssertEqual(homeRegion.alias, "우리 집")
        XCTAssertEqual(homeRegion.lifestyleLabel, "우리 집")
        XCTAssertEqual(homeRegion.summaryDisplayName, "우리 집 (강남구 역삼동)")
        XCTAssertEqual(homeRegion.symbolName, "house.fill")

        let overlongAlias = String(repeating: "가", count: 30)
        let cappedRegion = homeRegion.updatingAlias(overlongAlias)
        XCTAssertEqual(cappedRegion.alias?.count, SubscribedRegion.maxAliasLength)
    }

    func testDisambiguatedChipTitleSeparatesDuplicateAliasesOnlyWhenNeeded() {
        let paternalHome = SubscribedRegion(
            code: "3611025000",
            provinceName: "세종특별자치시",
            districtName: "세종시",
            neighborhoodName: "조치원읍",
            alias: "부모님 댁"
        )
        let maternalHome = SubscribedRegion(
            code: "2635010500",
            provinceName: "부산광역시",
            districtName: "해운대구",
            neighborhoodName: "우동",
            alias: "부모님 댁"
        )
        let myHome = SubscribedRegion(
            code: "1168010100",
            provinceName: "서울특별시",
            districtName: "강남구",
            neighborhoodName: "역삼동",
            alias: "우리 집"
        )

        let uniqueSet = [myHome, paternalHome]
        XCTAssertEqual(myHome.disambiguatedChipTitle(in: uniqueSet), "우리 집")
        XCTAssertEqual(paternalHome.disambiguatedChipTitle(in: uniqueSet), "부모님 댁")

        let duplicateSet = [myHome, paternalHome, maternalHome]
        XCTAssertEqual(myHome.disambiguatedChipTitle(in: duplicateSet), "우리 집")
        XCTAssertEqual(
            paternalHome.disambiguatedChipTitle(in: duplicateSet),
            "부모님 댁 · 세종시 조치원읍"
        )
        XCTAssertEqual(
            maternalHome.disambiguatedChipTitle(in: duplicateSet),
            "부모님 댁 · 해운대구 우동"
        )
    }

    func testLegacyEncodedRuleWithoutAliasFieldDecodesCleanly() throws {
        let legacyJSON = """
        {
          "isAlertEnabled": true,
          "subscribedRegions": [
            {
              "code": "1168010100",
              "provinceName": "서울특별시",
              "districtName": "강남구",
              "neighborhoodName": "역삼동"
            }
          ],
          "isEmergencyOverrideEnabled": true,
          "keywordFilterMode": "disabled",
          "includeKeywords": [],
          "excludeKeywords": []
        }
        """
        let decoded = try JSONDecoder().decode(AlertFilterRule.self, from: Data(legacyJSON.utf8))
        XCTAssertEqual(decoded.subscribedRegions.count, 1)
        XCTAssertNil(decoded.subscribedRegions.first?.alias)
        XCTAssertEqual(decoded.subscribedRegions.first?.lifestyleLabel, "강남구 역삼동")
    }

    @MainActor
    func testSettingsStoreUpdatesAndPersistsRegionAlias() throws {
        let suiteName = "com.undefined.DisasterAlert.aliasStoreTest.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let repository = UserDefaultsSettingsRepository(userDefaults: defaults)
        let store = SettingsStore(repository: repository)
        store.addRegion(
            SubscribedRegion(
                code: "1168010100",
                provinceName: "서울특별시",
                districtName: "강남구",
                neighborhoodName: "역삼동",
                alias: "우리 집"
            )
        )
        XCTAssertEqual(store.regionSummaryText, "우리 집 (강남구 역삼동)")

        store.updateRegionAlias(code: "1168010100", alias: "직장")
        XCTAssertEqual(store.rule.subscribedRegions.first?.alias, "직장")

        let reloadedStore = SettingsStore(repository: repository)
        XCTAssertEqual(reloadedStore.rule.subscribedRegions.first?.alias, "직장")

        reloadedStore.updateRegionAlias(code: "1168010100", alias: "   ")
        XCTAssertNil(reloadedStore.rule.subscribedRegions.first?.alias)
    }
}

final class FeedLifestyleRegionFilterTests: XCTestCase {
    private var filterService: AlertFilterService!

    override func setUp() {
        super.setUp()
        filterService = AlertFilterService()
    }

    override func tearDown() {
        filterService = nil
        super.tearDown()
    }

    func testMatchedSubscribedRegionsPreservesOrderAndExcludesUnrelatedEmergencyOverride() {
        let home = SubscribedRegion(
            code: "1168010100",
            provinceName: "서울특별시",
            districtName: "강남구",
            neighborhoodName: "역삼동",
            alias: "우리 집"
        )
        let parentsHome = SubscribedRegion(
            code: "3611025000",
            provinceName: "세종특별자치시",
            districtName: "세종시",
            neighborhoodName: "조치원읍",
            alias: "부모님 댁"
        )
        let office = SubscribedRegion(
            code: "4111700000",
            provinceName: "경기도",
            districtName: "수원시 영통구",
            alias: "직장"
        )
        let subscriptions = [home, parentsHome, office]

        let seoulWideAlert = makeAlert(
            id: "SEOUL-1",
            severity: .safety,
            regions: [
                TargetRegion(code: "1168010100", provinceName: "서울특별시", districtName: "강남구", neighborhoodName: "역삼동"),
                TargetRegion(code: "1100000000", provinceName: "서울특별시")
            ]
        )
        XCTAssertEqual(
            filterService.matchedSubscribedRegions(for: seoulWideAlert, in: subscriptions),
            [home]
        )

        let suwonCityAlert = makeAlert(
            id: "SUWON-1",
            severity: .urgent,
            regions: [TargetRegion(code: "4111000000", provinceName: "경기도", districtName: "수원시")]
        )
        XCTAssertEqual(
            filterService.matchedSubscribedRegions(for: suwonCityAlert, in: subscriptions),
            [office]
        )

        let gyeongjuEmergencyAlert = makeAlert(
            id: "EQ-1",
            severity: .emergency,
            regions: [TargetRegion(code: "4713000000", provinceName: "경상북도", districtName: "경주시")]
        )
        XCTAssertTrue(
            filterService.matchedSubscribedRegions(for: gyeongjuEmergencyAlert, in: subscriptions).isEmpty,
            "위급재난 예외로만 표시된 타 지역 알림에는 생활권 배지가 잘못 붙지 않아야 합니다."
        )

        let nationwideAlert = makeAlert(id: "NATION-1", severity: .urgent, regions: [])
        XCTAssertEqual(
            filterService.matchedSubscribedRegions(for: nationwideAlert, in: subscriptions),
            subscriptions
        )
    }

    @MainActor
    func testFeedQuickFilterChipsSwitchBetweenAllAndIndividualLifestyleRegions() async {
        let viewModel = AlertFeedViewModel(alertRepository: SampleAlertRepository())
        await viewModel.loadAlerts()

        let home = SubscribedRegion(
            code: "1168010100",
            provinceName: "서울특별시",
            districtName: "강남구",
            neighborhoodName: "역삼동",
            alias: "우리 집"
        )
        let parentsHome = SubscribedRegion(
            code: "3611025000",
            provinceName: "세종특별자치시",
            districtName: "세종시",
            neighborhoodName: "조치원읍",
            alias: "부모님 댁"
        )
        let school = SubscribedRegion(
            code: "5011000000",
            provinceName: "제주특별자치도",
            districtName: "제주시",
            alias: "학교"
        )
        var rule = AlertFilterRule(
            isAlertEnabled: true,
            subscribedRegions: [home, parentsHome, school],
            isEmergencyOverrideEnabled: true,
            keywordFilterMode: .includeAndExclude,
            includeKeywords: [IncludeKeyword(value: "화재")],
            excludeKeywords: [ExcludeKeyword(value: "교통통제"), ExcludeKeyword(value: "훈련")]
        )

        // [전체]: 우리 집(화재 — 교통통제와 동시 매칭 시 포함 우선) + 부모님 댁(한파) + 위급재난 예외(지진)
        let allMatched = viewModel.filteredAlerts(using: rule)
        XCTAssertEqual(
            Set(allMatched.map(\.id)),
            Set(["MD101-2026-112608", "MD101-2026-112607", "MD101-2026-112403"])
        )

        // [우리 집] 원탭 전환
        viewModel.selectedRegionCode = home.code
        let homeAlerts = viewModel.filteredAlerts(using: rule)
        XCTAssertEqual(homeAlerts.map(\.id), ["MD101-2026-112608"])
        XCTAssertEqual(
            viewModel.matchedRegions(for: homeAlerts[0], using: rule).map(\.lifestyleLabel),
            ["우리 집"]
        )

        // [부모님 댁] 원탭 전환
        viewModel.selectedRegionCode = parentsHome.code
        let parentsAlerts = viewModel.filteredAlerts(using: rule)
        XCTAssertEqual(parentsAlerts.map(\.id), ["MD101-2026-112403"])
        XCTAssertEqual(
            viewModel.matchedRegions(for: parentsAlerts[0], using: rule).map(\.lifestyleLabel),
            ["부모님 댁"]
        )

        // [학교] (일치 알림 0건인 생활권) 선택 시 전용 빈 상태 반환
        viewModel.selectedRegionCode = school.code
        let schoolAlerts = viewModel.filteredAlerts(using: rule)
        XCTAssertTrue(schoolAlerts.isEmpty)
        XCTAssertEqual(
            viewModel.viewState(for: schoolAlerts, rule: rule),
            .empty(reason: .noAlertsForSelectedRegion(regionLabel: "학교"))
        )

        // 선택된 관심 지역이 설정에서 삭제되면 자동으로 [전체]로 복귀
        rule.subscribedRegions.removeAll { $0.code == school.code }
        viewModel.syncSelectedRegionIfNeeded(with: rule)
        XCTAssertNil(viewModel.selectedRegionCode)
    }

    private func makeAlert(
        id: String,
        severity: SeverityLevel,
        regions: [TargetRegion]
    ) -> DisasterAlert {
        DisasterAlert(
            id: id,
            category: .fire,
            severity: severity,
            message: "테스트 알림 \(id)",
            targetRegions: regions,
            issuedAt: Date(timeIntervalSince1970: 1_796_000_000),
            senderName: "테스트기관"
        )
    }
}
