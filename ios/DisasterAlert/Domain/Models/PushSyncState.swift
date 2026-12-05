import Foundation

public enum APNsEnvironment: String, Codable, Equatable, Sendable {
    case sandbox
    case production

    public var displayName: String {
        switch self {
        case .sandbox:
            return "Sandbox"
        case .production:
            return "Production"
        }
    }
}

public enum PushAlertMode: String, Codable, Equatable, Sendable {
    case normal
    case critical
}

public enum PushAuthorizationState: Equatable, Sendable {
    case notDetermined
    case authorized
    case denied
}

public enum PushSyncState: Equatable, Sendable {
    case idle
    case registering
    case registered(syncedAt: Date)
    case unregistered
    case permissionDenied
    case tokenUnavailable(detail: String)
    case failed(message: String)
}
