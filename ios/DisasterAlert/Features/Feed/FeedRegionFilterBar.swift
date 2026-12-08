import SwiftUI

struct FeedRegionFilterBar: View {
    let subscribedRegions: [SubscribedRegion]
    @Binding var selectedRegionCode: String?
    var showsContainerBackground = true

    private var isAllSelected: Bool {
        guard let selectedRegionCode else {
            return true
        }
        return !subscribedRegions.contains { $0.code == selectedRegionCode }
    }

    var body: some View {
        if showsContainerBackground {
            chipScrollContent
                .background(.bar)
                .overlay(alignment: .bottom) {
                    Divider()
                }
        } else {
            chipScrollContent
        }
    }

    private var chipScrollContent: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chipButton(
                    title: "전체",
                    symbolName: nil,
                    isSelected: isAllSelected,
                    identifier: "feedRegionChip_all"
                ) {
                    selectedRegionCode = nil
                }

                ForEach(subscribedRegions) { region in
                    chipButton(
                        title: region.disambiguatedChipTitle(in: subscribedRegions),
                        symbolName: region.symbolName,
                        isSelected: selectedRegionCode == region.code,
                        identifier: "feedRegionChip_\(region.code)"
                    ) {
                        selectedRegionCode = region.code
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
    }

    private func chipButton(
        title: String,
        symbolName: String?,
        isSelected: Bool,
        identifier: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let symbolName {
                    Image(systemName: symbolName)
                        .font(.caption)
                }
                Text(title)
                    .font(.subheadline.weight(isSelected ? .semibold : .medium))
                    .lineLimit(1)
            }
            .foregroundStyle(isSelected ? Color.white : Color.primary)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(
                Capsule()
                    .fill(isSelected ? Color.indigo : Color(.secondarySystemGroupedBackground))
            )
            .overlay {
                if !isSelected {
                    Capsule()
                        .strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.8)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
