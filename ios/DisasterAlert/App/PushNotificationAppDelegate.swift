import Foundation
import UIKit
import UserNotifications

@MainActor
final class PushNotificationAppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    private enum PendingRemoteTokenEvent {
        case token(Data)
        case failure(Error)
    }

    private weak var manager: PushNotificationManager?
    private var pendingEvent: PendingRemoteTokenEvent?

    func attach(manager: PushNotificationManager) {
        self.manager = manager
        guard let pendingEvent else {
            return
        }
        self.pendingEvent = nil

        Task { @MainActor in
            switch pendingEvent {
            case .token(let tokenData):
                await manager.handleDidRegisterForRemoteNotifications(deviceToken: tokenData)
            case .failure(let error):
                await manager.handleDidFailToRegisterForRemoteNotifications(error: error)
            }
        }
    }

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    func application(
        _ application: UIApplication,
        didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data
    ) {
        if let manager {
            Task { @MainActor in
                await manager.handleDidRegisterForRemoteNotifications(deviceToken: deviceToken)
            }
        } else {
            pendingEvent = .token(deviceToken)
        }
    }

    func application(
        _ application: UIApplication,
        didFailToRegisterForRemoteNotificationsWithError error: Error
    ) {
        if let manager {
            Task { @MainActor in
                await manager.handleDidFailToRegisterForRemoteNotifications(error: error)
            }
        } else {
            pendingEvent = .failure(error)
        }
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }
}
