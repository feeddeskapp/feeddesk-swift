import Foundation

public enum FeedDeskError: Error, Equatable, Sendable {
    case notConfigured
    case invalidKey
    case sessionExpired
    case planLimitReached
    case validation(String?)
    case rateLimited
    case offline
    case transport(Int)
    case server(status: Int, code: String?)
    case invalidResponse

    package static func from(status: Int, body: Data) -> FeedDeskError {
        let payload = try? JSONDecoder().decode(APIErrorBody.self, from: body)
        switch payload?.code {
        case "INVALID_KEY": return .invalidKey
        case "SDK_SESSION_EXPIRED": return .sessionExpired
        case "PLAN_LIMIT_REACHED": return .planLimitReached
        case "RATE_LIMITED": return .rateLimited
        case "VALIDATION_ERROR": return .validation(payload?.message)
        default: break
        }
        switch status {
        case 400, 422: return .validation(payload?.message)
        case 401: return .sessionExpired
        case 402: return .planLimitReached
        case 403: return .invalidKey
        case 429: return .rateLimited
        default: return .server(status: status, code: payload?.code)
        }
    }

    package static func from(_ error: URLError) -> FeedDeskError {
        switch error.code {
        case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed, .internationalRoamingOff:
            return .offline
        default:
            return .transport(error.errorCode)
        }
    }
}

struct APIErrorBody: Decodable {
    let statusCode: Int?
    let code: String?
    let message: String?

    private enum CodingKeys: String, CodingKey {
        case statusCode, code, message
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        statusCode = try? container.decodeIfPresent(Int.self, forKey: .statusCode)
        code = try? container.decodeIfPresent(String.self, forKey: .code)
        if let text = try? container.decodeIfPresent(String.self, forKey: .message) {
            message = text
        } else if let list = try? container.decodeIfPresent([String].self, forKey: .message) {
            message = list.joined(separator: "\n")
        } else {
            message = nil
        }
    }
}
