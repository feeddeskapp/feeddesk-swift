import Foundation

package final class Locked<Value>: @unchecked Sendable {
    private var storage: Value
    private let lock = NSLock()

    package init(_ value: Value) {
        storage = value
    }

    package func withLock<Result>(_ body: (inout Value) throws -> Result) rethrows -> Result {
        lock.lock()
        defer { lock.unlock() }
        return try body(&storage)
    }

    package var value: Value {
        withLock { $0 }
    }
}
