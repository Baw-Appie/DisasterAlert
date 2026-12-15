import Foundation
import UIKit
import UserNotifications

public struct NotificationPermissionSnapshot: Equatable, Sendable {
    public let authorizationState: PushAuthorizationState
    public let isCriticalAlertAuthorized: Bool

    public init(
        authorizationState: PushAuthorizationState,
        isCriticalAlertAuthorized: Bool = false
    ) {
        self.authorizationState = authorizationState
        self.isCriticalAlertAuthorized = isCriticalAlertAuthorized
    }
}

public protocol UserNotificationCenterProtocol: Sendable {
    func fetchPermissionSnapshot() async -> NotificationPermissionSnapshot
    func requestAuthorization() async throws -> Bool
}

public struct SystemUserNotificationCenter: UserNotificationCenterProtocol {
    public init() {}

    public func fetchPermissionSnapshot() async -> NotificationPermissionSnapshot {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        let authState: PushAuthorizationState
        switch settings.authorizationStatus {
        case .notDetermined:
            authState = .notDetermined
        case .denied:
            authState = .denied
        case .authorized, .provisional, .ephemeral:
            authState = .authorized
        @unknown default:
            authState = .denied
        }

        let isCriticalEnabled = settings.criticalAlertSetting == .enabled
        return NotificationPermissionSnapshot(
            authorizationState: authState,
            isCriticalAlertAuthorized: isCriticalEnabled
        )
    }

    public func requestAuthorization() async throws -> Bool {
        try await UNUserNotificationCenter.current().requestAuthorization(
            options: [.alert, .sound, .badge, .criticalAlert]
        )
    }
}

public protocol RemoteNotificationRegistrarProtocol {
    @MainActor
    func registerForRemoteNotifications()
}

public struct SystemRemoteNotificationRegistrar: RemoteNotificationRegistrarProtocol {
    public init() {}

    @MainActor
    public func registerForRemoteNotifications() {
        UIApplication.shared.registerForRemoteNotifications()
    }
}
