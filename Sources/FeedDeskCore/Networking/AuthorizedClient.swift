import Foundation

package protocol AuthorizedRequesting: Sendable {
    func get<Response: Decodable & Sendable>(_ path: String, query: [URLQueryItem]) async throws -> Response
    func send<Body: Encodable & Sendable, Response: Decodable & Sendable>(_ method: HTTPMethod, _ path: String, body: Body) async throws -> Response
    func upload(_ upload: AttachmentUpload) async throws -> AttachmentResponse
}

extension AuthorizedRequesting {
    package func get<Response: Decodable & Sendable>(_ path: String) async throws -> Response {
        try await get(path, query: [])
    }
}

package struct AuthorizedClient: AuthorizedRequesting {
    private let api: APIClient
    private let sessions: SessionManager

    package init(api: APIClient, sessions: SessionManager) {
        self.api = api
        self.sessions = sessions
    }

    package func get<Response: Decodable & Sendable>(_ path: String, query: [URLQueryItem]) async throws -> Response {
        let api = self.api
        return try await sessions.authorized { token in
            try await api.send(.get, path, query: query, token: token)
        }
    }

    package func send<Body: Encodable & Sendable, Response: Decodable & Sendable>(_ method: HTTPMethod, _ path: String, body: Body) async throws -> Response {
        let api = self.api
        return try await sessions.authorized { token in
            try await api.send(method, path, body: body, token: token)
        }
    }

    package func upload(_ upload: AttachmentUpload) async throws -> AttachmentResponse {
        let api = self.api
        return try await sessions.authorized { token in
            try await api.uploadAttachment(upload, token: token)
        }
    }
}
