import Foundation

public enum DeviceRegistrationError: LocalizedError, Equatable, Sendable {
    case invalidToken
    case invalidEndpoint
    case networkUnavailable
    case badRequest(detail: String?)
    case payloadTooLarge
    case rateLimited
    case serviceUnavailable(detail: String?)
    case upstreamUnavailable
    case serverError(statusCode: Int)

    public var errorDescription: String? {
        switch self {
        case .invalidToken:
            return "유효한 APNs 기기 토큰 형식이 아닙니다."
        case .invalidEndpoint:
            return "API 서버 주소 형식이 올바르지 않습니다. 설정에서 서버 주소를 확인해주세요."
        case .networkUnavailable:
            return "서버와 연결할 수 없습니다. Node.js 서버 실행 상태와 네트워크 연결을 확인한 뒤 다시 시도해주세요."
        case .badRequest(let detail):
            return detail ?? "기기 등록 요청 형식이 올바르지 않습니다."
        case .payloadTooLarge:
            return "등록할 알림 설정 크기가 제한(8KB)을 초과했습니다. 키워드 또는 지역 수를 줄여주세요."
        case .rateLimited:
            return "기기 설정 동기화 요청이 잠시 제한되었습니다. 잠시 후 다시 시도해주세요."
        case .serviceUnavailable(let detail):
            return detail ?? "현재 서버에서 기기 등록을 처리할 수 없습니다. 잠시 후 다시 시도해주세요."
        case .upstreamUnavailable:
            return "서버 게이트웨이 응답이 지연되고 있습니다. 잠시 후 다시 시도해주세요."
        case .serverError(let statusCode):
            return "서버 기기 등록 처리 중 오류가 발생했습니다. (HTTP \(statusCode))"
        }
    }
}

public protocol DeviceRegistrationRepositoryProtocol: Sendable {
    func registerDevice(_ payload: DeviceRegistrationDTO) async throws
    func unregisterDevice(token: String) async throws
}

public struct RemoteDeviceRegistrationRepository: DeviceRegistrationRepositoryProtocol {
    public static let maxRequestBodyBytes = 8_192

    private let apiClient: APIClient

    public init(apiClient: APIClient = APIClient()) {
        self.apiClient = apiClient
    }

    public func registerDevice(_ payload: DeviceRegistrationDTO) async throws {
        guard APNsTokenFormatter.normalizeHexToken(payload.token) != nil else {
            throw DeviceRegistrationError.invalidToken
        }

        let encodedBody = try JSONEncoder().encode(payload)
        guard encodedBody.count <= Self.maxRequestBodyBytes else {
            throw DeviceRegistrationError.payloadTooLarge
        }

        let response = try await performSend(
            method: "PUT",
            path: "/v1/devices",
            body: payload
        )
        try Self.validateResponse(response)
    }

    public func unregisterDevice(token: String) async throws {
        guard let normalizedToken = APNsTokenFormatter.normalizeHexToken(token) else {
            throw DeviceRegistrationError.invalidToken
        }

        let response = try await performSend(
            method: "DELETE",
            path: "/v1/devices",
            body: DeviceUnregistrationDTO(token: normalizedToken)
        )
        try Self.validateResponse(response)
    }

    private func performSend<Body: Encodable>(
        method: String,
        path: String,
        body: Body
    ) async throws -> RawHTTPResponse {
        do {
            return try await apiClient.sendJSON(method: method, path: path, body: body)
        } catch is CancellationError {
            throw CancellationError()
        } catch let repoError as AlertRepositoryError {
            switch repoError {
            case .invalidEndpoint:
                throw DeviceRegistrationError.invalidEndpoint
            case .networkUnavailable:
                throw DeviceRegistrationError.networkUnavailable
            default:
                throw DeviceRegistrationError.networkUnavailable
            }
        }
    }

    private static func validateResponse(_ response: RawHTTPResponse) throws {
        guard !(200...299).contains(response.statusCode) else {
            return
        }

        let detail = APIClient.decodeServerErrorMessage(from: response.body)
        switch response.statusCode {
        case 400:
            throw DeviceRegistrationError.badRequest(detail: detail)
        case 413:
            throw DeviceRegistrationError.payloadTooLarge
        case 429:
            throw DeviceRegistrationError.rateLimited
        case 502, 504:
            throw DeviceRegistrationError.upstreamUnavailable
        case 503:
            throw DeviceRegistrationError.serviceUnavailable(detail: detail)
        default:
            throw DeviceRegistrationError.serverError(statusCode: response.statusCode)
        }
    }
}

public protocol DeviceTokenStoreProtocol {
    func loadToken() -> String?
    func saveToken(_ token: String?)
}

public final class UserDefaultsDeviceTokenStore: DeviceTokenStoreProtocol {
    private let userDefaults: UserDefaults
    private let storageKey = "com.undefined.disasteralert.apnsDeviceToken.v1"

    public init(userDefaults: UserDefaults = .standard) {
        self.userDefaults = userDefaults
    }

    public func loadToken() -> String? {
        guard let rawToken = userDefaults.string(forKey: storageKey) else {
            return nil
        }
        return APNsTokenFormatter.normalizeHexToken(rawToken)
    }

    public func saveToken(_ token: String?) {
        if let token, let normalized = APNsTokenFormatter.normalizeHexToken(token) {
            userDefaults.set(normalized, forKey: storageKey)
        } else {
            userDefaults.removeObject(forKey: storageKey)
        }
    }
}
