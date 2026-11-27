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
    let screenshot: UIImage?
    let device: DeviceSnapshot
    let screen: String?

    init(
        hubs: FeedDeskCenter.Hubs,
        navigator: FeedDeskNavigator,
        feedback: FeedbackFlowModel,
        screenshot: UIImage?,
        device: DeviceSnapshot,
        screen: String?
    ) {
        let engine = hubs.engine
        self.engine = engine
        self.hubs = hubs
        self.navigator = navigator
        self.feedback = feedback
        self.screenshot = screenshot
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

    func makeThread(conversationId: String?) -> ChatThreadModel {
        let engine = self.engine
        let device = self.device
        let screen = self.screen
        let inbox = hubs.inbox
        return ChatThreadModel(
            conversationId: conversationId,
            hub: hubs.chat,
            service: engine.chat,
            screenshot: screenshot,
            contextProvider: { engine.conversationContext(device: device, screen: screen) },
            onRead: { [weak inbox] id in inbox?.markSeen(conversationId: id) }
        )
    }
}
#endif
