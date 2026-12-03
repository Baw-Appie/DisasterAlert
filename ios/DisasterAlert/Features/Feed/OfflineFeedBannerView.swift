import SwiftUI

struct OfflineFeedBannerView: View {
    let status: OfflineFeedStatus
    let isRetrying: Bool
    let onRetry: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Image(systemName: "wifi.slash")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.orange)

                Text(
                    "마지막 동기화 \(AlertDateFormatter.listString(from: status.syncedAt)) · " +
                    "오프라인\u{00A0}보기"
                )
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.primary)
                .monospacedDigit()
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("offlineFeedBannerTitle")

                Spacer(minLength: 0)
            }

            HStack(alignment: .center, spacing: 12) {
                Text("서버와 연결할 수 없어 기기에 저장된 최근 알림 \(status.cachedAlertCount.formatted())건을 표시합니다.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                Spacer(minLength: 8)

                retryControl
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("offlineFeedBanner")
    }

    @ViewBuilder
    private var retryControl: some View {
        if isRetrying {
            HStack(spacing: 6) {
                ProgressView()
                    .controlSize(.small)
                Text("연결 중")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .fixedSize()
        } else {
            Button("다시 시도", action: onRetry)
                .buttonStyle(.bordered)
                .controlSize(.small)
                .fixedSize()
                .accessibilityIdentifier("offlineFeedRetryButton")
        }
    }
}
