import Foundation

package struct IdentifyRequest: Codable, Sendable, Equatable {
    package var anonymousId: String
    package var userId: String?
    package var email: String?
    package var name: String?
    package var traits: [String: FeedDeskValue]?
    package var revenueCatAppUserId: String?
    package var adaptyProfileId: String?
    package var locale: String
    package var timezone: String
    package var country: String?
    package var platform: String
    package var appVersion: String?
    package var marketingOptIn: Bool?
}

package struct IdentifyResponse: Codable, Sendable, Equatable {
    package var endUserId: String
    package var token: String
    package var expiresAt: String
    package var config: RemoteConfig
}

package struct AttachmentResponse: Codable, Sendable, Equatable {
    package var id: String
    package var url: String?
    package var width: Int?
    package var height: Int?
}

package struct FeedbackResponse: Codable, Sendable, Equatable {
    package var id: String
    package var number: Int?
}

package struct AttachmentUpload: Sendable, Equatable {
    package var data: Data
    package var mimeType: String
    package var fileName: String
    package var kind: String

    package init(data: Data, mimeType: String, fileName: String, kind: String) {
        self.data = data
        self.mimeType = mimeType
        self.fileName = fileName
        self.kind = kind
    }
}
