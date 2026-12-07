import SwiftUI

/// 상세 화면 상단에 표시하는 데이터 출처 안내(푸시 알림으로 연 경우에만 사용).
struct AlertDetailSourceNotice: Equatable {
    let message: String
    let isLoading: Bool
}

struct AlertDetailView: View {
    let alert: DisasterAlert
    var matchedRegions: [SubscribedRegion] = []
    var matchedKeywords: [IncludeKeyword] = []
    var sourceNotice: AlertDetailSourceNotice?

    private var hasMatchBadges: Bool {
        !matchedRegions.isEmpty || !matchedKeywords.isEmpty
    }

    var body: some View {
        List {
            if let sourceNotice {
                Section {
                    sourceNoticeRow(sourceNotice)
                }
            }

            Section("알림 내용") {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 8) {
                        AlertCategoryLabel(category: alert.category, severity: alert.severity)
                        AlertSeverityBadge(severity: alert.severity)
                        Spacer()
                    }

                    if hasMatchBadges {
                        AlertMatchBadgesRow(
                            matchedRegions: matchedRegions,
                            matchedKeywords: matchedKeywords,
                            maxVisibleRegions: nil,
                            maxVisibleKeywords: nil
                        )
                    }

                    Text(alert.message)
                        .font(.body)
                        .lineSpacing(4)
                        .textSelection(.enabled)
                }
                .padding(.vertical, 4)
            }

            if !matchedRegions.isEmpty {
                Section("내 생활권 매칭 (\(matchedRegions.count)곳)") {
                    ForEach(matchedRegions) { region in
                        HStack(spacing: 10) {
                            SubscribedRegionBadge(region: region)
                            Text(region.displayName)
                                .font(.subheadline)
                                .foregroundStyle(.primary)
                            Spacer()
                        }
                    }
                }
            }

            Section("수신 지역 (\(alert.targetRegions.count)곳)") {
                if alert.targetRegions.isEmpty {
                    Text("전국")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(alert.targetRegions) { region in
                        HStack {
                            Label(region.displayName, systemImage: "mappin.circle.fill")
                            Spacer()
                            Text(region.code)
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }

            Section("상세 정보") {
                LabeledContent("알림 유형", value: alert.categoryDetailText)
                LabeledContent("긴급 등급", value: alert.severity.displayName)
                LabeledContent("알림 시간", value: AlertDateFormatter.detailString(from: alert.issuedAt))
                LabeledContent("발송 기관", value: alert.senderName)
                LabeledContent("문서 번호", value: alert.id)
            }

            if !alert.actionGuidelines.isEmpty {
                Section("행동 요령 및 참고 사항") {
                    ForEach(alert.actionGuidelines, id: \.self) { guideline in
                        Label(guideline, systemImage: "checkmark.shield")
                            .font(.subheadline)
                    }
                }
            }
        }
        .navigationTitle("안전 알림 상세")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func sourceNoticeRow(_ notice: AlertDetailSourceNotice) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            if notice.isLoading {
                ProgressView()
                    .controlSize(.small)
            } else {
                Image(systemName: "info.circle")
                    .foregroundStyle(.secondary)
            }
            Text(notice.message)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("alertDetailSourceNotice")
    }
}
