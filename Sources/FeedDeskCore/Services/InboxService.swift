import Foundation

package protocol InboxServicing: Sendable {
    func unseen() async throws -> [InboxItem]
    func markSeen(ids: [String]) async throws
}

package struct InboxService: InboxServicing {
    private let client: AuthorizedRequesting

    package init(client: AuthorizedRequesting) {
        self.client = client
    }

    package func unseen() async throws -> [InboxItem] {
        let page: InboxPage = try await client.get("inbox")
        return page.items
    }

    package func markSeen(ids: [String]) async throws {
        guard !ids.isEmpty else { return }
        let _: OKResponse = try await client.send(.post, "inbox/seen", body: InboxSeenRequest(ids: ids))
    }
}
