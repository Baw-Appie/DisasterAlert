import SwiftUI
import UIKit

struct NearbyAlertsView: View {
    @State private var locationManager = LocationManager()
    @State private var viewModel: NearbyAlertsViewModel
    let subscribedRegions: [SubscribedRegion]
    var bookmarkStore: AlertBookmarkStore
    let onSwitchToSettingsTab: () -> Void
    private let filterService = AlertFilterService()

    init(
        alertRepository: AlertRepositoryProtocol,
        subscribedRegions: [SubscribedRegion] = [],
        bookmarkStore: AlertBookmarkStore? = nil,
        onSwitchToSettingsTab: @escaping () -> Void
    ) {
        self._viewModel = State(
            initialValue: NearbyAlertsViewModel(alertRepository: alertRepository)
        )
        self.subscribedRegions = subscribedRegions
        self.bookmarkStore = bookmarkStore ?? AlertBookmarkStore()
        self.onSwitchToSettingsTab = onSwitchToSettingsTab
    }

    var body: some View {
        NavigationStack {
            contentBody
                .navigationTitle("주변 알림")
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            locationManager.requestCurrentRegion()
                        } label: {
                            Label("위치 갱신", systemImage: "location.circle")
                        }
                    }
                }
                .navigationDestination(for: DisasterAlert.self) { selectedAlert in
                    AlertDetailView(
                        alert: selectedAlert,
                        matchedRegions: filterService.matchedSubscribedRegions(
                            for: selectedAlert,
                            in: subscribedRegions
                        ),
                        bookmarkStore: bookmarkStore
                    )
                }
                .onChange(of: locationManager.currentLocation) { _, updatedLocation in
                    if let updatedLocation {
                        Task {
                            await viewModel.loadAlerts(for: updatedLocation, force: true)
                        }
                    }
                }
                .task {
                    if locationManager.authorizationState == .authorized,
                       locationManager.currentLocation == nil {
                        locationManager.requestCurrentRegion()
                    }
                }
        }
    }

    @ViewBuilder
    private var contentBody: some View {
        switch locationManager.authorizationState {
        case .denied:
            permissionDeniedContent

        case .notDetermined:
            if locationManager.isResolvingLocation {
                ProgressView("위치 권한 확인 중입니다...")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                requestPermissionPrompt
            }

        case .authorized:
            authorizedContent
        }
    }

    private var requestPermissionPrompt: some View {
        ContentUnavailableView {
            Label("현재 위치 주변 알림 확인", systemImage: "location.magnifyingglass")
        } description: {
            Text("기기 현재 위치를 기준으로 해당 시·도 및 시·군·구의 최근 재난문자를 바로 조회합니다.")
        } actions: {
            Button("현재 위치로 조회하기") {
                locationManager.requestCurrentRegion()
            }
            .buttonStyle(.borderedProminent)
        }
    }

    private var permissionDeniedContent: some View {
        ContentUnavailableView {
            Label("위치 권한이 거부되어 있습니다", systemImage: "location.slash")
        } description: {
            Text("기기 설정에서 위치 권한을 허용하거나, 설정 탭에서 관심 지역을 직접 추가해 알림을 확인하세요.")
        } actions: {
            HStack(spacing: 12) {
                Button("기기 설정 열기") {
                    if let settingsURL = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(settingsURL)
                    }
                }
                .buttonStyle(.bordered)

                Button("관심 지역 설정하기", action: onSwitchToSettingsTab)
                    .buttonStyle(.borderedProminent)
            }
        }
    }

    @ViewBuilder
    private var authorizedContent: some View {
        if locationManager.isResolvingLocation && locationManager.currentLocation == nil {
            ProgressView("현재 위치 행정구역을 확인하는 중입니다...")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let locationError = locationManager.locationErrorMessage,
                  locationManager.currentLocation == nil {
            FeedStateView(
                state: .error(message: locationError),
                onRetry: {
                    locationManager.requestCurrentRegion()
                },
                onOpenSettings: onSwitchToSettingsTab
            )
        } else if let resolvedLocation = locationManager.currentLocation {
            nearbyListContent(for: resolvedLocation)
        } else {
            requestPermissionPrompt
        }
    }

    @ViewBuilder
    private func nearbyListContent(for location: CurrentLocation) -> some View {
        if viewModel.isAwaitingFirstPage {
            ProgressView("\(location.displayName) 주변 알림을 불러오는 중입니다...")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let errorMessage = viewModel.errorMessage {
            FeedStateView(
                state: .error(message: errorMessage),
                onRetry: {
                    Task {
                        await viewModel.loadAlerts(for: location, force: true)
                    }
                },
                onOpenSettings: onSwitchToSettingsTab
            )
        } else if viewModel.nearbyAlerts.isEmpty {
            ContentUnavailableView {
                Label("주변 지역의 최근 알림이 없습니다", systemImage: "checkmark.shield")
            } description: {
                Text("현재 확인된 위치(\(location.displayName)) 기준으로 최근 발령된 재난문자가 없습니다.")
            } actions: {
                Button("다시 확인") {
                    Task {
                        await viewModel.loadAlerts(for: location, force: true)
                    }
                }
                .buttonStyle(.bordered)
            }
        } else {
            nearbyAlertList(for: location)
        }
    }

    private func nearbyAlertList(for location: CurrentLocation) -> some View {
        List {
            Section {
                nearbyLocationHeader(for: location)
            }

            Section("주변 재난문자") {
                ForEach(viewModel.nearbyAlerts) { alert in
                    NavigationLink(value: alert) {
                        AlertRowView(
                            alert: alert,
                            matchedKeywords: [],
                            isBookmarked: bookmarkStore.isBookmarked(alert)
                        )
                    }
                    .alertSeverityRowBackground(alert.severity)
                    .alertBookmarkSwipeAction(for: alert, in: bookmarkStore)
                }

                AlertPaginationFooter(
                    loadedCount: viewModel.pagination.loadedCount,
                    totalCount: viewModel.pagination.totalCount,
                    hasMore: viewModel.pagination.hasMore,
                    isLoadingMore: viewModel.pagination.isLoadingMore,
                    errorMessage: viewModel.pagination.loadMoreErrorMessage,
                    completionText: "주변 재난문자를 모두 불러왔습니다",
                    onLoadMore: {
                        Task {
                            await viewModel.loadMoreAlerts()
                        }
                    }
                )
            }
        }
        .refreshable {
            await viewModel.loadAlerts(for: location, force: true)
        }
    }

    /// 좁은 화면·큰 글자 크기에서는 위치명과 건수 문구를 두 줄로 나눠 서로 잘리지 않게 한다.
    private func nearbyLocationHeader(for location: CurrentLocation) -> some View {
        let locationLabel = Label(location.displayName, systemImage: "location.fill")
            .font(.subheadline.weight(.semibold))
        let progressText = Text(
            AlertPaginationText.progress(
                loadedCount: viewModel.pagination.loadedCount,
                totalCount: viewModel.pagination.totalCount
            )
        )
        .font(.caption)
        .foregroundStyle(.secondary)
        .accessibilityIdentifier("nearbyPaginationProgressText")

        return ViewThatFits(in: .horizontal) {
            HStack {
                locationLabel
                    .lineLimit(1)
                Spacer(minLength: 8)
                progressText
                    .lineLimit(1)
            }
            VStack(alignment: .leading, spacing: 4) {
                locationLabel
                progressText
            }
        }
    }
}
