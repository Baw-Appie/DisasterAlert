import SwiftUI

struct AlertRowView: View {
    let alert: DisasterAlert
    var matchedRegions: [SubscribedRegion] = []
    let matchedKeywords: [IncludeKeyword]

    private var hasMatchBadges: Bool {
        !matchedRegions.isEmpty || !matchedKeywords.isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 8) {
                AlertCategoryLabel(category: alert.category, severity: alert.severity)
                AlertSeverityBadge(
                    severity: alert.severity,
                    isFilled: alert.severity.isRowHighlighted
                )
                Spacer()
            }

            if hasMatchBadges {
                AlertMatchBadgesRow(
                    matchedRegions: matchedRegions,
                    matchedKeywords: matchedKeywords,
                    isOnHighlightedRow: alert.severity.isRowHighlighted
                )
            }

            Text(alert.message)
                .font(.body)
                .foregroundStyle(.primary)
                .lineLimit(3)

            HStack(spacing: 12) {
                Label(alert.primaryRegionSummary, systemImage: "mappin.and.ellipse")
                    .lineLimit(1)

                Spacer(minLength: 4)

                Text(AlertDateFormatter.listString(from: alert.issuedAt))
                    .monospacedDigit()
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }
}
