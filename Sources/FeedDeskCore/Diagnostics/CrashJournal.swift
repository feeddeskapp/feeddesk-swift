import Foundation

package final class CrashJournal: Sendable {
    package static let maxAge: TimeInterval = 7 * 24 * 60 * 60

    private enum Keys {
        static let crash = "previousCrash"
        static let fatal = "fatalNote"
    }

    private let store: IdentityStore
    private let recorder: ContextRecorder
    private let restoredNote = Locked<FatalNote?>(nil)

    package init(store: IdentityStore, recorder: ContextRecorder) {
        self.store = store
        self.recorder = recorder
    }

    package func restore(now: Date = Date()) {
        restoredNote.withLock { restored in
            if let note = store.cachedValue(FatalNote.self, forKey: Keys.fatal) {
                store.setCachedValue(FatalNote?.none, forKey: Keys.fatal)
                store.setCachedValue(note.entry, forKey: Keys.crash)
                restored = note
            }
            guard let entry = store.cachedValue(ConsoleEntry.self, forKey: Keys.crash) else { return }
            guard let date = Timestamp.date(from: entry.timestamp), now.timeIntervalSince(date) <= Self.maxAge else {
                restored = nil
                store.setCachedValue(ConsoleEntry?.none, forKey: Keys.crash)
                return
            }
            recorder.setPreviousCrash(entry)
        }
    }

    package func save(_ report: CrashReport, appBinary: String?) {
        restoredNote.withLock { restored in
            var report = report
            if let note = restored, note.explains(report) {
                report.reason = note.reason
                restored = nil
            } else if let current = recorder.previousCrash.flatMap({ Timestamp.date(from: $0.timestamp) }), current > report.date {
                return
            }
            let entry = report.entry(appBinary: appBinary)
            store.setCachedValue(entry, forKey: Keys.crash)
            recorder.setPreviousCrash(entry)
        }
    }

    package func record(_ note: FatalNote) {
        store.setCachedValue(note, forKey: Keys.fatal)
        store.flushCache()
    }

    package func markSent(_ entry: ConsoleEntry?) {
        guard let entry else { return }
        restoredNote.withLock { _ in
            guard recorder.previousCrash == entry else { return }
            recorder.setPreviousCrash(nil)
            store.setCachedValue(ConsoleEntry?.none, forKey: Keys.crash)
        }
    }

    package func clear() {
        restoredNote.withLock { restored in
            restored = nil
            recorder.setPreviousCrash(nil)
            store.setCachedValue(ConsoleEntry?.none, forKey: Keys.crash)
            store.setCachedValue(FatalNote?.none, forKey: Keys.fatal)
        }
    }
}
