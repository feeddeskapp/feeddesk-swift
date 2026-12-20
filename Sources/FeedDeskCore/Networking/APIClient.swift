import Foundation

package enum HTTPMethod: String, Sendable {
    case get = "GET"
    case post = "POST"
    case patch = "PATCH"
    case delete = "DELETE"
}

package struct EmptyBody: Codable, Sendable, Equatable {
    package init() {}
}

package enum SDKFeatures {
    package static let headerName = "X-FeedDesk-Features"
    package static let supported = ["ai-sender"]
    package static var headerValue: String { supported.joined(separator: ",") }
}

package struct OKResponse: Codable, Sendable, Equatable {
    package var ok: Bool?
}

package final class APIClient: Sendable {
    private let baseURL: URL
    private let key: String
    private let session: URLSession
    private let acceptLanguage: @Sendable () -> String

    package init(baseURL: URL, key: String, session: URLSession, acceptLanguage: @escaping @Sendable () -> String) {
        self.baseURL = baseURL
        self.key = key
        self.session = session
        self.acceptLanguage = acceptLanguage
    }

    package func identify(_ body: IdentifyRequest) async throws -> IdentifyResponse {
        var request = makeRequest(path: "identify", method: "POST", token: nil)
        try attachJSON(body, to: &request)
        return try await send(request)
    }

    package func fetchConfig(token: String) async throws -> RemoteConfig {
        try await send(makeRequest(path: "config", method: "GET", token: token))
    }

    package func uploadAttachment(_ upload: AttachmentUpload, token: String) async throws -> AttachmentResponse {
        var request = makeRequest(path: "attachments", method: "POST", token: token)
        let boundary = "FeedDesk-\(UUID().uuidString)"
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.httpBody = Multipart.body(boundary: boundary, fields: [("kind", upload.kind)], file: upload)
        request.timeoutInterval = 60
        return try await send(request)
    }

    package func submitFeedback(_ body: FeedbackRequest, token: String) async throws -> FeedbackResponse {
        var request = makeRequest(path: "feedback", method: "POST", token: token)
        try attachJSON(body, to: &request)
        return try await send(request)
    }

    package var origin: URL { baseURL }

    package var publishableKey: String { key }

    package func send<Response: Decodable>(
        _ method: HTTPMethod,
        _ path: String,
        query: [URLQueryItem] = [],
        token: String
    ) async throws -> Response {
        try await send(makeRequest(path: path, method: method.rawValue, token: token, query: query))
    }

    package func send<Body: Encodable, Response: Decodable>(
        _ method: HTTPMethod,
        _ path: String,
        body: Body,
        token: String
    ) async throws -> Response {
        var request = makeRequest(path: path, method: method.rawValue, token: token)
        try attachJSON(body, to: &request)
        return try await send(request)
    }

    private func makeRequest(path: String, method: String, token: String?, query: [URLQueryItem] = []) -> URLRequest {
        var url = baseURL.appendingPathComponent("sdk/v1").appendingPathComponent(path)
        let items = query.filter { $0.value?.isEmpty == false }
        if !items.isEmpty, var components = URLComponents(url: url, resolvingAgainstBaseURL: false) {
            components.queryItems = items
            url = components.url ?? url
        }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = 30
        request.setValue(key, forHTTPHeaderField: "X-FeedDesk-Key")
        request.setValue(SDKFeatures.headerValue, forHTTPHeaderField: SDKFeatures.headerName)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(acceptLanguage(), forHTTPHeaderField: "Accept-Language")
        if let token {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        return request
    }

    private func attachJSON<Body: Encodable>(_ body: Body, to request: inout URLRequest) throws {
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(body)
    }

    private func send<Response: Decodable>(_ request: URLRequest) async throws -> Response {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch let error as URLError {
            throw FeedDeskError.from(error)
        }
        guard let http = response as? HTTPURLResponse else {
            throw FeedDeskError.invalidResponse
        }
        guard (200..<300).contains(http.statusCode) else {
            throw FeedDeskError.from(status: http.statusCode, body: data)
        }
        do {
            return try JSONDecoder().decode(Response.self, from: data)
        } catch {
            throw FeedDeskError.invalidResponse
        }
    }
}
