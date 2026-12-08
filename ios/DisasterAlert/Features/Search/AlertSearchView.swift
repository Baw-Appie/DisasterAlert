import SwiftUI

struct AlertSearchView: View {
    @State private var viewModel: AlertSearchViewModel
    let subscribedRegions: [SubscribedRegion]
    var bookmarkStore: AlertBookmarkStore
    private let filterService = AlertFilterService()

    init(
        alertRepository: AlertRepositoryProtocol,
        regionCatalogProvider: RegionCatalogProviding,
        subscribedRegions: [SubscribedRegion] = [],
        bookmarkStore: AlertBookmarkStore? = nil
    ) {
        self._viewModel = State(
            initialValue: AlertSearchViewModel(
                alertRepository: alertRepository,
                regionCatalogProvider: regionCatalogProvider
            )
        )
        self.subscribedRegions = subscribedRegions
        self.bookmarkStore = bookmarkStore ?? AlertBookmarkStore()
    }

    var body: some View {
        NavigationStack {
            List {
                filterFormSection
                resultsSection
            }
            .navigationTitle("통합 검색")
            .searchable(
                text: $viewModel.query.keyword,
                placement: .navigationBarDrawer(displayMode: .always),
                prompt: "기억나는 단어, 발송 기관, 지역명 검색"
            )
            .onSubmit(of: .search) {
                Task {
                    await viewModel.executeSearch()
                }
            }
            .toolbar {
                if viewModel.query.hasActiveFilters {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("초기화") {
                            viewModel.resetFilters()
                            Task {
                                await viewModel.executeSearch()
                            }
                        }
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
            .task {
                if viewModel.needsInitialSearch {
                    await viewModel.executeSearch()
                }
            }
        }
    }

    private var filterFormSection: some View {
        Section("다조건 필터") {
            regionPickers
            categoryAndSeverityPickers
            dateRangeControls
            searchActionButton
        }
    }

    @ViewBuilder
    private var regionPickers: some View {
        Picker(
            "시·도",
            selection: Binding(
                get: { viewModel.query.selectedProvinceName ?? "" },
                set: { newValue in
                    viewModel.selectProvince(newValue.isEmpty ? nil : newValue)
                }
            )
        ) {
            Text("전체 시·도").tag("")
            ForEach(viewModel.provinces) { province in
                Text(province.name).tag(province.name)
            }
        }

        if !viewModel.availableDistricts.isEmpty {
            Picker(
                "시·군·구",
                selection: Binding(
                    get: { viewModel.query.selectedDistrictName ?? "" },
                    set: { newValue in
                        viewModel.query.selectedDistrictName = newValue.isEmpty ? nil : newValue
                    }
                )
            ) {
                Text("전체 시·군·구").tag("")
                ForEach(viewModel.availableDistricts) { district in
                    Text(district.name).tag(district.name)
                }
            }
        }
    }

    @ViewBuilder
    private var categoryAndSeverityPickers: some View {
        Picker("재난 종류", selection: $viewModel.query.selectedCategory) {
            Text("전체 유형").tag(DisasterCategory?.none)
            ForEach(DisasterCategory.allCases) { category in
                Text(category.displayName).tag(DisasterCategory?.some(category))
            }
        }

        Picker("긴급 등급", selection: $viewModel.query.selectedSeverity) {
            Text("전체 등급").tag(SeverityLevel?.none)
            ForEach(SeverityLevel.allCases) { severity in
                Text(severity.displayName).tag(SeverityLevel?.some(severity))
            }
        }
    }

    @ViewBuilder
    private var dateRangeControls: some View {
        Toggle("날짜 범위 지정", isOn: $viewModel.query.isDateRangeEnabled)

        if viewModel.query.isDateRangeEnabled {
            DatePicker(
                "시작일",
                selection: $viewModel.query.startDate,
                displayedComponents: .date
            )
            DatePicker(
                "종료일",
                selection: $viewModel.query.endDate,
                displayedComponents: .date
            )
        }
    }

    private var searchActionButton: some View {
        Button {
            Task {
                await viewModel.executeSearch()
            }
        } label: {
            HStack {
                Spacer()
                Label("조건으로 재난문자 검색", systemImage: "magnifyingglass")
                    .fontWeight(.semibold)
                Spacer()
            }
        }
        .accessibilityIdentifier("executeSearchButton")
    }

    @ViewBuilder
    private var resultsSection: some View {
        if viewModel.isLoading {
            Section {
                HStack {
                    Spacer()
                    ProgressView("재난문자를 조회하는 중입니다...")
                        .padding(.vertical, 24)
                    Spacer()
                }
            }
        } else if let errorMessage = viewModel.errorMessage {
            Section {
                VStack(spacing: 12) {
                    Image(systemName: "wifi.exclamationmark")
                        .font(.title2)
                        .foregroundStyle(.secondary)
                    Text(errorMessage)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    Button("다시 시도") {
                        Task {
                            await viewModel.executeSearch()
                        }
                    }
                    .buttonStyle(.borderedProminent)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
            }
        } else if !viewModel.pagination.hasLoadedFirstPage {
            EmptyView()
        } else if viewModel.results.isEmpty {
            Section {
                VStack(spacing: 8) {
                    Image(systemName: "doc.text.magnifyingglass")
                        .font(.title2)
                        .foregroundStyle(.secondary)
                    Text("검색 조건에 일치하는 재난문자가 없습니다.")
                        .font(.subheadline.weight(.medium))
                    Text("날짜 범위나 지역·유형 필터를 넓혀 다시 검색해보세요.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 20)
            }
        } else {
            resultsListSection
        }
    }

    private var resultsListSection: some View {
        Section {
            ForEach(viewModel.results) { alert in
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
                completionText: "검색 결과를 모두 불러왔습니다",
                onLoadMore: {
                    Task {
                        await viewModel.loadMoreResults()
                    }
                }
            )
        } header: {
            SearchResultsHeaderView(
                loadedCount: viewModel.pagination.loadedCount,
                totalCount: viewModel.pagination.totalCount
            )
        }
    }
}

private struct SearchResultsHeaderView: View {
    let loadedCount: Int
    let totalCount: Int

    var body: some View {
        let progressText = Text(
            AlertPaginationText.progress(
                loadedCount: loadedCount,
                totalCount: totalCount
            )
        )
        .accessibilityIdentifier("searchPaginationProgressText")

        ViewThatFits(in: .horizontal) {
            HStack {
                Text("검색 결과")
                Spacer(minLength: 8)
                progressText
                    .lineLimit(1)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("검색 결과")
                progressText
            }
        }
    }
}
