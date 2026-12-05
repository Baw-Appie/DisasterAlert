import SwiftUI
import UIKit

struct PushRegistrationStatusSectionView: View {
    @Bindable var settingsStore: SettingsStore
    var pushNotificationManager: PushNotificationManager

    @Environment(\.openURL) private var openURL
    @State private var didCopyToken = false

    var body: some View {
        Section {
            statusContentRow
            if let token = pushNotificationManager.deviceTokenHex {
                tokenSummaryRow(token: token)
            }
        } header: {
            Text("푸시 알림(APNs) 연동")
        } footer: {
            Text("실시간 푸시는 알림지역·포함 우선 키워드·위급재난 예외 설정을 기준으로 서버(/v1/devices)에 동기화됩니다.")
        }
    }

    @ViewBuilder
    private var statusContentRow: some View {
        switch pushNotificationManager.syncState {
        case .registering:
            HStack(spacing: 10) {
                ProgressView()
                Text("서버에 기기 알림 설정을 동기화하는 중...")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .accessibilityIdentifier("apnsStatusRegistering")

        case .registered(let syncedAt):
            statusRow(
                iconName: "checkmark.circle.fill",
                iconColor: .green,
                title: "APNs 서버 등록 완료",
                subtitle: "환경: \(pushNotificationManager.currentAPNsEnvironment.displayName) · " +
                    "동기화 \(AlertDateFormatter.listString(from: syncedAt))",
                actionTitle: "다시 동기화",
                action: triggerManualSync
            )
            .accessibilityIdentifier("apnsStatusRegistered")

        case .unregistered:
            statusRow(
                iconName: "bell.slash.fill",
                iconColor: .secondary,
                title: "푸시 알림 수신 해제됨",
                subtitle: "재난알림받기를 켜면 서버에 기기가 다시 등록됩니다."
            )
            .accessibilityIdentifier("apnsStatusUnregistered")

        case .permissionDenied:
            statusRow(
                iconName: "exclamationmark.triangle.fill",
                iconColor: .orange,
                title: "기기 알림 권한이 꺼져 있습니다",
                subtitle: "실시간 재난 푸시를 받으려면 iOS 설정에서 알림을 허용해주세요.",
                actionTitle: "시스템 알림 설정 열기",
                action: openSystemNotificationSettings
            )
            .accessibilityIdentifier("apnsStatusPermissionDenied")

        case .tokenUnavailable(let detail):
            statusRow(
                iconName: "iphone.radiowaves.left.and.right",
                iconColor: .secondary,
                title: "APNs 토큰 대기 중",
                subtitle: detail,
                actionTitle: "다시 시도",
                action: triggerManualSync
            )
            .accessibilityIdentifier("apnsStatusTokenUnavailable")

        case .failed(let message):
            statusRow(
                iconName: "wifi.exclamationmark",
                iconColor: .red,
                title: "서버 등록 동기화 실패",
                subtitle: message,
                actionTitle: "다시 시도",
                action: triggerManualSync
            )
            .accessibilityIdentifier("apnsStatusFailed")

        case .idle:
            statusRow(
                iconName: "bell.badge",
                iconColor: .secondary,
                title: "푸시 알림 등록 전",
                subtitle: "알림 권한을 확인하고 현재 맞춤 설정을 서버에 등록합니다.",
                actionTitle: "푸시 알림 등록",
                action: triggerPermissionAndSync
            )
            .accessibilityIdentifier("apnsStatusIdle")
        }
    }

    private func statusRow(
        iconName: String,
        iconColor: Color,
        title: String,
        subtitle: String,
        actionTitle: String? = nil,
        action: (() -> Void)? = nil
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: iconName)
                    .foregroundStyle(iconColor)
                    .padding(.top, 2)

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .font(.footnote.weight(.medium))
            }
        }
        .padding(.vertical, 2)
    }

    private func tokenSummaryRow(token: String) -> some View {
        let maskedToken = "\(token.prefix(8))…\(token.suffix(8))"
        return HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("APNs 기기 토큰")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(maskedToken)
                    .font(.caption.monospaced())
            }

            Spacer()

            Button(didCopyToken ? "복사됨" : "토큰 복사") {
                UIPasteboard.general.string = token
                didCopyToken = true
            }
            .font(.caption)
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
    }

    private func triggerManualSync() {
        Task {
            await pushNotificationManager.syncNow(rule: settingsStore.rule, force: true)
        }
    }

    private func triggerPermissionAndSync() {
        Task {
            await pushNotificationManager.requestPermissionAndSync(rule: settingsStore.rule)
        }
    }

    private func openSystemNotificationSettings() {
        guard let settingsURL = URL(string: UIApplication.openSettingsURLString) else {
            return
        }
        openURL(settingsURL)
    }
}
