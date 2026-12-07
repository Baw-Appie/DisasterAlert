import SwiftUI

struct SubscribedRegionsView: View {
    @Bindable var settingsStore: SettingsStore
    let regionCatalogProvider: RegionCatalogProviding
    @State private var isPresentingRegionPicker = false
    @State private var editingRegion: SubscribedRegion?

    var body: some View {
        List {
            Section {
                Button {
                    isPresentingRegionPicker = true
                } label: {
                    Label("알림지역 추가 (시·도 → 시·군·구 → 읍·면·동)", systemImage: "plus.circle.fill")
                }
                .accessibilityIdentifier("addSubscribedRegionButton")
            } footer: {
                Text("우리 집, 부모님 댁, 직장, 학교 등 생활권 별칭을 함께 지정해 가족·생활권별 안전 알림을 한눈에 구분할 수 있습니다.")
            }

            Section("등록된 알림지역 (\(settingsStore.rule.subscribedRegions.count)곳)") {
                if settingsStore.rule.subscribedRegions.isEmpty {
                    Text("등록된 알림지역이 없습니다. 현재 전국 알림을 모두 표시합니다.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(settingsStore.rule.subscribedRegions) { region in
                        subscribedRegionRow(for: region)
                    }
                    .onDelete { offsets in
                        settingsStore.removeRegions(at: offsets)
                    }
                }
            }
        }
        .navigationTitle("알림지역")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !settingsStore.rule.subscribedRegions.isEmpty {
                EditButton()
            }
        }
        .sheet(isPresented: $isPresentingRegionPicker) {
            RegionPickerView(
                settingsStore: settingsStore,
                regionCatalogProvider: regionCatalogProvider
            )
        }
        .sheet(item: $editingRegion) { targetRegion in
            RegionAliasEditorSheet(
                region: targetRegion,
                mode: .edit
            ) { updatedRegion in
                settingsStore.updateRegionAlias(
                    code: updatedRegion.code,
                    alias: updatedRegion.alias
                )
            }
        }
    }

    private func subscribedRegionRow(for region: SubscribedRegion) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 8) {
                    if region.alias != nil {
                        SubscribedRegionBadge(region: region)
                    }

                    Button {
                        editingRegion = region
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: region.alias == nil ? "tag" : "pencil")
                            Text(region.alias == nil ? "별칭 설정" : "별칭 변경")
                        }
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Color.indigo)
                    }
                    .buttonStyle(.borderless)
                    .accessibilityIdentifier("editAliasButton_\(region.code)")
                }

                Text(region.displayName)
                    .font(.body)

                Text("법정동코드 \(region.code)")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 8)

            Button(role: .destructive) {
                settingsStore.removeRegion(region)
            } label: {
                Image(systemName: "trash")
                    .foregroundStyle(.red)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("\(region.displayName) 삭제")
        }
        .padding(.vertical, 2)
    }
}
