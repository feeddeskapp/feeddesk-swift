import Foundation

package struct CrashCallStack: Sendable, Equatable {
    package struct Frame: Sendable, Equatable {
        package var binary: String
        package var binaryUUID: String?
        package var address: UInt64
        package var loadAddress: UInt64
    }

    package var frames: [Frame]

    package init?(json: Data, limit: Int = 20) {
        guard
            let tree = try? JSONDecoder().decode(Tree.self, from: json),
            let stack = tree.callStacks.first(where: { $0.threadAttributed == true }) ?? tree.callStacks.first
        else { return nil }
        var frames: [Frame] = []
        var next = stack.callStackRootFrames?.first
        while let node = next, frames.count < limit {
            if let address = node.address {
                frames.append(Frame(
                    binary: node.binaryName ?? "???",
                    binaryUUID: node.binaryUUID,
                    address: address,
                    loadAddress: Self.loadAddress(address: address, offset: node.offsetIntoBinaryTextSegment ?? 0)
                ))
            }
            next = node.subFrames?.first
        }
        guard !frames.isEmpty else { return nil }
        self.frames = frames
    }

    private static let pageSize: UInt64 = 0x1000

    private static func loadAddress(address: UInt64, offset: UInt64) -> UInt64 {
        guard offset <= address else { return address }
        let difference = address - offset
        let offsetIsLoadAddress = offset != 0 && offset % pageSize == 0 && difference % pageSize != 0
        return offsetIsLoadAddress ? offset : difference
    }

    private struct Tree: Decodable {
        var callStacks: [Stack]
    }

    private struct Stack: Decodable {
        var threadAttributed: Bool?
        var callStackRootFrames: [Node]?
    }

    private final class Node: Decodable {
        let binaryName: String?
        let binaryUUID: String?
        let address: UInt64?
        let offsetIntoBinaryTextSegment: UInt64?
        let subFrames: [Node]?
    }
}
