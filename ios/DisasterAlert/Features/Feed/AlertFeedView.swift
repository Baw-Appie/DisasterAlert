import SwiftUI

struct AlertFeedView: View {
    @Bindable var settingsStore: SettingsStore
    var pushNotificationManager: PushNotificationManager
    @State private var viewModel: AlertFeedViewModel
    @State private var isShowingSettings = false
    private let regionCatalogProvider: RegionCatalogProviding

    init(
        settingsStore: SettingsStore,
        pushNotificationManager: PushNotificationManager,
        alertRepository: AlertRepositoryProtocol,
        regionCatalogProvider: RegionCatalogProviding,
        feedCache: any AlertFeedCacheProtocol = InMemoryAlertFeedCache()
    ) {
        self.settingsStore = settingsStore
        self.pushNotificationManager = pushNotificationManager
        self._viewModel = State(
            initialValue: AlertFeedViewModel(
                alertRepository: alertRepository,
                feedCache: feedCache
            )
        )
        self.regionCatalogProvider = regionCatalogProvider
    }

    var body: some View {
        let filteredList = viewModel.filteredAlerts(using: settingsStore.rule)
        let currentState = viewModel.viewState(for: filteredList, rule: settingsStore.rule)

        NavigationStack {
            Group {
                if currentState == .loaded {
                    alertListContent(filteredList)
                } else {
                    nonListStateContent(for: currentState)
                }
            }
            .navigationTitle("안전 알림 기록")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        isShowingSettings = true
                    } label: {
                        Label("설정", systemImage: "gearshape")
                    }
                    .accessibilityIdentifier("openSettingsButton")
                }
            }
            .navigationDestination(isPresented: $isShowingSettings) {
                SettingsView(
                    settingsStore: settingsStore,
                    pushNotificationManager: pushNotificationManager,
                    regionCatalogProvider: regionCatalogProvider
                )
            }
            .navigationDestination(for: DisasterAlert.self) { selectedAlert in
                AlertDetailView(alert: selectedAlert)
            }
            .task {
                if viewModel.needsInitialLoad {
                    await viewModel.loadAlerts()
                }
            }
        }
    }

    @ViewBuilder
    private func nonListStateContent(for currentState: FeedViewState) -> some View {
        VStack(spacing: 0) {
            if let offlineStatus = viewModel.offlineStatus {
                OfflineFeedBannerView(
                    status: offlineStatus,
                    isRetrying: viewModel.isLoading,
                    onRetry: retryLoadingAlerts
                )
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color.orange.opacity(0.12))
                )
                .padding(.horizontal, 16)
                .padding(.top, 8)
            }

            FeedStateView(
                state: currentState,
                onRetry: retryLoadingAlerts,
                onOpenSettings: {
                    isShowingSettings = true
                }
            )
        }
    }

    private func retryLoadingAlerts() {
        Task {
            await viewModel.loadAlerts(forceRefresh: true)
        }
    }

    private func alertListContent(_ alerts: [DisasterAlert]) -> some View {
        let pagination = viewModel.pagination

        return List {
            if let offlineStatus = viewModel.offlineStatus {
                Section {
                    OfflineFeedBannerView(
                        status: offlineStatus,
                        isRetrying: viewModel.isLoading,
                        onRetry: retryLoadingAlerts
                    )
                    .listRowBackground(Color.orange.opacity(0.10))
                }
            }

            Section {
                filterSummaryRow(count: alerts.count)
            }

            Section("최근 알림 (\(alerts.count.formatted())건)") {
                if alerts.isEmpty {
                    unmatchedLoadedPagesRow
                }

                ForEach(alerts) { alert in
                    NavigationLink(value: alert) {
                        AlertRowView(
                            alert: alert,
                            matchedKeywords: viewModel.matchedKeywords(
                                for: alert,
                                using: settingsStore.rule
                            )
                        )
                    }
                    .alertSeverityRowBackground(alert.severity)
                }

                AlertPaginationFooter(
                    loadedCount: pagination.loadedCount,
                    totalCount: pagination.totalCount,
                    hasMore: pagination.hasMore,
                    isLoadingMore: pagination.isLoadingMore,
                    errorMessage: pagination.loadMoreErrorMessage,
                    progressVerb: "불러옴",
                    completionText: viewModel.isShowingOfflineCache
                        ? "저장된 최근 알림을 모두 표시했습니다"
                        : "최근 알림을 모두 불러왔습니다",
                    onLoadMore: {
                        Task {
                            await viewModel.loadMoreAlerts()
                        }
                    }
                )
            }
        }
        .refreshable {
            await viewModel.loadAlerts(forceRefresh: true)
        }
    }

    private var unmatchedLoadedPagesRow: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("불러온 알림 중 맞춤 필터에 맞는 항목이 아직 없습니다.")
                .font(.subheadline.weight(.medium))
            Text("아래 '더 보기'로 이전 알림을 이어서 확인해보세요.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }

    private func filterSummaryRow(count: Int) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label("적용 중인 맞춤 필터", systemImage: "line.3.horizontal.decrease.circle")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text("표시 \(count.formatted())건")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Text(
                "지역: \(settingsStore.regionSummaryText) · " +
                "키워드: \(settingsStore.rule.keywordFilterMode.shortSummary) · " +
                "긴급알림: \(settingsStore.rule.isEmergencyOverrideEnabled ? "켜짐" : "꺼짐")"
            )
            .font(.caption)
            .foregroundStyle(.secondary)

            // 위 "표시 N건"은 맞춤 필터 적용 후, 이 줄은 필터 적용 전 서버(또는 로컬 캐시) 건수다.
            Text(sourceProgressText)
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("feedPaginationProgressText")
        }
        .padding(.vertical, 2)
    }

    private var sourceProgressText: String {
        let loadedText = viewModel.pagination.loadedCount.formatted()
        if viewModel.isShowingOfflineCache {
            return "저장된 최근 알림 \(loadedText)건 (오프라인 캐시 · 필터 적용 전)"
        }
        let totalText = viewModel.pagination.totalCount.formatted()
        return "불러온 최근 알림 \(loadedText) / \(totalText)건 (필터 적용 전)"
    }
}
