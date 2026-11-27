#if canImport(UIKit)
import FeedDeskCore
import SwiftUI

@MainActor
final class BoardModel: ObservableObject {
    @Published private(set) var state = BoardListState()
    @Published private(set) var isLoading = false
    @Published private(set) var isLoadingMore = false
    @Published private(set) var failure: FeedDeskError?
    @Published private(set) var hasLoaded = false
    @Published private(set) var voteFailed = false
    @Published var sort: BoardSort = .votes {
        didSet {
            guard sort != oldValue else { return }
            Task { await reload() }
        }
    }
    @Published var query = "" {
        didSet {
            guard query != oldValue else { return }
            scheduleSearch()
        }
    }

    private let service: BoardServicing
    private var searchTask: Task<Void, Never>?
    private var generation = 0

    init(service: BoardServicing) {
        self.service = service
    }

    func loadIfNeeded() async {
        guard !hasLoaded, !isLoading else { return }
        await reload()
    }

    func reload() async {
        generation += 1
        let current = generation
        isLoading = state.items.isEmpty
        failure = nil
        do {
            let page = try await service.list(sort: sort, query: query, cursor: nil)
            guard current == generation else { return }
            state.replace(with: page)
            hasLoaded = true
        } catch {
            guard current == generation else { return }
            failure = (error as? FeedDeskError) ?? .invalidResponse
        }
        isLoading = false
    }

    func loadMoreIfNeeded(after item: BoardItem) {
        guard item.id == state.items.last?.id, state.hasMore, !isLoadingMore, !isLoading else { return }
        let cursor = state.nextCursor
        let current = generation
        isLoadingMore = true
        Task {
            if let page = try? await service.list(sort: sort, query: query, cursor: cursor), current == generation {
                state.append(page)
            }
            isLoadingMore = false
        }
    }

    func toggleVote(id: String) {
        guard let pending = state.beginToggle(id: id) else { return }
        voteFailed = false
        let service = self.service
        Task {
            do {
                let result = pending.intent == .vote ? try await service.vote(id: id) : try await service.unvote(id: id)
                state.confirm(pending, result: result)
            } catch {
                state.rollback(pending)
                voteFailed = true
            }
        }
    }

    func update(_ item: BoardItem) {
        state.upsert(item)
    }

    func didCreateRequest() async {
        await reload()
    }

    private func scheduleSearch() {
        searchTask?.cancel()
        searchTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 350_000_000)
            guard !Task.isCancelled else { return }
            await self?.reload()
        }
    }
}

@MainActor
final class BoardDetailModel: ObservableObject {
    @Published private(set) var detail: BoardDetail?
    @Published private(set) var failure: FeedDeskError?
    @Published private(set) var isVoting = false
    @Published private(set) var voteFailed = false

    let itemId: String
    private let service: BoardServicing
    private let onChange: (BoardItem) -> Void

    init(itemId: String, placeholder: BoardItem?, service: BoardServicing, onChange: @escaping (BoardItem) -> Void) {
        self.itemId = itemId
        self.service = service
        self.onChange = onChange
        self.detail = placeholder.map { BoardDetail(item: $0, comments: []) }
    }

    func load() async {
        failure = nil
        do {
            detail = try await service.detail(id: itemId)
        } catch {
            if detail == nil {
                failure = (error as? FeedDeskError) ?? .invalidResponse
            }
        }
    }

    func toggleVote() {
        guard !isVoting, let current = detail?.item, let intent = BoardListState.intent(for: current) else { return }
        let optimistic = BoardListState.applying(intent, to: current)
        detail?.item = optimistic
        onChange(optimistic)
        isVoting = true
        voteFailed = false
        let service = self.service
        let id = itemId
        Task {
            do {
                let result = intent == .vote ? try await service.vote(id: id) : try await service.unvote(id: id)
                detail?.item.voted = result.voted
                detail?.item.voteCount = result.voteCount
            } catch {
                detail?.item = current
                voteFailed = true
            }
            if let item = detail?.item {
                onChange(item)
            }
            isVoting = false
        }
    }
}

@MainActor
final class NewRequestModel: ObservableObject {
    @Published var title = ""
    @Published var message = ""
    @Published private(set) var isSending = false
    @Published private(set) var showsTitleError = false
    @Published private(set) var failure: FeedDeskError?

    private let engine: FeedDeskEngine
    private let device: DeviceSnapshot
    private let screen: String?

    init(engine: FeedDeskEngine, device: DeviceSnapshot, screen: String?) {
        self.engine = engine
        self.device = device
        self.screen = screen
    }

    func submit() async -> Bool {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedMessage = message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty || !trimmedMessage.isEmpty else {
            showsTitleError = true
            return false
        }
        showsTitleError = false
        isSending = true
        failure = nil
        defer { isSending = false }
        let draft = FeedbackDraft(
            type: .feature,
            message: trimmedMessage.isEmpty ? trimmedTitle : trimmedMessage,
            title: trimmedTitle.isEmpty ? nil : trimmedTitle,
            device: device,
            screen: screen
        )
        do {
            try await engine.submit(draft)
            return true
        } catch {
            failure = (error as? FeedDeskError) ?? .invalidResponse
            return false
        }
    }
}
#endif
