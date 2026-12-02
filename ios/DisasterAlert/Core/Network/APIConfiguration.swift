import Foundation

public enum APIConfiguration {
    public static let defaultBaseURLString = "http://127.0.0.1:3000"
    public static let customBaseURLUserDefaultsKey = "com.undefined.DisasterAlert.apiBaseURL"

    public static func currentBaseURL(userDefaults: UserDefaults = .standard) -> URL {
        if let customRaw = userDefaults.string(forKey: customBaseURLUserDefaultsKey)?
            .trimmingCharacters(in: .whitespacesAndNewlines),
           !customRaw.isEmpty,
           let customURL = URL(string: customRaw),
           let scheme = customURL.scheme?.lowercased(),
           scheme == "http" || scheme == "https" {
            return customURL
        }

        if let envRaw = ProcessInfo.processInfo.environment["DISASTER_ALERT_API_BASE_URL"]?
            .trimmingCharacters(in: .whitespacesAndNewlines),
           !envRaw.isEmpty,
           let envURL = URL(string: envRaw) {
            return envURL
        }

        if let plistRaw = Bundle.main.object(forInfoDictionaryKey: "DisasterAlertAPIBaseURL") as? String,
           let plistURL = URL(string: plistRaw.trimmingCharacters(in: .whitespacesAndNewlines)) {
            return plistURL
        }

        return URL(string: defaultBaseURLString) ?? URL(fileURLWithPath: "/")
    }

    public static func saveCustomBaseURL(_ rawURLString: String, userDefaults: UserDefaults = .standard) -> Bool {
        let trimmed = rawURLString.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            userDefaults.removeObject(forKey: customBaseURLUserDefaultsKey)
            return true
        }
        guard let candidateURL = URL(string: trimmed),
              let scheme = candidateURL.scheme?.lowercased(),
              (scheme == "http" || scheme == "https"),
              candidateURL.host != nil else {
            return false
        }
        userDefaults.set(trimmed, forKey: customBaseURLUserDefaultsKey)
        return true
    }
}
