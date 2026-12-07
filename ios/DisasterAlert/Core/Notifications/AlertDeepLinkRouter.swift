import Foundation
import Observation

/// 푸시 알림 탭 한 번에 해당하는 상세 화면 이동 요청. `NavigationPath`에 그대로 넣는 경로 값으로도 쓴다.
struct AlertDeepLinkRequest: Hashable, Identifiable, Sendable {
    let id: UUID
    let payload: PushAlertPayload

    init(id: UUID = UUID(), payload: PushAlertPayload) {
        self.id = id
        self.payload = payload
    }
}

/// 알림 탭(`userNotificationCenter(_:didReceive:)`)을 SwiftUI 화면 전환으로 넘겨주는 라우터.
///
/// 앱 델리게이트가 소유하므로 콜드 스타트로 화면이 그려지기 전에 탭 이벤트가 와도 요청을 보관했다가
/// 맞춤 알림 탭이 나타날 때 `consumePendingRequest()`로 한 번만 꺼내 처리한다.
@Observable
@MainActor
final class AlertDeepLinkRouter {
    /// 아직 맞춤 알림 탭이 처리하지 않은 요청.
    private(set) var pendingRequest: AlertDeepLinkRequest?
    /// 마지막으로 받은 요청 ID. 소비 후에도 유지되어 탭 전환 신호로 쓴다.
    private(set) var latestRequestID: UUID?

    func receive(_ payload: PushAlertPayload) {
        let request = AlertDeepLinkRequest(payload: payload)
        pendingRequest = request
        latestRequestID = request.id
    }

    func consumePendingRequest() -> AlertDeepLinkRequest? {
        guard let request = pendingRequest else {
            return nil
        }
        pendingRequest = nil
        return request
    }
}
