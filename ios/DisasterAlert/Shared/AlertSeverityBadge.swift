import SwiftUI

extension SeverityLevel {
    /// 등급별 대표 색상. 위급재난은 빨간색, 긴급재난은 주황색, 안전안내는 파란색이다.
    var tintColor: Color {
        switch self {
        case .emergency:
            return .red
        case .urgent:
            return .orange
        case .safety:
            return .blue
        }
    }

    /// 목록 셀 전체를 등급 색으로 강조해야 하는지 여부.
    var isRowHighlighted: Bool {
        switch self {
        case .emergency, .urgent:
            return true
        case .safety:
            return false
        }
    }
}

struct AlertSeverityBadge: View {
    let severity: SeverityLevel
    /// 강조된 셀 위에서는 배경과 섞이지 않도록 등급 색으로 채운 배지를 쓴다.
    var isFilled = false

    var body: some View {
        Text(severity.displayName)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(isFilled ? Color.white : severity.tintColor)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(
                isFilled ? severity.tintColor : severity.tintColor.opacity(0.14),
                in: Capsule()
            )
    }
}

extension View {
    /// 위급재난·긴급재난 목록 셀의 배경을 등급 색으로 칠한다. 안전안내 셀은 기본 배경을 유지한다.
    func alertSeverityRowBackground(_ severity: SeverityLevel) -> some View {
        listRowBackground(
            severity.isRowHighlighted ? severity.tintColor.opacity(0.15) : nil
        )
    }
}

struct AlertCategoryLabel: View {
    let category: DisasterCategory
    let severity: SeverityLevel

    var body: some View {
        Label(category.displayName, systemImage: category.symbolName)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(iconColor)
    }

    private var iconColor: Color {
        switch severity {
        case .emergency:
            return .red
        case .urgent:
            return .orange
        case .safety:
            return .primary
        }
    }
}
