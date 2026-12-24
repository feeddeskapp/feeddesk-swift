#if canImport(MetricKit) && os(iOS)
import FeedDeskCore
import Foundation
import MetricKit

final class CrashDiagnosticsObserver: NSObject, MXMetricManagerSubscriber, Sendable {
    private let journal: CrashJournal

    init(journal: CrashJournal) {
        self.journal = journal
        super.init()
    }

    func start() {
        MXMetricManager.shared.add(self)
    }

    func stop() {
        MXMetricManager.shared.remove(self)
    }

    func didReceive(_ payloads: [MXDiagnosticPayload]) {
        let latest = payloads
            .filter { $0.crashDiagnostics?.isEmpty == false }
            .max { $0.timeStampEnd < $1.timeStampEnd }
        guard let latest, let crash = latest.crashDiagnostics?.last else { return }
        let appBinary = Bundle.main.executableURL?.lastPathComponent
        journal.save(Self.report(crash, date: latest.timeStampEnd), appBinary: appBinary)
    }

    private static func report(_ crash: MXCrashDiagnostic, date: Date) -> CrashReport {
        var reason: String?
        if #available(iOS 17, *) {
            reason = crash.exceptionReason?.composedMessage
        }
        return CrashReport(
            date: date,
            signal: crash.signal?.intValue,
            exceptionType: crash.exceptionType?.intValue,
            exceptionCode: crash.exceptionCode?.intValue,
            reason: reason,
            terminationReason: crash.terminationReason,
            appVersion: crash.applicationVersion,
            buildNumber: crash.metaData.applicationBuildVersion,
            osVersion: crash.metaData.osVersion,
            callStack: CrashCallStack(json: crash.callStackTree.jsonRepresentation())
        )
    }
}
#endif
