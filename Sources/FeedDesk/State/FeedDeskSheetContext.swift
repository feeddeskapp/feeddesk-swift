#if canImport(UIKit)
import FeedDeskCore
import SwiftUI
import UIKit

@MainActor
final class FeedDeskSheetContext {
    let engine: FeedDeskEngine
    let hubs: FeedDeskCenter.Hubs
    let navigator: FeedDeskNavigator
    let feedback: FeedbackFlowModel
    let board: BoardModel
    let roadmap: RemoteResource<RoadmapBoard>
    let changelog: RemoteResource<ChangelogPage>
    private let captureScreenshot: () -> UIImage?
    let device: DeviceSnapshot
    let screen: String?

    init(
        hubs: FeedDeskCenter.Hubs,
        navigator: FeedDeskNavigator,
        feedback: FeedbackFlowModel,
        captureScreenshot: @escaping () -> UIImage?,
        device: DeviceSnapshot,
        screen: String?
    ) {
        let engine = hubs.engine
        self.engine = engine
        self.hubs = hubs
        self.navigator = navigator
        self.feedback = feedback
        self.captureScreenshot = captureScreenshot
        self.device = device
        self.screen = screen
        let service = engine.board
        board = BoardModel(service: service)
        roadmap = RemoteResource { try await service.roadmap() }
        changelog = RemoteResource { try await service.changelog() }
    }

    func makeBoardDetail(id: String, placeholder: BoardItem?) -> BoardDetailModel {
        BoardDetailModel(itemId: id, placeholder: placeholder, service: engine.board) { [weak board] item in
            board?.update(item)
        }
    }

    func makeMyFeedbackDetail(_ id: String) -> RemoteResource<MyFeedbackDetail> {
        let service = engine.myFeedback
        return RemoteResource { try await service.detail(id: id) }
    }

    func makeNewRequest() -> NewRequestModel {
        NewRequestModel(engine: engine, device: device, screen: screen)
    }

    private(set) lazy var chatThread: ChatThreadModel = {
        let engine = self.engine
        let device = self.device
        let screen = self.screen
        let inbox = hubs.inbox
        return ChatThreadModel(
            hub: hubs.chat,
            service: engine.chat,
            captureScreenshot: captureScreenshot,
            sendMessage: { try await engine.sendChatMessage(body: $0, attachmentIds: $1, device: device, screen: screen) },
            onRead: { [weak inbox] in inbox?.markChatSeen() }
        )
    }()
}
#endif
