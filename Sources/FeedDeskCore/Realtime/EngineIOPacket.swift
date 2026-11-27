import Foundation

package struct EngineIOHandshake: Codable, Sendable, Equatable {
    package var sid: String
    package var upgrades: [String]
    package var pingInterval: Int
    package var pingTimeout: Int
    package var maxPayload: Int?

    package init(sid: String, upgrades: [String] = [], pingInterval: Int, pingTimeout: Int, maxPayload: Int? = nil) {
        self.sid = sid
        self.upgrades = upgrades
        self.pingInterval = pingInterval
        self.pingTimeout = pingTimeout
        self.maxPayload = maxPayload
    }
}

package enum EngineIOPacket: Sendable, Equatable {
    case open(EngineIOHandshake)
    case close
    case ping(String)
    case pong(String)
    case message(String)
    case upgrade
    case noop

    package static func decode(_ text: String) -> EngineIOPacket? {
        guard let first = text.first else { return nil }
        let rest = String(text.dropFirst())
        switch first {
        case "0":
            guard let handshake = try? JSONDecoder().decode(EngineIOHandshake.self, from: Data(rest.utf8)) else { return nil }
            return .open(handshake)
        case "1": return .close
        case "2": return .ping(rest)
        case "3": return .pong(rest)
        case "4": return .message(rest)
        case "5": return .upgrade
        case "6": return .noop
        default: return nil
        }
    }

    package var encoded: String {
        switch self {
        case .open(let handshake):
            let data = (try? JSONEncoder().encode(handshake)) ?? Data("{}".utf8)
            return "0" + String(decoding: data, as: UTF8.self)
        case .close: return "1"
        case .ping(let payload): return "2" + payload
        case .pong(let payload): return "3" + payload
        case .message(let payload): return "4" + payload
        case .upgrade: return "5"
        case .noop: return "6"
        }
    }
}
