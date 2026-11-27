#if canImport(UIKit)
import FeedDeskCore
import SwiftUI

@MainActor
final class RemoteResource<Value: Sendable>: ObservableObject {
    enum Phase {
        case idle
        case loading
        case loaded(Value)
        case failed(FeedDeskError?)
    }

    @Published private(set) var phase: Phase = .idle

    private let fetch: @Sendable () async throws -> Value

    init(fetch: @escaping @Sendable () async throws -> Value) {
        self.fetch = fetch
    }

    var value: Value? {
        if case .loaded(let value) = phase { return value }
        return nil
    }

    func loadIfNeeded() async {
        if case .idle = phase {
            await reload()
        }
    }

    func reload() async {
        if value == nil {
            phase = .loading
        }
        do {
            phase = .loaded(try await fetch())
        } catch {
            if value == nil {
                phase = .failed(error as? FeedDeskError)
            }
        }
    }
}
#endif
