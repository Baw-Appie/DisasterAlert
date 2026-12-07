import XCTest
@testable import DisasterAlert

final class APIConfigurationTests: XCTestCase {
    func testAPIConfigurationUsesProductionDefaultAndGatesCustomURLBehindDeveloperMode() throws {
        let suiteName = "com.undefined.DisasterAlert.apiConfigTest.\(UUID().uuidString)"
        let testDefaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer {
            testDefaults.removePersistentDomain(forName: suiteName)
        }

        XCTAssertEqual(APIConfiguration.defaultBaseURLString, "https://disasteralert.appie.dev")
        XCTAssertFalse(APIConfiguration.isDeveloperModeEnabled(userDefaults: testDefaults, environment: [:]))
        XCTAssertEqual(
            APIConfiguration.currentBaseURL(userDefaults: testDefaults, environment: [:]).absoluteString,
            "https://disasteralert.appie.dev"
        )

        XCTAssertTrue(
            APIConfiguration.saveCustomBaseURL("http://127.0.0.1:3000/", userDefaults: testDefaults)
        )
        XCTAssertEqual(
            APIConfiguration.currentBaseURL(userDefaults: testDefaults, environment: [:]).absoluteString,
            "https://disasteralert.appie.dev",
            "개발자 모드가 꺼져 있으면 저장된 커스텀 서버 주소 대신 기본 운영 서버를 사용해야 합니다."
        )

        APIConfiguration.setDeveloperModeEnabled(true, userDefaults: testDefaults)
        XCTAssertEqual(
            APIConfiguration.currentBaseURL(userDefaults: testDefaults, environment: [:]).absoluteString,
            "http://127.0.0.1:3000"
        )

        XCTAssertTrue(APIConfiguration.saveCustomBaseURL("", userDefaults: testDefaults))
        XCTAssertEqual(
            APIConfiguration.currentBaseURL(userDefaults: testDefaults, environment: [:]).absoluteString,
            "https://disasteralert.appie.dev"
        )
    }

    func testAPIConfigurationNormalizesTrailingSlashAndRejectsInvalidSchemes() throws {
        let suiteName = "com.undefined.DisasterAlert.apiNormalizeTest.\(UUID().uuidString)"
        let testDefaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer {
            testDefaults.removePersistentDomain(forName: suiteName)
        }

        APIConfiguration.setDeveloperModeEnabled(true, userDefaults: testDefaults)
        XCTAssertTrue(
            APIConfiguration.saveCustomBaseURL("https://disasteralert.appie.dev/", userDefaults: testDefaults)
        )
        XCTAssertEqual(
            APIConfiguration.currentBaseURL(userDefaults: testDefaults, environment: [:]).absoluteString,
            "https://disasteralert.appie.dev"
        )

        XCTAssertFalse(APIConfiguration.saveCustomBaseURL("ftp://example.com", userDefaults: testDefaults))
        XCTAssertFalse(APIConfiguration.saveCustomBaseURL("invalid-url", userDefaults: testDefaults))
    }

    @MainActor
    func testSettingsStorePersistsDeveloperModeToggle() throws {
        let suiteName = "com.undefined.DisasterAlert.devModeStoreTest.\(UUID().uuidString)"
        let testDefaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer {
            testDefaults.removePersistentDomain(forName: suiteName)
        }

        let repository = UserDefaultsSettingsRepository(userDefaults: testDefaults)
        let firstStore = SettingsStore(repository: repository)
        XCTAssertFalse(firstStore.isDeveloperModeEnabled)

        var callbackValues: [Bool] = []
        firstStore.onDeveloperModeChanged = { isEnabled in
            callbackValues.append(isEnabled)
        }
        firstStore.isDeveloperModeEnabled = true
        XCTAssertEqual(callbackValues, [true])

        let reloadedStore = SettingsStore(repository: UserDefaultsSettingsRepository(userDefaults: testDefaults))
        XCTAssertTrue(reloadedStore.isDeveloperModeEnabled)
    }
}
