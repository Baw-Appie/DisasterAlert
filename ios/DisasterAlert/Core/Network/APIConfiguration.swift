import Foundation

public enum APIConfiguration {
    public static let defaultBaseURLString = "https://disasteralert.appie.dev"
    public static let customBaseURLUserDefaultsKey = "com.undefined.DisasterAlert.customAPIBaseURL.v1"
    public static let developerModeUserDefaultsKey = "com.undefined.DisasterAlert.isDeveloperModeEnabled.v1"

    public static func isDeveloperModeEnabled(
        userDefaults: UserDefaults = .standard,
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> Bool {
        if let envOverride = environment["DISASTER_ALERT_DEVELOPER_MODE"]?
            .trimmingCharacters(in: .whitespacesAndNewlines) {
            if envOverride == "1" || envOverride.lowercased() == "true" {
                return true
            }
            if envOverride == "0" || envOverride.lowercased() == "false" {
                return false
            }
        }
        return userDefaults.bool(forKey: developerModeUserDefaultsKey)
    }

    public static func setDeveloperModeEnabled(
        _ isEnabled: Bool,
        userDefaults: UserDefaults = .standard
    ) {
        userDefaults.set(isEnabled, forKey: developerModeUserDefaultsKey)
    }

    public static func currentBaseURL(
        userDefaults: UserDefaults = .standard,
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> URL {
        if isDeveloperModeEnabled(userDefaults: userDefaults, environment: environment),
           let customRaw = userDefaults.string(forKey: customBaseURLUserDefaultsKey),
           let customURL = validatedHTTPURL(from: customRaw) {
            return customURL
        }

        if let envRaw = environment["DISASTER_ALERT_API_BASE_URL"],
           let envURL = validatedHTTPURL(from: envRaw) {
            return envURL
        }

        if let plistRaw = Bundle.main.object(forInfoDictionaryKey: "DisasterAlertAPIBaseURL") as? String,
           let plistURL = validatedHTTPURL(from: plistRaw) {
            return plistURL
        }

        return validatedHTTPURL(from: defaultBaseURLString) ?? URL(fileURLWithPath: "/")
    }

    public static func saveCustomBaseURL(
        _ rawURLString: String,
        userDefaults: UserDefaults = .standard
    ) -> Bool {
        let trimmed = rawURLString.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            userDefaults.removeObject(forKey: customBaseURLUserDefaultsKey)
            return true
        }
        guard let candidateURL = validatedHTTPURL(from: trimmed) else {
            return false
        }
        userDefaults.set(candidateURL.absoluteString, forKey: customBaseURLUserDefaultsKey)
        return true
    }

    private static func validatedHTTPURL(from rawString: String) -> URL? {
        let trimmed = rawString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              var components = URLComponents(string: trimmed),
              let scheme = components.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = components.host,
              !host.isEmpty else {
            return nil
        }

        if components.path == "/" {
            components.path = ""
        } else if components.path.hasSuffix("/") {
            components.path = String(components.path.dropLast())
        }

        return components.url
    }
}
