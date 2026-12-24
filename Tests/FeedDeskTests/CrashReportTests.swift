import XCTest
@testable import FeedDesk
@testable import FeedDeskCore

final class CrashReportTests: XCTestCase {
    private let tree = Data("""
    {"callStackPerThread":true,"callStacks":[
      {"threadAttributed":false,"callStackRootFrames":[{"binaryName":"Other","address":1,"offsetIntoBinaryTextSegment":1}]},
      {"threadAttributed":true,"callStackRootFrames":[
        {"binaryName":"libswiftCore.dylib","binaryUUID":"70B89F27-1634-3580-A695-57CDB41D7743","offsetIntoBinaryTextSegment":1234,"address":6442452178,"sampleCount":1,
         "subFrames":[{"binaryName":"MyApp","binaryUUID":"A1B2C3D4-1234-5678-9012-ABCDEF012345","offsetIntoBinaryTextSegment":4328521728,"address":4328605500}]}]}
    ]}
    """.utf8)

    func testParsesAttributedThreadAndLoadAddresses() throws {
        let stack = try XCTUnwrap(CrashCallStack(json: tree))
        XCTAssertEqual(stack.frames.map(\.binary), ["libswiftCore.dylib", "MyApp"])
        XCTAssertEqual(stack.frames[0].loadAddress, 6442450944)
        XCTAssertEqual(stack.frames[1].loadAddress, 4328521728)
        XCTAssertNil(CrashCallStack(json: Data("{}".utf8)))
    }

    func testReportTextSurvivesMasking() {
        let report = CrashReport(
            date: Date(timeIntervalSince1970: 1_700_000_000),
            signal: 5,
            exceptionType: 6,
            exceptionCode: 1,
            reason: "failed for a@b.com",
            appVersion: "2.3.0",
            buildNumber: "230",
            osVersion: "iPhone OS 18.1 (22B83)",
            callStack: CrashCallStack(json: tree)
        )
        XCTAssertEqual(PIIMasker().mask(report.entry(appBinary: "MyApp").message), """
        [Previous session crash]
        EXC_BREAKPOINT SIGTRAP code 1
        failed for [redacted]
        app 2.3.0, build 230, iPhone OS 18.1 (22B83)
        MyApp uuid A1B2C3D4:12345678:9012ABCD:EF012345
        0 libswiftCore.dylib 0x1800004d2 0x180000000
        1 MyApp 0x10201473c 0x102000000
        """)
    }

    func testCrashIsSentOnceAndSurvivesFailedSubmit() async throws {
        let failing = Locked(true)
        MockURLProtocol.reset { request in
            if request.path == "/sdk/v1/identify" { return Fixtures.identify(token: "tok-1") }
            return failing.value ? Fixtures.planLimit : Fixtures.feedbackCreated
        }
        let engine = EngineHarness().engine
        engine.crashes.save(report(at: Date()), appBinary: nil)
        (0..<60).forEach { engine.recorder.log("line \($0)", level: .info) }

        _ = try? await engine.submit(FeedbackDraft(type: .bug, message: "1"))
        XCTAssertNotNil(engine.recorder.previousCrash)
        failing.withLock { $0 = false }
        _ = try await engine.submit(FeedbackDraft(type: .bug, message: "2"))
        _ = try await engine.submit(FeedbackDraft(type: .bug, message: "3"))

        let bodies = try MockURLProtocol.requests.value.filter { $0.path == "/sdk/v1/feedback" }.map {
            try JSONDecoder().decode(FeedbackRequest.self, from: $0.body).logs.console
        }
        XCTAssertEqual(bodies[1].count, 50)
        XCTAssertEqual(bodies[1].first?.message, "[Previous session crash]\nboom")
        XCTAssertEqual(bodies[1].last?.message, "line 59")
        XCTAssertEqual(bodies[2].first?.message, "line 10")
    }

    func testChatMessageCarriesMaskedLogsAndSendsCrashOnce() async throws {
        let failing = Locked(true)
        MockURLProtocol.reset { request in
            if request.path == "/sdk/v1/identify" { return Fixtures.identify(token: "tok-1") }
            return failing.value ? Fixtures.planLimit : Fixtures.chatMessage
        }
        let engine = EngineHarness().engine
        engine.crashes.save(report(at: Date()), appBinary: nil)
        engine.recorder.log("card 4111 1111 1111 1111", level: .error)

        _ = try? await engine.sendChatMessage(body: "1", attachmentIds: [], device: .current(), screen: "Home")
        XCTAssertNotNil(engine.recorder.previousCrash)
        failing.withLock { $0 = false }
        _ = try await engine.sendChatMessage(body: "2", attachmentIds: [], device: .current(), screen: "Home")
        XCTAssertNil(engine.recorder.previousCrash)

        let last = try XCTUnwrap(MockURLProtocol.requests.value.last { $0.path == "/sdk/v1/chat/messages" })
        let request = try JSONDecoder().decode(SendMessageRequest.self, from: last.body)
        XCTAssertEqual(request.context?.screen, "Home")
        XCTAssertEqual(request.logs?.console.first?.message, "[Previous session crash]\nboom")
        XCTAssertFalse(request.logs?.console.last?.message.contains("4111") ?? true)
    }

    func testJournalRestoresExpiresAndClears() {
        let store = IdentityStore(secure: InMemoryStorage(), cache: InMemoryStorage())
        let now = Date()
        CrashJournal(store: store, recorder: ContextRecorder()).save(report(at: now), appBinary: nil)

        let recorder = ContextRecorder()
        let journal = CrashJournal(store: store, recorder: recorder)
        journal.restore(now: now)
        XCTAssertEqual(recorder.previousCrash?.message, "[Previous session crash]\nboom")
        journal.clear()
        journal.restore(now: now)
        XCTAssertNil(recorder.previousCrash)

        CrashJournal(store: store, recorder: ContextRecorder()).save(report(at: now), appBinary: nil)
        journal.restore(now: now.addingTimeInterval(CrashJournal.maxAge + 60))
        XCTAssertNil(recorder.previousCrash)
        journal.restore(now: now)
        XCTAssertNil(recorder.previousCrash)
    }

    func testRecordErrorAddsLocationAndCallStack() throws {
        FeedDesk.recorder.clear()
        defer { FeedDesk.recorder.clear() }
        FeedDesk.recordError(URLError(.timedOut))
        let logs = FeedDesk.recorder.snapshot()
        let entry = try XCTUnwrap(logs.console.first)
        XCTAssertEqual(entry.level, .error)
        XCTAssertTrue(entry.message.contains("NSURLErrorDomain -1001"), entry.message)
        XCTAssertTrue(entry.message.contains("at testRecordErrorAddsLocationAndCallStack() (FeedDeskTests/CrashReportTests.swift:"), entry.message)
        XCTAssertGreaterThan(entry.message.split(separator: "\n").count, 3)
        XCTAssertEqual(logs.breadcrumbs.first?.data, ["level": "error"])
    }

    func testFatalNoteIsRestoredAndMergedWithSystemReport() throws {
        let cache = InMemoryStorage()
        let store = IdentityStore(secure: InMemoryStorage(), cache: cache)
        let now = Date()
        let note = FatalNote(message: "Fatal error: no user", location: "load() (App/Home.swift:12)", callStack: ["0  App  0x0000000102134560 load + 4"], date: now)
        CrashJournal(store: store, recorder: ContextRecorder()).record(note)

        let recorder = ContextRecorder()
        let journal = CrashJournal(store: store, recorder: recorder)
        journal.restore(now: now)
        XCTAssertEqual(recorder.previousCrash?.message, """
        [Previous session crash]
        Fatal error: no user
        at load() (App/Home.swift:12)
        0 App 0x102134560 load + 4
        """)

        var system = report(at: now.addingTimeInterval(-60))
        system.reason = nil
        system.signal = 5
        system.callStack = CrashCallStack(json: tree)
        journal.markSent(recorder.previousCrash)
        journal.save(system, appBinary: "MyApp")
        let merged = try XCTUnwrap(recorder.previousCrash?.message)
        XCTAssertTrue(merged.hasPrefix("[Previous session crash]\nSIGTRAP\nFatal error: no user\nat load() (App/Home.swift:12)\nMyApp uuid"), merged)

        journal.markSent(recorder.previousCrash)
        let next = ContextRecorder()
        CrashJournal(store: store, recorder: next).restore(now: now)
        XCTAssertNil(next.previousCrash)
    }

    func testFatalNoteIsNotMixedWithAnotherCrash() {
        let store = IdentityStore(secure: InMemoryStorage(), cache: InMemoryStorage())
        let now = Date()
        let recorder = ContextRecorder()
        let journal = CrashJournal(store: store, recorder: recorder)
        journal.record(FatalNote(message: "note", location: "here", date: now))
        journal.restore(now: now)
        var other = report(at: now.addingTimeInterval(60))
        other.signal = 11
        journal.save(other, appBinary: nil)
        XCTAssertEqual(recorder.previousCrash?.message, "[Previous session crash]\nSIGSEGV\nboom")

        journal.record(FatalNote(message: "note", location: "here", date: now))
        journal.clear()
        journal.restore(now: now)
        XCTAssertNil(recorder.previousCrash)
    }

    private func report(at date: Date) -> CrashReport {
        CrashReport(date: date, reason: "boom")
    }
}
