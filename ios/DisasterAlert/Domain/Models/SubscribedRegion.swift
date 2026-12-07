import Foundation

public struct SubscribedRegion: Codable, Equatable, Hashable, Identifiable, Sendable {
    public static let presetAliases: [String] = ["우리 집", "부모님 댁", "직장", "학교"]
    public static let maxAliasLength = 20

    public let code: String
    public let provinceName: String
    public let districtName: String?
    public let neighborhoodName: String?
    public let alias: String?

    public var id: String { code }

    private enum CodingKeys: String, CodingKey {
        case code
        case provinceName
        case districtName
        case neighborhoodName
        case alias
    }

    public init(
        code: String,
        provinceName: String,
        districtName: String? = nil,
        neighborhoodName: String? = nil,
        alias: String? = nil
    ) {
        self.code = code
        self.provinceName = provinceName
        self.districtName = districtName
        self.neighborhoodName = neighborhoodName
        self.alias = Self.normalizeAlias(alias)
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.code = try container.decode(String.self, forKey: .code)
        self.provinceName = try container.decode(String.self, forKey: .provinceName)
        self.districtName = try container.decodeIfPresent(String.self, forKey: .districtName)
        self.neighborhoodName = try container.decodeIfPresent(String.self, forKey: .neighborhoodName)
        let rawAlias = try container.decodeIfPresent(String.self, forKey: .alias)
        self.alias = Self.normalizeAlias(rawAlias)
    }

    public static func normalizeAlias(_ rawAlias: String?) -> String? {
        guard let rawAlias else {
            return nil
        }
        let trimmed = rawAlias
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .precomposedStringWithCanonicalMapping
        guard !trimmed.isEmpty else {
            return nil
        }
        if trimmed.count > maxAliasLength {
            return String(trimmed.prefix(maxAliasLength))
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return trimmed
    }

    public func updatingAlias(_ newAlias: String?) -> SubscribedRegion {
        SubscribedRegion(
            code: code,
            provinceName: provinceName,
            districtName: districtName,
            neighborhoodName: neighborhoodName,
            alias: newAlias
        )
    }

    public var displayName: String {
        if let districtName, let neighborhoodName {
            return "\(provinceName) \(districtName) \(neighborhoodName)"
        }
        if let districtName {
            return "\(provinceName) \(districtName) 전체"
        }
        return "\(provinceName) 전체"
    }

    /// 배지·칩에서 행정구역만 간결히 표현할 때 사용하는 짧은 지역명.
    public var shortDisplayName: String {
        let shortProvince = Self.abbreviatedProvinceName(provinceName)
        if let districtName, let neighborhoodName {
            return "\(districtName) \(neighborhoodName)"
        }
        if let districtName {
            if districtName.hasPrefix(shortProvince) {
                return "\(districtName) 전체"
            }
            return "\(shortProvince) \(districtName)"
        }
        return "\(shortProvince) 전체"
    }

    /// 생활권 배지 및 기본 칩에 표시할 대표 라벨 (별칭이 있으면 별칭 우선, 없으면 짧은 지역명).
    public var lifestyleLabel: String {
        alias ?? shortDisplayName
    }

    /// 설정 요약 문구 등에서 별칭과 실제 행정구역을 함께 드러낼 때 사용하는 문자열.
    public var summaryDisplayName: String {
        if let alias {
            return "\(alias) (\(shortDisplayName))"
        }
        return displayName
    }

    /// 동일한 별칭을 가진 관심 지역이 여러 곳일 때 빠른 필터 칩에서 행정구역을 덧붙여 구분한다.
    public func disambiguatedChipTitle(in regions: [SubscribedRegion]) -> String {
        let duplicateCount = regions.filter { $0.lifestyleLabel == lifestyleLabel }.count
        guard duplicateCount > 1 else {
            return lifestyleLabel
        }
        if let alias {
            return "\(alias) · \(shortDisplayName)"
        }
        return displayName
    }

    public var symbolName: String {
        switch alias {
        case "우리 집":
            return "house.fill"
        case "부모님 댁":
            return "person.2.fill"
        case "직장":
            return "building.2.fill"
        case "학교":
            return "graduationcap.fill"
        case .some:
            return "tag.fill"
        case .none:
            return "mappin.circle.fill"
        }
    }

    public static func symbolName(forPreset preset: String) -> String {
        switch preset {
        case "우리 집":
            return "house.fill"
        case "부모님 댁":
            return "person.2.fill"
        case "직장":
            return "building.2.fill"
        case "학교":
            return "graduationcap.fill"
        default:
            return "tag.fill"
        }
    }

    private static func abbreviatedProvinceName(_ province: String) -> String {
        let mappings: [String: String] = [
            "서울특별시": "서울",
            "부산광역시": "부산",
            "대구광역시": "대구",
            "인천광역시": "인천",
            "광주광역시": "광주",
            "대전광역시": "대전",
            "울산광역시": "울산",
            "세종특별자치시": "세종",
            "경기도": "경기",
            "강원특별자치도": "강원",
            "충청북도": "충북",
            "충청남도": "충남",
            "전북특별자치도": "전북",
            "전라남도": "전남",
            "전남광주통합특별시": "전남광주",
            "경상북도": "경북",
            "경상남도": "경남",
            "제주특별자치도": "제주"
        ]
        return mappings[province] ?? province
    }
}
