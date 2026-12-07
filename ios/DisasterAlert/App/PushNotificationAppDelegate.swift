import Foundation
import UIKit
import UserNotifications

@MainActor
final class PushNotificationAppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    private enum PendingRemoteTokenEvent {
        case token(Data)
        case failure(Error)
    }

    /// 알림 탭을 화면 전환으로 넘기는 라우터. 델리게이트가 소유해 콜드 스타트 탭 이벤트도 보관한다.
    let deepLinkRouter = AlertDeepLinkRouter()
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

    /// 사용자가 재난문자 알림을 탭하면 맞춤 알림 탭의 상세 화면으로 이동시킨다.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        guard response.actionIdentifier == UNNotificationDefaultActionIdentifier else {
            return
        }
        let content = response.notification.request.content
        guard let payload = PushAlertPayload(
            userInfo: content.userInfo,
            title: content.title,
            body: content.body,
            receivedAt: response.notification.date
        ) else {
            return
        }
        await routeNotificationTap(payload)
    }

    private func routeNotificationTap(_ payload: PushAlertPayload) {
        deepLinkRouter.receive(payload)
    }
}
