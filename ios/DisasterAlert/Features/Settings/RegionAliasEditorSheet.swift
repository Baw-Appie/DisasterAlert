import SwiftUI

enum RegionAliasEditMode {
    case add
    case edit

    var navigationTitle: String {
        switch self {
        case .add:
            return "생활권 별칭 설정"
        case .edit:
            return "생활권 별칭 수정"
        }
    }

    var confirmButtonTitle: String {
        switch self {
        case .add:
            return "추가"
        case .edit:
            return "저장"
        }
    }
}

struct RegionAliasEditorSheet: View {
    let region: SubscribedRegion
    let mode: RegionAliasEditMode
    let onConfirm: (SubscribedRegion) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var aliasInput: String

    init(
        region: SubscribedRegion,
        mode: RegionAliasEditMode,
        onConfirm: @escaping (SubscribedRegion) -> Void
    ) {
        self.region = region
        self.mode = mode
        self.onConfirm = onConfirm
        self._aliasInput = State(initialValue: region.alias ?? "")
    }

    private var normalizedAlias: String? {
        SubscribedRegion.normalizeAlias(aliasInput)
    }

    private var previewRegion: SubscribedRegion {
        region.updatingAlias(aliasInput)
    }

    var body: some View {
        NavigationStack {
            Form {
                selectedRegionSection
                presetSelectionSection
                customInputSection
                previewSection
            }
            .navigationTitle(mode.navigationTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("취소") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(mode.confirmButtonTitle) {
                        onConfirm(previewRegion)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .accessibilityIdentifier("confirmRegionAliasButton")
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private var selectedRegionSection: some View {
        Section("선택한 행정구역") {
            Label(region.displayName, systemImage: "mappin.and.ellipse")
                .font(.subheadline.weight(.medium))
        }
    }

    private var presetSelectionSection: some View {
        Section {
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 110), spacing: 8)],
                spacing: 8
            ) {
                ForEach(SubscribedRegion.presetAliases, id: \.self) { preset in
                    presetChipButton(for: preset)
                }
            }
            .padding(.vertical, 4)
        } header: {
            Text("빠른 프리셋 선택")
        } footer: {
            Text("프리셋을 다시 탭하면 선택이 해제되며, 별칭 없이 행정구역 이름으로도 등록할 수 있습니다.")
        }
    }

    private func presetChipButton(for preset: String) -> some View {
        let isSelected = normalizedAlias == preset

        return Button {
            if isSelected {
                aliasInput = ""
            } else {
                aliasInput = preset
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: SubscribedRegion.symbolName(forPreset: preset))
                    .font(.caption)
                Text(preset)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .padding(.horizontal, 10)
            .foregroundStyle(isSelected ? Color.white : Color.primary)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(isSelected ? Color.indigo : Color(.tertiarySystemFill))
            )
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("aliasPreset_\(preset)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var customInputSection: some View {
        Section {
            HStack {
                TextField("직접 입력 (예: 외할머니 댁, 기숙사)", text: $aliasInput)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .onChange(of: aliasInput) { _, updated in
                        if updated.count > SubscribedRegion.maxAliasLength {
                            aliasInput = String(updated.prefix(SubscribedRegion.maxAliasLength))
                        }
                    }
                    .accessibilityIdentifier("customAliasTextField")

                if !aliasInput.isEmpty {
                    Button {
                        aliasInput = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("별칭 입력 지우기")
                }
            }

            if mode == .edit, region.alias != nil {
                Button("별칭 지우기 (기본 지역명으로 표시)", role: .destructive) {
                    onConfirm(region.updatingAlias(nil))
                    dismiss()
                }
            }
        } header: {
            Text("직접 입력 (최대 \(SubscribedRegion.maxAliasLength)자)")
        }
    }

    private var previewSection: some View {
        Section("맞춤 피드 배지 미리보기") {
            HStack {
                Text("표시 형태")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Spacer()
                SubscribedRegionBadge(region: previewRegion)
            }
        }
    }
}
