import Foundation
import Observation

private enum SyncedDeviceRecord: Equatable {
    case registered(baseURL: URL, payload: DeviceRegistrationDTO)
    case unregistered(baseURL: URL, token: String)
}

@Observable
@MainActor
public final class PushNotificationManager {
    public private(set) var authorizationState: PushAuthorizationState = .notDetermined
    public private(set) var isCriticalAlertAuthorized = false
    public private(set) var deviceTokenHex: String?
    public private(set) var syncState: PushSyncState = .idle

    private let repository: any DeviceRegistrationRepositoryProtocol
    private let tokenStore: any DeviceTokenStoreProtocol
    private let notificationCenter: any UserNotificationCenterProtocol
    private let remoteRegistrar: any RemoteNotificationRegistrarProtocol
    private let environmentProvider: @Sendable () -> APNsEnvironment
    private let baseURLProvider: @Sendable () -> URL
    private let nowProvider: @Sendable () -> Date
    private let debounceNanoseconds: UInt64

    private var currentRule = AlertFilterRule()
    private var lastSyncedRecord: SyncedDeviceRecord?
    private var lastSyncedAt: Date?
    private var debouncedSyncTask: Task<Void, Never>?
    private var activeSyncSequence: UInt64 = 0

    public init(
        repository: any DeviceRegistrationRepositoryProtocol = RemoteDeviceRegistrationRepository(),
        tokenStore: any DeviceTokenStoreProtocol = UserDefaultsDeviceTokenStore(),
        notificationCenter: any UserNotificationCenterProtocol = SystemUserNotificationCenter(),
        remoteRegistrar: any RemoteNotificationRegistrarProtocol = SystemRemoteNotificationRegistrar(),
        environmentProvider: @escaping @Sendable () -> APNsEnvironment = { APNsEnvironmentDetector.detect() },
        baseURLProvider: @escaping @Sendable () -> URL = { APIConfiguration.currentBaseURL() },
        nowProvider: @escaping @Sendable () -> Date = { Date() },
        debounceNanoseconds: UInt64 = 350_000_000
    ) {
        self.repository = repository
        self.tokenStore = tokenStore
        self.notificationCenter = notificationCenter
        self.remoteRegistrar = remoteRegistrar
        self.environmentProvider = environmentProvider
        self.baseURLProvider = baseURLProvider
        self.nowProvider = nowProvider
        self.debounceNanoseconds = debounceNanoseconds
        self.deviceTokenHex = tokenStore.loadToken()
    }

    public var currentAPNsEnvironment: APNsEnvironment {
        environmentProvider()
    }

    public func prepareOnLaunchOrForeground(
        rule: AlertFilterRule,
        requestPermissionIfNotDetermined: Bool
    ) async {
        currentRule = rule
        applySimulatedTokenOverrideIfPresent()

        let snapshot = await refreshPermissionSnapshot()
        guard rule.isAlertEnabled else {
            await syncDisabledRule(force: false)
            return
        }

        switch snapshot.authorizationState {
        case .notDetermined:
            if requestPermissionIfNotDetermined {
                await requestPermissionAndRegister(rule: rule)
            }
        case .authorized:
            if deviceTokenHex == nil {
                syncState = .registering
            }
            remoteRegistrar.registerForRemoteNotifications()
            if deviceTokenHex != nil {
                await syncWithServer(rule: rule, force: false)
            }
        case .denied:
            await handlePermissionDenied()
        }
    }

    public func requestPermissionAndSync(rule: AlertFilterRule) async {
        debouncedSyncTask?.cancel()
        currentRule = rule
        await prepareOnLaunchOrForeground(rule: rule, requestPermissionIfNotDetermined: true)
        if rule.isAlertEnabled, authorizationState == .authorized, deviceTokenHex != nil {
            await syncWithServer(rule: rule, force: true)
        }
    }

    public func syncNow(rule: AlertFilterRule, force: Bool = true) async {
        debouncedSyncTask?.cancel()
        currentRule = rule
        applySimulatedTokenOverrideIfPresent()

        guard rule.isAlertEnabled else {
            await syncDisabledRule(force: force)
            return
        }

        let snapshot = await refreshPermissionSnapshot()
        switch snapshot.authorizationState {
        case .denied:
            await handlePermissionDenied()
        case .notDetermined:
            await requestPermissionAndRegister(rule: rule)
        case .authorized:
            if deviceTokenHex == nil {
                syncState = .registering
                remoteRegistrar.registerForRemoteNotifications()
            } else {
                await syncWithServer(rule: rule, force: force)
            }
        }
    }

    public func scheduleRuleSync(_ rule: AlertFilterRule) {
        currentRule = rule
        debouncedSyncTask?.cancel()
        let delay = debounceNanoseconds

        debouncedSyncTask = Task { @MainActor [weak self] in
            if delay > 0 {
                try? await Task.sleep(nanoseconds: delay)
            }
            guard !Task.isCancelled, let self else { return }

            let latestRule = self.currentRule
            if latestRule.isAlertEnabled && self.deviceTokenHex == nil {
                await self.prepareOnLaunchOrForeground(
                    rule: latestRule,
                    requestPermissionIfNotDetermined: true
                )
            } else {
                await self.syncWithServer(rule: latestRule, force: false)
            }
        }
    }

    public func handleDidRegisterForRemoteNotifications(deviceToken: Data) async {
        await handleDeviceTokenHex(APNsTokenFormatter.hexString(from: deviceToken))
    }

    public func handleDeviceTokenHex(_ rawHex: String) async {
        guard let normalizedToken = APNsTokenFormatter.normalizeHexToken(rawHex) else {
            syncState = .failed(message: DeviceRegistrationError.invalidToken.localizedDescription)
            return
        }

        let previousToken = deviceTokenHex
        deviceTokenHex = normalizedToken
        tokenStore.saveToken(normalizedToken)

        if let previousToken, previousToken != normalizedToken {
            lastSyncedRecord = nil
            try? await repository.unregisterDevice(token: previousToken)
        }

        await syncWithServer(rule: currentRule, force: false)
    }

    public func handleDidFailToRegisterForRemoteNotifications(error: Error) async {
        if deviceTokenHex != nil {
            await syncWithServer(rule: currentRule, force: false)
            return
        }

        if !currentRule.isAlertEnabled {
            syncState = .unregistered
        } else if authorizationState == .denied {
            syncState = .permissionDenied
        } else {
            syncState = .tokenUnavailable(detail: describeAPNsTokenError(error))
        }
    }
}

private extension PushNotificationManager {
    func refreshPermissionSnapshot() async -> NotificationPermissionSnapshot {
        let snapshot = await notificationCenter.fetchPermissionSnapshot()
        authorizationState = snapshot.authorizationState
        isCriticalAlertAuthorized = snapshot.isCriticalAlertAuthorized
        return snapshot
    }

    private func requestPermissionAndRegister(rule: AlertFilterRule) async {
        syncState = .registering
        let granted = (try? await notificationCenter.requestAuthorization()) ?? false
        let updatedSnapshot = await refreshPermissionSnapshot()

        guard granted || updatedSnapshot.authorizationState == .authorized else {
            syncState = .permissionDenied
            return
        }

        remoteRegistrar.registerForRemoteNotifications()
        if deviceTokenHex != nil {
            await syncWithServer(rule: rule, force: false)
        }
    }

    private func handlePermissionDenied() async {
        syncState = .permissionDenied
        lastSyncedRecord = nil
        if let existingToken = deviceTokenHex {
            try? await repository.unregisterDevice(token: existingToken)
        }
    }

    private func syncDisabledRule(force: Bool) async {
        guard deviceTokenHex != nil else {
            syncState = .unregistered
            return
        }
        await syncWithServer(rule: currentRule, force: force)
    }

    private func syncWithServer(rule: AlertFilterRule, force: Bool) async {
        let baseURL = baseURLProvider()
        guard rule.isAlertEnabled else {
            await performUnregister(baseURL: baseURL, force: force)
            return
        }
        guard authorizationState != .denied else {
            syncState = .permissionDenied
            return
        }
        guard let token = deviceTokenHex else { return }
        guard let payload = DeviceRegistrationPayloadBuilder.makeRegistrationDTO(
            rawToken: token,
            environment: environmentProvider(),
            rule: rule,
            isCriticalAlertAuthorized: isCriticalAlertAuthorized
        ) else {
            syncState = .failed(message: DeviceRegistrationError.invalidToken.localizedDescription)
            return
        }

        let targetRecord = SyncedDeviceRecord.registered(baseURL: baseURL, payload: payload)
        if !force, lastSyncedRecord == targetRecord {
            if case .registered = syncState {} else {
                syncState = .registered(syncedAt: lastSyncedAt ?? nowProvider())
            }
            return
        }

        await executeSync(
            operation: { [repository] in try await repository.registerDevice(payload) },
            onSuccess: { [weak self] in
                guard let self else { return }
                let syncedAt = self.nowProvider()
                self.lastSyncedAt = syncedAt
                self.lastSyncedRecord = targetRecord
                self.syncState = .registered(syncedAt: syncedAt)
            }
        )
    }

    private func performUnregister(baseURL: URL, force: Bool) async {
        guard let token = deviceTokenHex else {
            syncState = .unregistered
            return
        }

        let targetRecord = SyncedDeviceRecord.unregistered(baseURL: baseURL, token: token)
        if !force, lastSyncedRecord == targetRecord {
            syncState = .unregistered
            return
        }

        await executeSync(
            operation: { [repository] in try await repository.unregisterDevice(token: token) },
            onSuccess: { [weak self] in
                self?.lastSyncedRecord = targetRecord
                self?.syncState = .unregistered
            }
        )
    }

    private func executeSync(
        operation: () async throws -> Void,
        onSuccess: () -> Void
    ) async {
        activeSyncSequence &+= 1
        let sequence = activeSyncSequence
        syncState = .registering

        do {
            try await operation()
            guard sequence == activeSyncSequence else { return }
            onSuccess()
        } catch is CancellationError {
            return
        } catch {
            guard sequence == activeSyncSequence else { return }
            syncState = .failed(message: error.localizedDescription)
        }
    }

    private func applySimulatedTokenOverrideIfPresent() {
        #if DEBUG
        if let simulated = ProcessInfo.processInfo.environment["SIMULATED_APNS_DEVICE_TOKEN"],
           let normalized = APNsTokenFormatter.normalizeHexToken(simulated),
           deviceTokenHex != normalized {
            deviceTokenHex = normalized
            tokenStore.saveToken(normalized)
        }
        #endif
    }
}

private func describeAPNsTokenError(_ error: Error) -> String {
    #if targetEnvironment(simulator)
    let nsError = error as NSError
    if nsError.domain == NSCocoaErrorDomain && nsError.code == 3010 {
        return "iOS 시뮬레이터에서는 기본 APNs 토큰이 발급되지 않습니다. 실기기에서 실행하면 서버에 자동 등록됩니다."
    }
    return "시뮬레이터에서 APNs 토큰을 가져오지 못했습니다. 실기기 환경에서 자동 등록됩니다."
    #else
    return "APNs 기기 토큰을 발급받지 못했습니다. 네트워크 연결을 확인한 뒤 다시 시도해주세요."
    #endif
}
