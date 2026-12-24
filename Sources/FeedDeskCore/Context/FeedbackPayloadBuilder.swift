import Foundation

package struct FeedbackPayloadBuilder: Sendable {
    package static let maxMessageLength = 5000
    package static let maxTitleLength = 200

    private let masker = PIIMasker()

    package init() {}

    package func build(
        draft: FeedbackDraft,
        attachmentIds: [String],
        environment: ClientEnvironment,
        logs: FeedbackLogs,
        maskingEnabled: Bool
    ) -> FeedbackRequest {
        let maskCards: (String) -> String = maskingEnabled ? { masker.maskCardsOnly($0) } : { $0 }

        let title = draft.type == .general ? nil : draft.title.flatMap(Self.nonEmpty).map { maskCards(String($0.prefix(Self.maxTitleLength))) }
        let rating = draft.type == .general ? draft.rating.flatMap { (1...5).contains($0) ? $0 : nil } : nil
        let message = maskCards(String(draft.message.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Self.maxMessageLength)))

        let context = buildContext(device: draft.device, screen: draft.screen, environment: environment, maskingEnabled: maskingEnabled)

        return FeedbackRequest(
            type: draft.type,
            message: message,
            title: title,
            rating: rating,
            email: draft.email.flatMap(Self.nonEmpty),
            attachmentIds: attachmentIds,
            context: context,
            logs: maskLogs(logs, maskingEnabled: maskingEnabled)
        )
    }

    package func maskLogs(_ logs: FeedbackLogs, maskingEnabled: Bool) -> FeedbackLogs {
        let maskText: (String) -> String = maskingEnabled ? { masker.mask($0) } : { $0 }
        let maskObject: ([String: FeedDeskValue]) -> [String: FeedDeskValue] = maskingEnabled ? { masker.mask($0) } : { $0 }

        return FeedbackLogs(
            console: logs.console.suffix(ContextRecorder.capacity).map { entry in
                var entry = entry
                entry.message = maskText(entry.message)
                return entry
            },
            network: logs.network.suffix(ContextRecorder.capacity).map { entry in
                var entry = entry
                entry.url = maskText(masker.maskQuery(in: entry.url))
                entry.error = entry.error.map(maskText)
                return entry
            },
            breadcrumbs: logs.breadcrumbs.suffix(ContextRecorder.capacity).map { entry in
                var entry = entry
                entry.message = maskText(entry.message)
                entry.data = entry.data.map(maskObject)
                return entry
            }
        )
    }

    package func buildContext(
        device: DeviceSnapshot,
        screen: String?,
        environment: ClientEnvironment,
        maskingEnabled: Bool
    ) -> FeedbackContext {
        FeedbackContext(
            device: device.device,
            deviceModel: device.deviceModel,
            os: device.os,
            osVersion: device.osVersion,
            appVersion: environment.appVersion,
            buildNumber: environment.buildNumber,
            screen: screen.map { maskingEnabled ? masker.mask($0) : $0 },
            locale: environment.locale,
            timezone: environment.timezone,
            viewport: device.viewport,
            sdk: environment.sdk,
            custom: nil
        )
    }

    private static func nonEmpty(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
