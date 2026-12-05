import SwiftUI

struct SettingsView: View {
    @Bindable var settingsStore: SettingsStore
    var pushNotificationManager: PushNotificationManager
    let regionCatalogProvider: RegionCatalogProviding

    @State private var serverURLInput = APIConfiguration.currentBaseURL().absoluteString
    @State private var serverStatusMessage: String?

    var body: some View {
        Form {
            Section {
                Toggle("재난알림받기", isOn: $settingsStore.rule.isAlertEnabled)

                NavigationLink {
                    SubscribedRegionsView(
                        settingsStore: settingsStore,
                        regionCatalogProvider: regionCatalogProvider
                    )
                } label: {
                    HStack {
                        Text("알림지역")
                        Spacer()
                        Text(settingsStore.regionSummaryText)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            } header: {
                Text("알림 기본 설정")
            } footer: {
                Text("알림지역을 지정하지 않으면 전국의 안전 알림 기록을 표시합니다.")
            }

            Section {
                Toggle(
                    "긴급알림(Critical Alert) 사용하기",
                    isOn: $settingsStore.rule.isEmergencyOverrideEnabled
                )
            } header: {
                Text("긴급 알림 예외 설정")
            } footer: {
                Text("켜두면 위급재난(지진·민방위 등) 알림은 재난알림받기 해제, 알림지역, 제외 키워드 설정과 관계없이 항상 표시됩니다.")
            }

            Section {
                NavigationLink {
                    KeywordFilterSettingsView(settingsStore: settingsStore)
                } label: {
                    HStack {
                        Text("키워드 필터")
                        Spacer()
                        Text(settingsStore.rule.keywordFilterMode.shortSummary)
                            .foregroundStyle(.secondary)
                    }
                }
            } header: {
                Text("맞춤 필터")
            } footer: {
                Text("원하는 키워드만 받거나 불필요한 반복 키워드를 제외한 안전 알림만 모아볼 수 있습니다.")
            }

            PushRegistrationStatusSectionView(
                settingsStore: settingsStore,
                pushNotificationManager: pushNotificationManager
            )

            serverConfigurationSection
        }
        .navigationTitle("설정")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var serverConfigurationSection: some View {
        Section {
            TextField("http://127.0.0.1:3000", text: $serverURLInput)
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()

            HStack {
                Button("서버 주소 저장") {
                    if APIConfiguration.saveCustomBaseURL(serverURLInput) {
                        serverURLInput = APIConfiguration.currentBaseURL().absoluteString
                        serverStatusMessage = "저장되었습니다. 목록 및 APNs 설정에 바로 반영됩니다."
                        Task {
                            await pushNotificationManager.syncNow(rule: settingsStore.rule, force: true)
                        }
                    } else {
                        serverStatusMessage = "올바른 http:// 또는 https:// 주소를 입력해주세요."
                    }
                }

                Spacer()

                Button("기본값 복원") {
                    _ = APIConfiguration.saveCustomBaseURL("")
                    serverURLInput = APIConfiguration.currentBaseURL().absoluteString
                    serverStatusMessage = "기본 로컬 서버 주소로 복원되었습니다."
                    Task {
                        await pushNotificationManager.syncNow(rule: settingsStore.rule, force: true)
                    }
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
            Text("재난안전데이터 공유플랫폼(DSSP-IF-00247) 연동 Node.js 백엔드 주소입니다.")
        }
    }
}
