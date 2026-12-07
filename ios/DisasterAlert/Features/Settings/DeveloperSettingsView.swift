import SwiftUI

struct DeveloperSettingsView: View {
    @Bindable var settingsStore: SettingsStore
    var pushNotificationManager: PushNotificationManager
    private let userDefaults: UserDefaults

    @State private var serverURLInput: String
    @State private var serverStatusMessage: String?

    init(
        settingsStore: SettingsStore,
        pushNotificationManager: PushNotificationManager,
        userDefaults: UserDefaults = .standard
    ) {
        self.settingsStore = settingsStore
        self.pushNotificationManager = pushNotificationManager
        self.userDefaults = userDefaults
        self._serverURLInput = State(
            initialValue: APIConfiguration.currentBaseURL(userDefaults: userDefaults).absoluteString
        )
    }

    var body: some View {
        Form {
            Section {
                Toggle("개발자 모드 사용", isOn: $settingsStore.isDeveloperModeEnabled)
                    .accessibilityIdentifier("developerModeToggle")
            } header: {
                Text("디버그 옵션")
            } footer: {
                Text("활성화하면 푸시 알림(APNs) 연동 상태와 데이터 연동 서버 설정을 확인·변경할 수 있습니다.")
            }

            if settingsStore.isDeveloperModeEnabled {
                PushRegistrationStatusSectionView(
                    settingsStore: settingsStore,
                    pushNotificationManager: pushNotificationManager
                )

                serverConfigurationSection
            }
        }
        .navigationTitle("개발자 모드")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: settingsStore.isDeveloperModeEnabled) { _, _ in
            serverURLInput = APIConfiguration.currentBaseURL(userDefaults: userDefaults).absoluteString
            serverStatusMessage = nil
            Task {
                await pushNotificationManager.syncNow(rule: settingsStore.rule, force: true)
            }
        }
    }

    private var serverConfigurationSection: some View {
        Section {
            TextField(APIConfiguration.defaultBaseURLString, text: $serverURLInput)
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .accessibilityIdentifier("serverURLTextField")

            HStack {
                Button("서버 주소 저장") {
                    saveServerAddress()
                }

                Spacer()

                Button("기본값 복원") {
                    restoreDefaultServerAddress()
                }
                .foregroundStyle(.secondary)
            }

            if let serverStatusMessage {
                Text(serverStatusMessage)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text("데이터 연동 서버")
        } footer: {
            Text(
                "재난문자 조회 및 알림 동기화에 사용하는 API 서버 주소입니다. " +
                "기본 서버는 \(APIConfiguration.defaultBaseURLString) 입니다."
            )
        }
    }

    private func saveServerAddress() {
        if APIConfiguration.saveCustomBaseURL(serverURLInput, userDefaults: userDefaults) {
            serverURLInput = APIConfiguration.currentBaseURL(userDefaults: userDefaults).absoluteString
            serverStatusMessage = "저장되었습니다. 목록 및 APNs 설정에 바로 반영됩니다."
            Task {
                await pushNotificationManager.syncNow(rule: settingsStore.rule, force: true)
            }
        } else {
            serverStatusMessage = "올바른 http:// 또는 https:// 주소를 입력해주세요."
        }
    }

    private func restoreDefaultServerAddress() {
        _ = APIConfiguration.saveCustomBaseURL("", userDefaults: userDefaults)
        serverURLInput = APIConfiguration.currentBaseURL(userDefaults: userDefaults).absoluteString
        serverStatusMessage = "기본 서버 주소로 복원되었습니다."
        Task {
            await pushNotificationManager.syncNow(rule: settingsStore.rule, force: true)
        }
    }
}
