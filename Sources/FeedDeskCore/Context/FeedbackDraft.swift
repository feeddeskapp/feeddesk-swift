package struct FeedbackDraft: Sendable, Equatable {
    package var type: FeedbackType
    package var message: String
    package var title: String?
    package var rating: Int?
    package var email: String?
    package var screenshot: AttachmentUpload?
    package var device: DeviceSnapshot
    package var screen: String?

    package init(
        type: FeedbackType,
        message: String,
        title: String? = nil,
        rating: Int? = nil,
        email: String? = nil,
        screenshot: AttachmentUpload? = nil,
        device: DeviceSnapshot = .current(),
        screen: String? = nil
    ) {
        self.type = type
        self.message = message
        self.title = title
        self.rating = rating
        self.email = email
        self.screenshot = screenshot
        self.device = device
        self.screen = screen
    }
}
