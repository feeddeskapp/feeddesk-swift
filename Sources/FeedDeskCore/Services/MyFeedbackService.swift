import Foundation

package protocol MyFeedbackServicing: Sendable {
    func list() async throws -> [MyFeedbackItem]
    func detail(id: String) async throws -> MyFeedbackDetail
}

package struct MyFeedbackService: MyFeedbackServicing {
    private let client: AuthorizedRequesting

    package init(client: AuthorizedRequesting) {
        self.client = client
    }

    package func list() async throws -> [MyFeedbackItem] {
        let page: MyFeedbackPage = try await client.get("feedback")
        return page.items
    }

    package func detail(id: String) async throws -> MyFeedbackDetail {
        try await client.get("feedback/\(id)")
    }
}
