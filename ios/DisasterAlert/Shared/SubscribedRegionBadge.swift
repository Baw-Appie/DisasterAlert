import SwiftUI

struct SubscribedRegionBadge: View {
    let label: String
    let symbolName: String
    var isOnHighlightedRow = false

    init(region: SubscribedRegion, isOnHighlightedRow: Bool = false) {
        self.label = region.lifestyleLabel
        self.symbolName = region.symbolName
        self.isOnHighlightedRow = isOnHighlightedRow
    }

    init(label: String, symbolName: String, isOnHighlightedRow: Bool = false) {
        self.label = label
        self.symbolName = symbolName
        self.isOnHighlightedRow = isOnHighlightedRow
    }

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: symbolName)
                .font(.caption2)
            Text(label)
                .font(.caption2.weight(.semibold))
                .lineLimit(1)
        }
        .foregroundStyle(Color.indigo)
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(backgroundShape)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("생활권 \(label)")
    }

    private var backgroundShape: some View {
        Capsule()
            .fill(
                isOnHighlightedRow
                    ? Color(.systemBackground).opacity(0.92)
                    : Color.indigo.opacity(0.12)
            )
            .overlay {
                if isOnHighlightedRow {
                    Capsule()
                        .strokeBorder(Color.indigo.opacity(0.28), lineWidth: 0.8)
                }
            }
    }
}

struct IncludeKeywordBadge: View {
    let keyword: IncludeKeyword
    var isOnHighlightedRow = false

    var body: some View {
        Text("#\(keyword.value)")
            .font(.caption2.weight(.semibold))
            .foregroundStyle(Color.green)
            .lineLimit(1)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(backgroundShape)
    }

    private var backgroundShape: some View {
        Capsule()
            .fill(
                isOnHighlightedRow
                    ? Color(.systemBackground).opacity(0.92)
                    : Color.green.opacity(0.12)
            )
            .overlay {
                if isOnHighlightedRow {
                    Capsule()
                        .strokeBorder(Color.green.opacity(0.30), lineWidth: 0.8)
                }
            }
    }
}

struct AlertMatchBadgesRow: View {
    let matchedRegions: [SubscribedRegion]
    let matchedKeywords: [IncludeKeyword]
    var maxVisibleRegions: Int? = 2
    var maxVisibleKeywords: Int? = 2
    var isOnHighlightedRow = false

    var body: some View {
        let deduplicatedRegions = uniqueLabeledRegions
        let visibleRegions = resolvedSlice(of: deduplicatedRegions, limit: maxVisibleRegions)
        let extraRegionCount = deduplicatedRegions.count - visibleRegions.count
        let visibleKeywords = resolvedSlice(of: matchedKeywords, limit: maxVisibleKeywords)
        let extraKeywordCount = matchedKeywords.count - visibleKeywords.count

        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(visibleRegions) { region in
                    SubscribedRegionBadge(
                        region: region,
                        isOnHighlightedRow: isOnHighlightedRow
                    )
                }

                if extraRegionCount > 0 {
                    overflowBadge(text: "+\(extraRegionCount)곳", tint: .indigo)
                }

                ForEach(visibleKeywords) { keyword in
                    IncludeKeywordBadge(
                        keyword: keyword,
                        isOnHighlightedRow: isOnHighlightedRow
                    )
                }

                if extraKeywordCount > 0 {
                    overflowBadge(text: "+\(extraKeywordCount)", tint: .green)
                }
            }
        }
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
    }

    private var uniqueLabeledRegions: [SubscribedRegion] {
        var seenLabels = Set<String>()
        var ordered: [SubscribedRegion] = []
        for region in matchedRegions where seenLabels.insert(region.lifestyleLabel).inserted {
            ordered.append(region)
        }
        return ordered
    }

    private func resolvedSlice<Element>(of items: [Element], limit: Int?) -> [Element] {
        guard let limit, items.count > limit else {
            return items
        }
        return Array(items.prefix(max(limit, 0)))
    }

    private func overflowBadge(text: String, tint: Color) -> some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(tint)
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(
                isOnHighlightedRow
                    ? Color(.systemBackground).opacity(0.92)
                    : tint.opacity(0.12),
                in: Capsule()
            )
    }
}
