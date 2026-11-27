import Foundation

package protocol BoardServicing: Sendable {
    func list(sort: BoardSort, query: String?, cursor: String?) async throws -> BoardPage
    func detail(id: String) async throws -> BoardDetail
    func vote(id: String) async throws -> VoteResult
    func unvote(id: String) async throws -> VoteResult
    func roadmap() async throws -> RoadmapBoard
    func changelog() async throws -> ChangelogPage
}

package struct BoardService: BoardServicing {
    private let client: AuthorizedRequesting

    package init(client: AuthorizedRequesting) {
        self.client = client
    }

    package func list(sort: BoardSort, query: String?, cursor: String?) async throws -> BoardPage {
        try await client.get("board", query: [
            URLQueryItem(name: "sort", value: sort.rawValue),
            URLQueryItem(name: "q", value: query?.trimmingCharacters(in: .whitespacesAndNewlines)),
            URLQueryItem(name: "cursor", value: cursor)
        ])
    }

    package func detail(id: String) async throws -> BoardDetail {
        try await client.get("board/\(id)")
    }

    package func vote(id: String) async throws -> VoteResult {
        try await client.send(.post, "board/\(id)/vote", body: EmptyBody())
    }

    package func unvote(id: String) async throws -> VoteResult {
        try await client.send(.delete, "board/\(id)/vote", body: EmptyBody())
    }

    package func roadmap() async throws -> RoadmapBoard {
        try await client.get("roadmap")
    }

    package func changelog() async throws -> ChangelogPage {
        try await client.get("changelog")
    }
}
