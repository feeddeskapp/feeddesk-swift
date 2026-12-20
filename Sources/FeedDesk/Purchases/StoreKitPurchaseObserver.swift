import FeedDeskCore
import Foundation
import StoreKit

final class StoreKitPurchaseObserver: Sendable {
    private struct Tasks {
        var updates: Task<Void, Never>?
        var scan: Task<Void, Never>?
    }

    private let linker: PurchaseLinker
    private let tasks = Locked(Tasks())

    init(linker: PurchaseLinker) {
        self.linker = linker
    }

    func refresh() {
        let linker = self.linker
        tasks.withLock { tasks in
            if tasks.updates == nil {
                tasks.updates = Task.detached(priority: .utility) {
                    for await result in Transaction.updates {
                        await Self.link(result, with: linker)
                    }
                }
            }
            tasks.scan?.cancel()
            tasks.scan = Task.detached(priority: .utility) {
                for await result in Transaction.currentEntitlements {
                    if Task.isCancelled { return }
                    await Self.link(result, with: linker)
                }
            }
        }
    }

    func stop() {
        tasks.withLock { tasks in
            tasks.updates?.cancel()
            tasks.scan?.cancel()
            tasks = Tasks()
        }
    }

    private static func link(_ result: VerificationResult<Transaction>, with linker: PurchaseLinker) async {
        guard case .verified(let transaction) = result, transaction.productType == .autoRenewable else { return }
        await linker.link(store: .appStore, id: String(transaction.originalID))
    }
}
