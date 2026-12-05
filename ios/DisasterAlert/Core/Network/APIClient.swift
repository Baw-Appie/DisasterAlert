import Foundation

public protocol HTTPDataFetching: Sendable {
    func data(for request: URLRequest) async throws -> (Data, URLResponse)
}

extension URLSession: HTTPDataFetching {}

public struct RawHTTPResponse: Sendable {
    public let statusCode: Int
    public let body: Data

    public init(statusCode: Int, body: Data) {
        self.statusCode = statusCode
        self.body = body
    }
}

private struct ServerErrorPayload: Decodable {
    let error: String?
    let message: String?
}

public struct APIClient: Sendable {
    private let session: HTTPDataFetching
    private let baseURLProvider: @Sendable () -> URL
    private let requestTimeout: TimeInterval

    public init(
        session: HTTPDataFetching = URLSession.shared,
        baseURLProvider: @escaping @Sendable () -> URL = { APIConfiguration.currentBaseURL() },
        requestTimeout: TimeInterval = 15
    ) {
        self.session = session
        self.baseURLProvider = baseURLProvider
        self.requestTimeout = requestTimeout
    }

    public func getJSON<Response: Decodable>(
        path: String,
        queryItems: [URLQueryItem] = []
    ) async throws -> Response {
        let requestURL = try makeEndpointURL(path: path, queryItems: queryItems)
        var request = URLRequest(url: requestURL, timeoutInterval: requestTimeout)
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let responseBytes: Data
        let urlResponse: URLResponse
        do {
            (responseBytes, urlResponse) = try await session.data(for: request)
        } catch {
            throw AlertRepositoryError.networkUnavailable
        }

        guard let httpResponse = urlResponse as? HTTPURLResponse else {
            throw AlertRepositoryError.invalidResponse
        }

        try validateStatusCode(httpResponse.statusCode, responseBytes: responseBytes)

        do {
            return try Self.makeJSONDecoder().decode(Response.self, from: responseBytes)
        } catch {
            throw AlertRepositoryError.invalidResponse
        }
    }

    public func sendJSON<Body: Encodable>(
        method: String,
        path: String,
        body: Body
    ) async throws -> RawHTTPResponse {
        let requestURL = try makeEndpointURL(path: path, queryItems: [])
        var request = URLRequest(url: requestURL, timeoutInterval: requestTimeout)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = try JSONEncoder().encode(body)

        let responseBytes: Data
        let urlResponse: URLResponse
        do {
            (responseBytes, urlResponse) = try await session.data(for: request)
        } catch is CancellationError {
            throw CancellationError()
        } catch let urlError as URLError where urlError.code == .cancelled {
            throw CancellationError()
        } catch {
            throw AlertRepositoryError.networkUnavailable
        }

        guard let httpResponse = urlResponse as? HTTPURLResponse else {
            throw AlertRepositoryError.invalidResponse
        }

        return RawHTTPResponse(statusCode: httpResponse.statusCode, body: responseBytes)
    }

    public static func decodeServerErrorMessage(from responseBytes: Data) -> String? {
        guard !responseBytes.isEmpty else {
            return nil
        }
        return (try? JSONDecoder().decode(ServerErrorPayload.self, from: responseBytes))?.message
    }

    private func makeEndpointURL(path: String, queryItems: [URLQueryItem]) throws -> URL {
        let baseURL = baseURLProvider()
        guard var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false) else {
            throw AlertRepositoryError.invalidEndpoint
        }

        let normalizedBasePath = components.path.hasSuffix("/")
            ? String(components.path.dropLast())
            : components.path
        let normalizedSubpath = path.hasPrefix("/") ? path : "/\(path)"
        components.path = normalizedBasePath + normalizedSubpath

        let nonEmptyItems = queryItems.filter { item in
            guard let value = item.value else { return false }
            return !value.isEmpty
        }
        components.queryItems = nonEmptyItems.isEmpty ? nil : nonEmptyItems

        guard let resolvedURL = components.url else {
            throw AlertRepositoryError.invalidEndpoint
        }
        return resolvedURL
    }

    private func validateStatusCode(_ statusCode: Int, responseBytes: Data) throws {
        guard !(200...299).contains(statusCode) else {
            return
        }

        let serverPayload = try? JSONDecoder().decode(ServerErrorPayload.self, from: responseBytes)
        switch statusCode {
        case 400:
            throw AlertRepositoryError.badRequest(detail: serverPayload?.message)
        case 503:
            throw AlertRepositoryError.serviceUnavailable(detail: serverPayload?.message)
        case 502, 504:
            throw AlertRepositoryError.upstreamUnavailable
        default:
            throw AlertRepositoryError.serverError(statusCode: statusCode)
        }
    }

    public static func makeJSONDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoderInstance in
            let container = try decoderInstance.singleValueContainer()
            let rawText = try container.decode(String.self)
            if let parsedDate = parseISO8601Date(rawText) {
                return parsedDate
            }
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Invalid ISO8601 date string: \(rawText)"
            )
        }
        return decoder
    }

    public static func parseISO8601Date(_ rawText: String) -> Date? {
        let fractionalFormatter = ISO8601DateFormatter()
        fractionalFormatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let parsed = fractionalFormatter.date(from: rawText) {
            return parsed
        }

        let standardFormatter = ISO8601DateFormatter()
        standardFormatter.formatOptions = [.withInternetDateTime]
        return standardFormatter.date(from: rawText)
    }
}
