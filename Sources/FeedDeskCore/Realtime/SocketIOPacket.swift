import Foundation

package struct SocketIOPacket: Sendable, Equatable {
    package enum Kind: Int, Sendable {
        case connect = 0
        case disconnect = 1
        case event = 2
        case ack = 3
        case connectError = 4
        case binaryEvent = 5
        case binaryAck = 6
    }

    package var kind: Kind
    package var namespace: String
    package var ackId: Int?
    package var payload: String?

    package init(kind: Kind, namespace: String = "/", ackId: Int? = nil, payload: String? = nil) {
        self.kind = kind
        self.namespace = namespace
        self.ackId = ackId
        self.payload = payload
    }

    package static func decode(_ text: String) -> SocketIOPacket? {
        var index = text.startIndex
        guard index < text.endIndex, let rawKind = text[index].wholeNumberValue, let kind = Kind(rawValue: rawKind) else {
            return nil
        }
        index = text.index(after: index)

        if kind == .binaryEvent || kind == .binaryAck {
            guard let dash = text[index...].firstIndex(of: "-") else { return nil }
            index = text.index(after: dash)
        }

        var namespace = "/"
        if index < text.endIndex, text[index] == "/" {
            if let comma = text[index...].firstIndex(of: ",") {
                namespace = String(text[index..<comma])
                index = text.index(after: comma)
            } else {
                namespace = String(text[index...])
                index = text.endIndex
            }
        }

        var digits = ""
        while index < text.endIndex, text[index].isASCII, text[index].isNumber {
            digits.append(text[index])
            index = text.index(after: index)
        }

        let payload = index < text.endIndex ? String(text[index...]) : nil
        return SocketIOPacket(kind: kind, namespace: namespace, ackId: Int(digits), payload: payload)
    }

    package var encoded: String {
        var text = String(kind.rawValue)
        if namespace != "/" {
            text += namespace + ","
        }
        if let ackId {
            text += String(ackId)
        }
        if let payload {
            text += payload
        }
        return text
    }

    package var engineEncoded: String {
        EngineIOPacket.message(encoded).encoded
    }

    package static func connect<Auth: Encodable>(namespace: String, auth: Auth) -> SocketIOPacket {
        let data = (try? JSONEncoder().encode(auth)) ?? Data("{}".utf8)
        return SocketIOPacket(kind: .connect, namespace: namespace, payload: String(decoding: data, as: UTF8.self))
    }

    package static func event<Value: Encodable>(namespace: String, name: String, data: Value, ackId: Int? = nil) throws -> SocketIOPacket {
        let payload = try JSONEncoder().encode(EventArguments(name: name, value: data))
        return SocketIOPacket(kind: .event, namespace: namespace, ackId: ackId, payload: String(decoding: payload, as: UTF8.self))
    }

    package var eventName: String? {
        guard kind == .event, let payload else { return nil }
        return try? JSONDecoder().decode(EventName.self, from: Data(payload.utf8)).name
    }

    package func eventData<Value: Decodable>(_ type: Value.Type) throws -> Value {
        guard let payload else { throw FeedDeskError.invalidResponse }
        let arguments = try JSONDecoder().decode(EventArguments<Value>.self, from: Data(payload.utf8))
        guard let value = arguments.value else { throw FeedDeskError.invalidResponse }
        return value
    }

    package var errorMessage: String? {
        guard kind == .connectError, let payload else { return nil }
        if let body = try? JSONDecoder().decode(ConnectErrorBody.self, from: Data(payload.utf8)) {
            return body.message
        }
        return try? JSONDecoder().decode(String.self, from: Data(payload.utf8))
    }
}

private struct ConnectErrorBody: Decodable {
    let message: String
}

private struct EventName: Decodable {
    let name: String

    init(from decoder: Decoder) throws {
        var container = try decoder.unkeyedContainer()
        name = try container.decode(String.self)
    }
}

private struct EventArguments<Value> {
    let name: String
    let value: Value?
}

extension EventArguments: Decodable where Value: Decodable {
    init(from decoder: Decoder) throws {
        var container = try decoder.unkeyedContainer()
        name = try container.decode(String.self)
        value = container.isAtEnd ? nil : try container.decode(Value.self)
    }
}

extension EventArguments: Encodable where Value: Encodable {
    func encode(to encoder: Encoder) throws {
        var container = encoder.unkeyedContainer()
        try container.encode(name)
        if let value {
            try container.encode(value)
        }
    }
}
