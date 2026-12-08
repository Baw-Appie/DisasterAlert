import SwiftUI

struct AlertFeedView: View {
    @Bindable var settingsStore: SettingsStore
    var pushNotificationManager: PushNotificationManager
    var bookmarkStore: AlertBookmarkStore
    @State private var viewModel: AlertFeedViewModel
    @State private var selectedSection: FeedSectionMode
    @State private var isShowingSettings = false
    @State private var navigationPath = NavigationPath()
    private let alertRepository: AlertRepositoryProtocol
    private let regionCatalogProvider: RegionCatalogProviding
    private let deepLinkRouter: AlertDeepLinkRouter

    init(
        settingsStore: SettingsStore,
        pushNotificationManager: PushNotificationManager,
        bookmarkStore: AlertBookmarkStore? = nil,
        alertRepository: AlertRepositoryProtocol,
        regionCatalogProvider: RegionCatalogProviding,
        feedCache: any AlertFeedCacheProtocol = InMemoryAlertFeedCache(),
        deepLinkRouter: AlertDeepLinkRouter,
        initialSelectedRegionCode: String? = nil,
        initialSection: FeedSectionMode = .recent
    ) {
        self.settingsStore = settingsStore
        self.pushNotificationManager = pushNotificationManager
        self.bookmarkStore = bookmarkStore ?? AlertBookmarkStore()
        let initialViewModel = AlertFeedViewModel(
            alertRepository: alertRepository,
            feedCache: feedCache
        )
        initialViewModel.selectedRegionCode = initialSelectedRegionCode
        self._viewModel = State(initialValue: initialViewModel)
        self._selectedSection = State(initialValue: initialSection)
        self.alertRepository = alertRepository
        self.regionCatalogProvider = regionCatalogProvider
        self.deepLinkRouter = deepLinkRouter
    }

    var body: some View {
        let rule = settingsStore.rule

        NavigationStack(path: $navigationPath) {
            VStack(spacing: 0) {
                FeedTopHeaderBar(
                    selectedSection: $selectedSection,
                    shouldShowRegionFilterBar: shouldShowRegionFilterBar,
                    subscribedRegions: rule.subscribedRegions,
                    selectedRegionCode: $viewModel.selectedRegionCode
                )

                sectionBody(using: rule)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .background(Color(.systemGroupedBackground))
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
                        matchedKeywords: viewModel.matchedKeywords(for: selectedAlert, using: rule),
                        bookmarkStore: bookmarkStore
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

    @ViewBuilder
    private func sectionBody(using rule: AlertFilterRule) -> some View {
        switch selectedSection {
        case .recent:
            let filteredList = viewModel.filteredAlerts(using: rule)
            let currentState = viewModel.viewState(for: filteredList, rule: rule)
            if currentState == .loaded {
                alertListContent(filteredList)
            } else {
                nonListStateContent(for: currentState)
            }

        case .bookmarks:
            BookmarkedAlertsContentView(
                bookmarkStore: bookmarkStore,
                matchedRegions: { viewModel.matchedRegions(for: $0, using: rule) },
                matchedKeywords: { viewModel.matchedKeywords(for: $0, using: rule) },
                onSwitchToRecent: { selectedSection = .recent }
            )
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
                onOpenSettings: { isShowingSettings = true },
                onResetSelectedRegion: { viewModel.selectedRegionCode = nil }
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
                    alertRowLink(for: alert)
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

    private func alertRowLink(for alert: DisasterAlert) -> some View {
        NavigationLink(value: alert) {
            AlertRowView(
                alert: alert,
                matchedRegions: viewModel.matchedRegions(for: alert, using: settingsStore.rule),
                matchedKeywords: viewModel.matchedKeywords(for: alert, using: settingsStore.rule),
                isBookmarked: bookmarkStore.isBookmarked(alert)
            )
        }
        .alertSeverityRowBackground(alert.severity)
        .alertBookmarkSwipeAction(for: alert, in: bookmarkStore)
    }

    private var unmatchedLoadedPagesRow: some View {
        FeedUnmatchedLoadedPagesRow()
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
        FeedFilterSummaryRow(
            displayedCount: count,
            activeRegionSummary: activeRegionSummaryText,
            keywordSummary: settingsStore.rule.keywordFilterMode.shortSummary,
            isEmergencyOverrideEnabled: settingsStore.rule.isEmergencyOverrideEnabled,
            sourceProgressText: sourceProgressText
        )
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
            bookmarkStore: bookmarkStore,
            matchedRegions: { viewModel.matchedRegions(for: $0, using: rule) },
            matchedKeywords: { viewModel.matchedKeywords(for: $0, using: rule) }
        )
    }
}
