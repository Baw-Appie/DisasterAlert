import SwiftUI

struct AlertFeedView: View {
    @Bindable var settingsStore: SettingsStore
    var pushNotificationManager: PushNotificationManager
    @State private var viewModel: AlertFeedViewModel
    @State private var isShowingSettings = false
    @State private var navigationPath = NavigationPath()
    private let alertRepository: AlertRepositoryProtocol
    private let regionCatalogProvider: RegionCatalogProviding
    private let deepLinkRouter: AlertDeepLinkRouter

    init(
        settingsStore: SettingsStore,
        pushNotificationManager: PushNotificationManager,
        alertRepository: AlertRepositoryProtocol,
        regionCatalogProvider: RegionCatalogProviding,
        feedCache: any AlertFeedCacheProtocol = InMemoryAlertFeedCache(),
        deepLinkRouter: AlertDeepLinkRouter,
        initialSelectedRegionCode: String? = nil
    ) {
        self.settingsStore = settingsStore
        self.pushNotificationManager = pushNotificationManager
        let initialViewModel = AlertFeedViewModel(
            alertRepository: alertRepository,
            feedCache: feedCache
        )
        initialViewModel.selectedRegionCode = initialSelectedRegionCode
        self._viewModel = State(initialValue: initialViewModel)
        self.alertRepository = alertRepository
        self.regionCatalogProvider = regionCatalogProvider
        self.deepLinkRouter = deepLinkRouter
    }

    var body: some View {
        let rule = settingsStore.rule
        let filteredList = viewModel.filteredAlerts(using: rule)
        let currentState = viewModel.viewState(for: filteredList, rule: rule)

        NavigationStack(path: $navigationPath) {
            Group {
                if currentState == .loaded {
                    alertListContent(filteredList)
                } else {
                    nonListStateContent(for: currentState)
                }
            }
            .safeAreaInset(edge: .top, spacing: 0) {
                if shouldShowRegionFilterBar {
                    FeedRegionFilterBar(
                        subscribedRegions: rule.subscribedRegions,
                        selectedRegionCode: $viewModel.selectedRegionCode
                    )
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
                AlertDetailView(
                    alert: selectedAlert,
                    matchedRegions: viewModel.matchedRegions(for: selectedAlert, using: rule),
                    matchedKeywords: viewModel.matchedKeywords(for: selectedAlert, using: rule)
                )
            }
            .onChange(of: rule.subscribedRegions) { _, _ in
                viewModel.syncSelectedRegionIfNeeded(with: settingsStore.rule)
            }
            .navigationDestination(for: AlertDeepLinkRequest.self) { request in
                pushAlertDetail(for: request, rule: rule)
            }
            .task {
                if viewModel.needsInitialLoad {
                    await viewModel.loadAlerts()
                }
            }
        }
        .onChange(of: deepLinkRouter.pendingRequest, initial: true) {
            openPendingPushAlertIfNeeded()
        }
        .onAppear {
            openPendingPushAlertIfNeeded()
        }
    }

    private var shouldShowRegionFilterBar: Bool {
        let rule = settingsStore.rule
        guard rule.isAlertEnabled, !rule.subscribedRegions.isEmpty else {
            return false
        }
        return viewModel.pagination.hasLoadedFirstPage || viewModel.isShowingOfflineCache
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
                },
                onResetSelectedRegion: {
                    viewModel.selectedRegionCode = nil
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

            Section(alertListSectionTitle(count: alerts.count)) {
                if alerts.isEmpty {
                    unmatchedLoadedPagesRow
                }

                ForEach(alerts) { alert in
                    NavigationLink(value: alert) {
                        AlertRowView(
                            alert: alert,
                            matchedRegions: viewModel.matchedRegions(
                                for: alert,
                                using: settingsStore.rule
                            ),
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

    private func alertListSectionTitle(count: Int) -> String {
        if let selectedRegion = viewModel.resolvedSelectedRegion(in: settingsStore.rule) {
            return "\(selectedRegion.lifestyleLabel) 알림 (\(count.formatted())건)"
        }
        return "최근 알림 (\(count.formatted())건)"
    }

    private var activeRegionSummaryText: String {
        if let selectedRegion = viewModel.resolvedSelectedRegion(in: settingsStore.rule) {
            return selectedRegion.summaryDisplayName
        }
        return settingsStore.regionSummaryText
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
                "지역: \(activeRegionSummaryText) · " +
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

// MARK: - 푸시 알림 딥링크

private extension AlertFeedView {
    /// 푸시 알림 탭 요청이 있으면 기존 화면 스택을 정리하고 해당 재난문자 상세를 연 뒤 피드를 새로고침한다.
    func openPendingPushAlertIfNeeded() {
        guard let request = deepLinkRouter.consumePendingRequest() else {
            return
        }
        isShowingSettings = false
        var updatedPath = NavigationPath()
        updatedPath.append(request)
        navigationPath = updatedPath
        Task {
            await viewModel.loadAlerts(forceRefresh: true)
        }
    }

    func pushAlertDetail(for request: AlertDeepLinkRequest, rule: AlertFilterRule) -> some View {
        PushAlertDetailView(
            request: request,
            alertRepository: alertRepository,
            regionCatalogProvider: regionCatalogProvider,
            matchedRegions: { viewModel.matchedRegions(for: $0, using: rule) },
            matchedKeywords: { viewModel.matchedKeywords(for: $0, using: rule) }
        )
    }
}
