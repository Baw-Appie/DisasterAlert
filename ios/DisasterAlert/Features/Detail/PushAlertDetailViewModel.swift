import Foundation
import Observation

/// 푸시 알림 탭으로 연 상세 화면의 데이터 출처.
enum PushAlertDetailSource: Equatable {
    /// 서버 상세 조회 중. 그동안 푸시 내용으로 먼저 표시한다.
    case loadingServerDetail
    /// 서버 상세 조회 결과.
    case server
    /// 서버 조회에 실패해 푸시 내용으로 표시한다.
    case pushPayloadFallback(reason: String)
}

@Observable
@MainActor
final class PushAlertDetailViewModel {
    private(set) var alert: DisasterAlert
    private(set) var source: PushAlertDetailSource

    @ObservationIgnored private let payload: PushAlertPayload
    @ObservationIgnored private let alertRepository: AlertRepositoryProtocol
    @ObservationIgnored private var hasStartedLoading = false

    init(
        payload: PushAlertPayload,
        alertRepository: AlertRepositoryProtocol,
        regionCatalog: RegionCatalog?,
        fallbackBuilder: PushAlertFallbackBuilder = PushAlertFallbackBuilder()
    ) {
        self.payload = payload
        self.alertRepository = alertRepository
        self.alert = fallbackBuilder.makeAlert(from: payload, regionCatalog: regionCatalog)
        self.source = payload.serverLookupId == nil
            ? .pushPayloadFallback(reason: Self.missingIdentifierReason)
            : .loadingServerDetail
    }

    static let missingIdentifierReason = "알림에 재난문자 일련번호가 없어 푸시로 받은 내용만 표시합니다."
    static let notFoundReason = "서버에서 아직 이 재난문자를 찾을 수 없어 푸시로 받은 내용을 표시합니다."

    /// 화면 재진입(뒤로 갔다 다시 표시 등) 때 중복 조회하지 않도록 한 번만 서버 상세를 조회한다.
    func loadServerDetailIfNeeded() async {
        guard !hasStartedLoading, let lookupId = payload.serverLookupId else {
            return
        }
        hasStartedLoading = true

        do {
            if let serverAlert = try await alertRepository.fetchAlertDetail(id: lookupId) {
                alert = serverAlert
                source = .server
            } else {
                source = .pushPayloadFallback(reason: Self.notFoundReason)
            }
        } catch is CancellationError {
            hasStartedLoading = false
        } catch {
            // 화면을 벗어나 조회가 취소된 경우는 다음 표시 때 다시 조회한다.
            guard !Task.isCancelled else {
                hasStartedLoading = false
                return
            }
            let detail = error.localizedDescription
            source = .pushPayloadFallback(reason: "상세 정보를 불러오지 못해 푸시로 받은 내용을 표시합니다. \(detail)")
        }
    }
}
