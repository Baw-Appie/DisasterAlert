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
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .list, .sound])
    }

    /// 사용자가 재난문자 알림을 탭하면 맞춤 알림 탭의 상세 화면으로 이동시킨다.
    ///
    /// `async` 브릿지 대신 완료 핸들러 시그니처를 사용해 UIKit 스냅샷·상태 복원 콜백이
    /// 반드시 메인 스레드에서 완료되도록 보장한다(콜드 스타트 푸시 탭 크래시 방지).
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        guard response.actionIdentifier == UNNotificationDefaultActionIdentifier else {
            completionHandler()
            return
        }
        let content = response.notification.request.content
        guard let payload = PushAlertPayload(
            userInfo: content.userInfo,
            title: content.title,
            body: content.body,
            receivedAt: response.notification.date
        ) else {
            completionHandler()
            return
        }
        if Thread.isMainThread {
            MainActor.assumeIsolated {
                routeNotificationTap(payload)
            }
            completionHandler()
        } else {
            DispatchQueue.main.async { [weak self] in
                MainActor.assumeIsolated {
                    self?.routeNotificationTap(payload)
                }
                completionHandler()
            }
        }
    }

    private func routeNotificationTap(_ payload: PushAlertPayload) {
        deepLinkRouter.receive(payload)
    }
}
