import Foundation

public struct DeviceRegistrationDTO: Codable, Equatable, Sendable {
    public let token: String
    public let environment: APNsEnvironment
    public let regionCodes: [String]
    public let alertMode: PushAlertMode
    public let soundName: String
    public let criticalVolume: Double?
    public let isEmergencyOverrideEnabled: Bool
    public let keywordFilterMode: String
    public let includeKeywords: [String]?
    public let excludeKeywords: [String]?

    public init(
        token: String,
        environment: APNsEnvironment,
        regionCodes: [String],
        alertMode: PushAlertMode,
        soundName: String = "default",
        criticalVolume: Double? = nil,
        isEmergencyOverrideEnabled: Bool,
        keywordFilterMode: String,
        includeKeywords: [String]? = nil,
        excludeKeywords: [String]? = nil
    ) {
        self.token = token
        self.environment = environment
        self.regionCodes = regionCodes
        self.alertMode = alertMode
        self.soundName = soundName
        self.criticalVolume = criticalVolume
        self.isEmergencyOverrideEnabled = isEmergencyOverrideEnabled
        self.keywordFilterMode = keywordFilterMode
        self.includeKeywords = includeKeywords
        self.excludeKeywords = excludeKeywords
    }
}

public struct DeviceUnregistrationDTO: Codable, Equatable, Sendable {
    public let token: String

    public init(token: String) {
        self.token = token
    }
}

public enum APNsTokenFormatter {
    public static let minHexLength = 64
    public static let maxHexLength = 512

    public static func hexString(from deviceToken: Data) -> String {
        deviceToken.map { String(format: "%02x", $0) }.joined()
    }

    public static func normalizeHexToken(_ rawToken: String) -> String? {
        let trimmed = rawToken.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= minHexLength,
              trimmed.count <= maxHexLength,
              trimmed.count.isMultiple(of: 2),
              trimmed.unicodeScalars.allSatisfy(isHexDigit) else {
            return nil
        }
        return trimmed.lowercased()
    }

    private static func isHexDigit(_ scalar: UnicodeScalar) -> Bool {
        ("0"..."9").contains(scalar) || ("a"..."f").contains(scalar) || ("A"..."F").contains(scalar)
    }
}

public enum APNsEnvironmentDetector {
    public static func detect(
        environmentVariables: [String: String] = ProcessInfo.processInfo.environment,
        mobileProvisionData: Data? = loadEmbeddedMobileProvisionData(),
        isDebugBuild: Bool = defaultIsDebugBuild
    ) -> APNsEnvironment {
        if let rawOverride = environmentVariables["DISASTER_ALERT_APNS_ENVIRONMENT"]?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased(),
           let overridden = APNsEnvironment(rawValue: rawOverride) {
            return overridden
        }

        if let mobileProvisionData,
           let provisionedEnvironment = parseMobileProvision(mobileProvisionData) {
            return provisionedEnvironment
        }

        return isDebugBuild ? .sandbox : .production
    }

    public static func parseMobileProvision(_ data: Data) -> APNsEnvironment? {
        let xmlStartMarker = Data("<?xml".utf8)
        let plistEndMarker = Data("</plist>".utf8)
        guard let startRange = data.range(of: xmlStartMarker),
              let endRange = data.range(
                of: plistEndMarker,
                in: startRange.lowerBound..<data.endIndex
              ) else {
            return nil
        }

        let plistData = data.subdata(in: startRange.lowerBound..<endRange.upperBound)
        guard let plistObject = try? PropertyListSerialization.propertyList(
            from: plistData,
            options: [],
            format: nil
        ) as? [String: Any],
              let entitlements = plistObject["Entitlements"] as? [String: Any],
              let apsEnvironment = entitlements["aps-environment"] as? String else {
            return nil
        }

        switch apsEnvironment.lowercased() {
        case "development":
            return .sandbox
        case "production":
            return .production
        default:
            return nil
        }
    }

    public static func loadEmbeddedMobileProvisionData(bundle: Bundle = .main) -> Data? {
        guard let url = bundle.url(forResource: "embedded", withExtension: "mobileprovision") else {
            return nil
        }
        return try? Data(contentsOf: url)
    }

    public static var defaultIsDebugBuild: Bool {
        #if DEBUG
        return true
        #else
        return false
        #endif
    }
}

public enum DeviceRegistrationPayloadBuilder {
    public static let allRegionsCode = "00000"
    public static let maxRegionCodes = 32
    public static let maxKeywordsPerKind = 32
    public static let maxKeywordScalars = 50
    public static let defaultSoundName = "default"
    public static let defaultCriticalVolume = 1.0

    public static func makeRegistrationDTO(
        rawToken: String,
        environment: APNsEnvironment,
        rule: AlertFilterRule,
        isCriticalAlertAuthorized: Bool = false,
        soundName: String = defaultSoundName
    ) -> DeviceRegistrationDTO? {
        guard let normalizedToken = APNsTokenFormatter.normalizeHexToken(rawToken) else {
            return nil
        }

        let resolvedRegions = resolveRegionCodes(from: rule.subscribedRegions)
        let resolvedAlertMode: PushAlertMode =
            (rule.isEmergencyOverrideEnabled && isCriticalAlertAuthorized) ? .critical : .normal
        let resolvedVolume: Double? = resolvedAlertMode == .critical ? defaultCriticalVolume : nil
        let keywordPayload = resolveKeywordPayload(from: rule)

        return DeviceRegistrationDTO(
            token: normalizedToken,
            environment: environment,
            regionCodes: resolvedRegions,
            alertMode: resolvedAlertMode,
            soundName: soundName,
            criticalVolume: resolvedVolume,
            isEmergencyOverrideEnabled: rule.isEmergencyOverrideEnabled,
            keywordFilterMode: keywordPayload.mode,
            includeKeywords: keywordPayload.includeKeywords,
            excludeKeywords: keywordPayload.excludeKeywords
        )
    }

    public static func resolveRegionCodes(from subscribedRegions: [SubscribedRegion]) -> [String] {
        guard !subscribedRegions.isEmpty else {
            return [allRegionsCode]
        }

        var orderedCodes: [String] = []
        var seenCodes = Set<String>()

        for region in subscribedRegions {
            let trimmed = region.code.trimmingCharacters(in: .whitespacesAndNewlines)
            let fiveDigitPrefix = String(trimmed.prefix(5))
            guard fiveDigitPrefix.count == 5,
                  fiveDigitPrefix.unicodeScalars.allSatisfy({ ("0"..."9").contains($0) }) else {
                continue
            }

            if fiveDigitPrefix == allRegionsCode {
                return [allRegionsCode]
            }

            if seenCodes.insert(fiveDigitPrefix).inserted {
                orderedCodes.append(fiveDigitPrefix)
                if orderedCodes.count >= maxRegionCodes {
                    break
                }
            }
        }

        return orderedCodes.isEmpty ? [allRegionsCode] : orderedCodes
    }

    public static func sanitizeKeywords(_ rawKeywords: [String]) -> [String] {
        var sanitized: [String] = []
        var seenNormalized = Set<String>()

        for rawValue in rawKeywords {
            let trimmedNFC = rawValue
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .precomposedStringWithCanonicalMapping
            let scalarCount = trimmedNFC.unicodeScalars.count
            guard scalarCount >= 1,
                  scalarCount <= maxKeywordScalars,
                  !containsControlCharacters(trimmedNFC) else {
                continue
            }

            let comparisonKey = trimmedNFC
                .precomposedStringWithCompatibilityMapping
                .lowercased()
            guard !comparisonKey.isEmpty,
                  seenNormalized.insert(comparisonKey).inserted else {
                continue
            }

            sanitized.append(trimmedNFC)
            if sanitized.count >= maxKeywordsPerKind {
                break
            }
        }

        return sanitized
    }

    private struct ResolvedKeywordPayload {
        let mode: String
        let includeKeywords: [String]?
        let excludeKeywords: [String]?
    }

    private static func resolveKeywordPayload(from rule: AlertFilterRule) -> ResolvedKeywordPayload {
        let sanitizedInclude = sanitizeKeywords(rule.includeKeywords.map(\.value))
        let sanitizedExclude = sanitizeKeywords(rule.excludeKeywords.map(\.value))

        switch rule.keywordFilterMode {
        case .disabled:
            return ResolvedKeywordPayload(mode: "none", includeKeywords: nil, excludeKeywords: nil)

        case .excludeMatching:
            guard !sanitizedExclude.isEmpty else {
                return ResolvedKeywordPayload(mode: "none", includeKeywords: nil, excludeKeywords: nil)
            }
            return ResolvedKeywordPayload(
                mode: "block",
                includeKeywords: nil,
                excludeKeywords: sanitizedExclude
            )

        case .includeOnly:
            guard !sanitizedInclude.isEmpty else {
                return ResolvedKeywordPayload(mode: "none", includeKeywords: nil, excludeKeywords: nil)
            }
            return ResolvedKeywordPayload(
                mode: "allow",
                includeKeywords: sanitizedInclude,
                excludeKeywords: nil
            )

        case .includeAndExclude:
            guard !sanitizedInclude.isEmpty || !sanitizedExclude.isEmpty else {
                return ResolvedKeywordPayload(mode: "none", includeKeywords: nil, excludeKeywords: nil)
            }
            return ResolvedKeywordPayload(
                mode: "include_and_exclude",
                includeKeywords: sanitizedInclude,
                excludeKeywords: sanitizedExclude
            )
        }
    }

    private static func containsControlCharacters(_ text: String) -> Bool {
        text.unicodeScalars.contains { scalar in
            scalar.value <= 0x1F || scalar.value == 0x7F
        }
    }
}
