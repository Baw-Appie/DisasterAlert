import XCTest
@testable import DisasterAlert

private final class InMemoryDeviceTokenStore: DeviceTokenStoreProtocol {
    var storedToken: String?

    init(initialToken: String? = nil) {
        self.storedToken = initialToken
    }

    func loadToken() -> String? {
        storedToken
    }

    func saveToken(_ token: String?) {
        storedToken = token
    }
}

@MainActor
private final class SpyDeviceRegistrationRepository: DeviceRegistrationRepositoryProtocol {
    enum Call: Equatable {
        case register(DeviceRegistrationDTO)
        case unregister(String)
    }

    private(set) var calls: [Call] = []
    var nextError: Error?

    nonisolated func registerDevice(_ payload: DeviceRegistrationDTO) async throws {
        try await MainActor.run {
            if let error = nextError {
                nextError = nil
                throw error
            }
            calls.append(.register(payload))
        }
    }

    nonisolated func unregisterDevice(token: String) async throws {
        try await MainActor.run {
            if let error = nextError {
                nextError = nil
                throw error
            }
            calls.append(.unregister(token))
        }
    }
}

@MainActor
private final class StubUserNotificationCenter: UserNotificationCenterProtocol {
    var snapshot: NotificationPermissionSnapshot
    var requestAuthorizationResult = true
    private(set) var requestAuthorizationCallCount = 0

    init(snapshot: NotificationPermissionSnapshot) {
        self.snapshot = snapshot
    }

    nonisolated func fetchPermissionSnapshot() async -> NotificationPermissionSnapshot {
        await MainActor.run { snapshot }
    }

    nonisolated func requestAuthorization() async throws -> Bool {
        await MainActor.run {
            requestAuthorizationCallCount += 1
            if requestAuthorizationResult {
                snapshot = NotificationPermissionSnapshot(
                    authorizationState: .authorized,
                    isCriticalAlertAuthorized: snapshot.isCriticalAlertAuthorized
                )
            } else {
                snapshot = NotificationPermissionSnapshot(
                    authorizationState: .denied,
                    isCriticalAlertAuthorized: false
                )
            }
            return requestAuthorizationResult
        }
    }
}

@MainActor
private final class SpyRemoteRegistrar: RemoteNotificationRegistrarProtocol {
    private(set) var registerCallCount = 0

    func registerForRemoteNotifications() {
        registerCallCount += 1
    }
}

final class PushNotificationManagerTests: XCTestCase {
    private static let validTokenA = String(repeating: "ab", count: 32)
    private static let validTokenB = String(repeating: "cd", count: 32)

    @MainActor
    func testPushNotificationManagerLifecycleSyncAndTokenRotation() async throws {
        let spyRepo = SpyDeviceRegistrationRepository()
        let tokenStore = InMemoryDeviceTokenStore()
        let notificationCenter = StubUserNotificationCenter(
            snapshot: NotificationPermissionSnapshot(authorizationState: .notDetermined)
        )
        let remoteRegistrar = SpyRemoteRegistrar()
        let fixedNow = Date(timeIntervalSince1970: 1_796_450_000)
        var currentURL = try XCTUnwrap(URL(string: "http://127.0.0.1:3000"))

        let manager = PushNotificationManager(
            repository: spyRepo,
            tokenStore: tokenStore,
            notificationCenter: notificationCenter,
            remoteRegistrar: remoteRegistrar,
            environmentProvider: { .sandbox },
            baseURLProvider: { currentURL },
            nowProvider: { fixedNow },
            debounceNanoseconds: 0
        )

        var rule = AlertFilterRule()
        await manager.prepareOnLaunchOrForeground(rule: rule, requestPermissionIfNotDetermined: true)
        XCTAssertEqual(notificationCenter.requestAuthorizationCallCount, 1)
        XCTAssertEqual(remoteRegistrar.registerCallCount, 1)

        await manager.handleDeviceTokenHex(Self.validTokenA)
        XCTAssertEqual(manager.syncState, .registered(syncedAt: fixedNow))
        XCTAssertEqual(spyRepo.calls.count, 1)

        await manager.syncNow(rule: rule, force: false)
        XCTAssertEqual(spyRepo.calls.count, 1)

        await manager.handleDeviceTokenHex(Self.validTokenB)
        XCTAssertEqual(spyRepo.calls.count, 3)
        XCTAssertEqual(spyRepo.calls[1], .unregister(Self.validTokenA))

        currentURL = try XCTUnwrap(URL(string: "https://alerts.example.com"))
        await manager.syncNow(rule: rule, force: true)
        XCTAssertEqual(spyRepo.calls.count, 4)

        rule.isAlertEnabled = false
        await manager.syncNow(rule: rule, force: false)
        XCTAssertEqual(manager.syncState, .unregistered)
        XCTAssertEqual(spyRepo.calls.last, .unregister(Self.validTokenB))
    }

    @MainActor
    func testPermissionDeniedUnregistersExistingDeviceToken() async {
        let spyRepo = SpyDeviceRegistrationRepository()
        let tokenStore = InMemoryDeviceTokenStore(initialToken: Self.validTokenA)
        let notificationCenter = StubUserNotificationCenter(
            snapshot: NotificationPermissionSnapshot(authorizationState: .denied)
        )
        let remoteRegistrar = SpyRemoteRegistrar()

        let manager = PushNotificationManager(
            repository: spyRepo,
            tokenStore: tokenStore,
            notificationCenter: notificationCenter,
            remoteRegistrar: remoteRegistrar,
            environmentProvider: { .sandbox },
            baseURLProvider: { URL(fileURLWithPath: "/") },
            debounceNanoseconds: 0
        )

        await manager.prepareOnLaunchOrForeground(
            rule: AlertFilterRule(isAlertEnabled: true),
            requestPermissionIfNotDetermined: true
        )

        XCTAssertEqual(manager.syncState, .permissionDenied)
        XCTAssertEqual(spyRepo.calls, [.unregister(Self.validTokenA)])
        XCTAssertEqual(remoteRegistrar.registerCallCount, 0)
    }

    @MainActor
    func testSettingsStoreRuleChangesTriggerScheduledSync() async throws {
        let spyRepo = SpyDeviceRegistrationRepository()
        let tokenStore = InMemoryDeviceTokenStore(initialToken: Self.validTokenA)
        let notificationCenter = StubUserNotificationCenter(
            snapshot: NotificationPermissionSnapshot(authorizationState: .authorized)
        )
        let remoteRegistrar = SpyRemoteRegistrar()
        let testDefaults = try XCTUnwrap(UserDefaults(suiteName: "com.undefined.DisasterAlert.pushSyncTest"))
        testDefaults.removePersistentDomain(forName: "com.undefined.DisasterAlert.pushSyncTest")

        let settingsStore = SettingsStore(
            repository: UserDefaultsSettingsRepository(userDefaults: testDefaults)
        )
        let manager = PushNotificationManager(
            repository: spyRepo,
            tokenStore: tokenStore,
            notificationCenter: notificationCenter,
            remoteRegistrar: remoteRegistrar,
            environmentProvider: { .sandbox },
            baseURLProvider: { URL(fileURLWithPath: "/") },
            debounceNanoseconds: 0
        )
        settingsStore.onRuleChanged = { [weak manager] updatedRule in
            manager?.scheduleRuleSync(updatedRule)
        }

        settingsStore.addIncludeKeyword("지진")
        settingsStore.rule.keywordFilterMode = .includeOnly

        try await Task.sleep(nanoseconds: 50_000_000)

        guard case .register(let latestPayload) = spyRepo.calls.last else {
            XCTFail("Expected register call after SettingsStore mutation")
            return
        }
        XCTAssertEqual(latestPayload.keywordFilterMode, "allow")
        XCTAssertEqual(latestPayload.includeKeywords, ["지진"])
    }
}
