import Foundation
import XCTest
@testable import OneSayControl
@testable import OneSayRTCCore

private struct UnwrappedSinkError: Error, Sendable {}

private final class CallRecordingSink: OneSayMediaKeySink, @unchecked Sendable {
    enum Call: Equatable, Sendable {
        case install(identity: String, keyIndex: Int, key: Data)
        case activate(identity: String, keyIndex: Int)
    }

    private let lock = NSLock()
    private var _calls: [Call] = []
    private var _failNextInstall: (any Error & Sendable)?
    private var _failNextActivate: (any Error & Sendable)?

    var calls: [Call] {
        lock.lock()
        defer { lock.unlock() }
        return _calls
    }

    func failNextInstall(with error: any Error & Sendable) {
        lock.withLock {
            _failNextInstall = error
        }
    }

    func failNextActivate(with error: any Error & Sendable) {
        lock.withLock {
            _failNextActivate = error
        }
    }

    func installMediaKey(_ keyData: Data, participantIdentity: String, keyIndex: Int) async throws {
        // Copy the bytes: the controller wipes its own buffer after this call returns.
        let copy = Data([UInt8](keyData))
        let failure: (any Error & Sendable)? = lock.withLock {
            _calls.append(.install(identity: participantIdentity, keyIndex: keyIndex, key: copy))
            let err = _failNextInstall
            _failNextInstall = nil
            return err
        }
        if let failure {
            throw failure
        }
    }

    func activateSenderKeyIndex(_ keyIndex: Int, participantIdentity: String) async throws {
        let failure: (any Error & Sendable)? = lock.withLock {
            _calls.append(.activate(identity: participantIdentity, keyIndex: keyIndex))
            let err = _failNextActivate
            _failNextActivate = nil
            return err
        }
        if let failure {
            throw failure
        }
    }
}

private final class MediaKeyReads: @unchecked Sendable {
    private let lock = NSLock()
    private var _count = 0
    private var _next: Result<RTCMediaKeysResource, OneSayError>

    init(_ resource: RTCMediaKeysResource) {
        _next = .success(resource)
    }

    init(failing error: OneSayError) {
        _next = .failure(error)
    }

    var count: Int {
        lock.lock()
        defer { lock.unlock() }
        return _count
    }

    func serve(_ resource: RTCMediaKeysResource) {
        lock.lock()
        _next = .success(resource)
        lock.unlock()
    }

    func read() async throws -> RTCMediaKeysResource {
        let result: Result<RTCMediaKeysResource, OneSayError> = lock.withLock {
            _count += 1
            return _next
        }
        return try result.get()
    }
}

private final class OneShotSleeps: @unchecked Sendable {
    private let lock = NSLock()
    private var _durations: [UInt64] = []

    var durations: [UInt64] {
        lock.lock()
        defer { lock.unlock() }
        return _durations
    }

    func sleep(_ nanoseconds: UInt64) async throws {
        lock.withLock {
            _durations.append(nanoseconds)
        }
    }
}

private final class FailureBox: @unchecked Sendable {
    private let lock = NSLock()
    private var _errors: [OneSayError] = []

    var errors: [OneSayError] {
        lock.lock()
        defer { lock.unlock() }
        return _errors
    }

    func record(_ error: OneSayError) {
        lock.lock()
        _errors.append(error)
        lock.unlock()
    }
}

private enum MediaKeyFixture {
    static let connectionId = "conn_00000000000000000000000000"
    static let roomId = "room_00000000000000000000000000"
    static let receiverA = String(repeating: "a", count: 32)
    static let receiverB = String(repeating: "b", count: 32)
    static let sender = String(repeating: "c", count: 32)
    static let peerD = String(repeating: "d", count: 32)

    static func key(_ byte: UInt8) -> Data {
        Data(repeating: byte, count: 32)
    }

    static func current(_ generation: Int64, _ byte: UInt8, keyIndex: Int? = nil) -> RTCMediaKeyGeneration {
        RTCMediaKeyGeneration(
            keyGeneration: generation,
            keyIndex: keyIndex ?? Int(generation % 16),
            key: key(byte).base64EncodedString()
        )
    }

    static func resource(
        sender senderEntry: RTCMediaKeySender?,
        receivers: [RTCMediaKeyReceiver],
        connectionGeneration: Int64 = 1,
        keyModel: String? = "generation",
        issuedAt: String = "2026-12-08T13:00:10.123456789Z"
    ) -> RTCMediaKeysResource {
        RTCMediaKeysResource(
            connectionId: MediaKeyFixture.connectionId,
            connectionGeneration: connectionGeneration,
            mediaEncryption: "e2ee",
            keyModel: keyModel,
            rootVersion: "v1",
            issuedAt: issuedAt,
            sender: senderEntry,
            receivers: receivers
        )
    }

    /// Sender generation 2 (slot 2), receiver A generation 0 (slot 0), receiver B generation 5 (slot 5).
    static func standard(
        senderGeneration: Int64 = 2,
        receiverAGeneration: Int64 = 0,
        receiverBGeneration: Int64 = 5,
        extraReceivers: [RTCMediaKeyReceiver] = []
    ) -> RTCMediaKeysResource {
        resource(
            sender: RTCMediaKeySender(
                publisherIdentity: MediaKeyFixture.sender,
                currentKey: current(senderGeneration, 0x33)
            ),
            receivers: [
                RTCMediaKeyReceiver(publisherIdentity: MediaKeyFixture.receiverA, currentKey: current(receiverAGeneration, 0x11)),
                RTCMediaKeyReceiver(publisherIdentity: MediaKeyFixture.receiverB, currentKey: current(receiverBGeneration, 0x22)),
            ] + extraReceivers
        )
    }

    static func notice(
        identity: String = MediaKeyFixture.receiverB,
        generation: String = "6",
        room: String = MediaKeyFixture.roomId,
        reason: String = "\"publisher_joined\"",
        version: String = "1",
        extra: String = ""
    ) -> Data {
        let text = "{\"v\":\(version),\"room_id\":\"\(room)\",\"publisher_identity\":\"\(identity)\","
            + "\"key_generation\":\(generation),\"reason\":\(reason)\(extra)}"
        return Data(text.utf8)
    }
}

/// Waits (bounded, about two seconds) until `condition` holds.
private func eventually(_ condition: @Sendable () async -> Bool) async -> Bool {
    for _ in 0..<1_000 {
        if await condition() {
            return true
        }
        try? await Task.sleep(nanoseconds: 2_000_000)
    }
    return await condition()
}

/// Lets spawned background work run before asserting that nothing more happened.
private func settle() async {
    for _ in 0..<50 {
        await Task.yield()
    }
    try? await Task.sleep(nanoseconds: 50_000_000)
}

final class OneSayMediaKeyControllerTests: XCTestCase {
    private func makeController(
        reads: MediaKeyReads,
        sink: CallRecordingSink,
        sleeps: OneShotSleeps,
        failures: FailureBox,
        localIdentity: String? = nil
    ) -> OneSayMediaKeyController {
        var identityGetter: (@Sendable () -> String?)?
        if let localIdentity {
            identityGetter = { localIdentity }
        }
        return OneSayMediaKeyController(
            connectionId: MediaKeyFixture.connectionId,
            roomId: MediaKeyFixture.roomId,
            connectionGeneration: 1,
            read: { try await reads.read() },
            sink: sink,
            localIdentity: identityGetter,
            failed: { failures.record($0) },
            sleepNanoseconds: { try await sleeps.sleep($0) }
        )
    }

    // MARK: - Generation keys

    func testGenerationKeysInstallReceiversFirstThenSenderThenOneActivation() async throws {
        let reads = MediaKeyReads(MediaKeyFixture.standard())
        let sink = CallRecordingSink()
        let sleeps = OneShotSleeps()
        let controller = makeController(reads: reads, sink: sink, sleeps: sleeps, failures: FailureBox())

        try await controller.refresh()

        XCTAssertEqual(sink.calls, [
            .install(identity: MediaKeyFixture.receiverA, keyIndex: 0, key: MediaKeyFixture.key(0x11)),
            .install(identity: MediaKeyFixture.receiverB, keyIndex: 5, key: MediaKeyFixture.key(0x22)),
            .install(identity: MediaKeyFixture.sender, keyIndex: 2, key: MediaKeyFixture.key(0x33)),
            .activate(identity: MediaKeyFixture.sender, keyIndex: 2),
        ])
        for call in sink.calls {
            if case .install(_, _, let key) = call {
                XCTAssertEqual(key.count, 32)
            }
        }
        let active = await controller.activeSenderKeyIndex
        XCTAssertEqual(active, 2)

        // Keys are read once at join; nothing is scheduled afterwards (no polling).
        await settle()
        XCTAssertEqual(reads.count, 1)
        XCTAssertTrue(sleeps.durations.isEmpty)
        await controller.dispose()
    }

    func testGenerationResponsesFailClosedWithoutInstalling() async {
        let legacyEntry = RTCMediaKeyEntry(
            epoch: 59_891_160,
            keyIndex: 8,
            startsAt: "2026-12-08T13:00:00Z",
            endsAt: "2026-12-08T13:00:30Z",
            key: MediaKeyFixture.key(0x11).base64EncodedString()
        )
        let receiverA = RTCMediaKeyReceiver(
            publisherIdentity: MediaKeyFixture.receiverA,
            currentKey: MediaKeyFixture.current(0, 0x11)
        )
        let validSender = RTCMediaKeySender(
            publisherIdentity: MediaKeyFixture.sender,
            currentKey: MediaKeyFixture.current(2, 0x33)
        )
        let cases: [(String, RTCMediaKeysResource)] = [
            ("generation entries carrying only keys", MediaKeyFixture.resource(
                sender: RTCMediaKeySender(publisherIdentity: MediaKeyFixture.sender, keys: [legacyEntry]),
                receivers: [RTCMediaKeyReceiver(publisherIdentity: MediaKeyFixture.receiverA, keys: [legacyEntry])]
            )),
            ("receiver without any key", MediaKeyFixture.resource(
                sender: nil,
                receivers: [RTCMediaKeyReceiver(publisherIdentity: MediaKeyFixture.receiverA)]
            )),
            ("sender without current_key", MediaKeyFixture.resource(
                sender: RTCMediaKeySender(publisherIdentity: MediaKeyFixture.sender),
                receivers: [receiverA]
            )),
            ("key_index is not key_generation % 16", MediaKeyFixture.resource(
                sender: RTCMediaKeySender(
                    publisherIdentity: MediaKeyFixture.sender,
                    currentKey: MediaKeyFixture.current(2, 0x33, keyIndex: 3)
                ),
                receivers: [receiverA]
            )),
            ("negative key_generation", MediaKeyFixture.resource(
                sender: RTCMediaKeySender(
                    publisherIdentity: MediaKeyFixture.sender,
                    currentKey: MediaKeyFixture.current(-16, 0x33, keyIndex: 0)
                ),
                receivers: [receiverA]
            )),
            ("key shorter than 32 bytes", MediaKeyFixture.resource(
                sender: nil,
                receivers: [RTCMediaKeyReceiver(
                    publisherIdentity: MediaKeyFixture.receiverA,
                    currentKey: RTCMediaKeyGeneration(
                        keyGeneration: 0,
                        keyIndex: 0,
                        key: Data(repeating: 0x01, count: 31).base64EncodedString()
                    )
                )]
            )),
            ("identity that is not 32 lowercase hex", MediaKeyFixture.resource(
                sender: nil,
                receivers: [RTCMediaKeyReceiver(
                    publisherIdentity: String(repeating: "A", count: 32),
                    currentKey: MediaKeyFixture.current(0, 0x11)
                )]
            )),
            ("unknown key_model", MediaKeyFixture.resource(
                sender: validSender,
                receivers: [receiverA],
                keyModel: "epoch"
            )),
            ("duplicate receiver", MediaKeyFixture.resource(
                sender: validSender,
                receivers: [receiverA, receiverA]
            )),
            ("sender colliding with a receiver", MediaKeyFixture.resource(
                sender: RTCMediaKeySender(
                    publisherIdentity: MediaKeyFixture.receiverA,
                    currentKey: MediaKeyFixture.current(2, 0x33)
                ),
                receivers: [receiverA]
            )),
            ("issued_at that is not RFC 3339", MediaKeyFixture.resource(
                sender: validSender,
                receivers: [receiverA],
                issuedAt: "yesterday"
            )),
            ("another connection generation", MediaKeyFixture.resource(
                sender: validSender,
                receivers: [receiverA],
                connectionGeneration: 2
            )),
        ]
        for (name, resource) in cases {
            let sink = CallRecordingSink()
            let controller = makeController(
                reads: MediaKeyReads(resource),
                sink: sink,
                sleeps: OneShotSleeps(),
                failures: FailureBox()
            )
            do {
                try await controller.refresh()
                XCTFail("\(name): expected an sdk.rtc_encryption error")
            } catch let error as OneSayError {
                XCTAssertEqual(error.type, "sdk.rtc_encryption", name)
                XCTAssertEqual(error.code, .resourceStateInvalid, name)
                XCTAssertFalse(error.isRetryable, name)
            } catch {
                XCTFail("\(name): unexpected error \(error)")
            }
            XCTAssertTrue(sink.calls.isEmpty, name)
            await controller.dispose()
        }
    }

    func testSameGenerationsInstallNothingAndAReceiverBumpReinstallsTheSender() async throws {
        let reads = MediaKeyReads(MediaKeyFixture.standard())
        let sink = CallRecordingSink()
        let controller = makeController(reads: reads, sink: sink, sleeps: OneShotSleeps(), failures: FailureBox())

        try await controller.refresh()
        XCTAssertEqual(sink.calls.count, 4)

        try await controller.refresh()
        XCTAssertEqual(sink.calls.count, 4, "the same generations install nothing")

        reads.serve(MediaKeyFixture.standard(receiverBGeneration: 6))
        try await controller.refresh()
        XCTAssertEqual(Array(sink.calls.dropFirst(4)), [
            .install(identity: MediaKeyFixture.receiverB, keyIndex: 6, key: MediaKeyFixture.key(0x22)),
            .install(identity: MediaKeyFixture.sender, keyIndex: 2, key: MediaKeyFixture.key(0x33)),
            .activate(identity: MediaKeyFixture.sender, keyIndex: 2),
        ])

        reads.serve(MediaKeyFixture.standard(senderGeneration: 3, receiverBGeneration: 6))
        try await controller.refresh()
        XCTAssertEqual(Array(sink.calls.dropFirst(7)), [
            .install(identity: MediaKeyFixture.sender, keyIndex: 3, key: MediaKeyFixture.key(0x33)),
            .activate(identity: MediaKeyFixture.sender, keyIndex: 3),
        ])
        let active = await controller.activeSenderKeyIndex
        XCTAssertEqual(active, 3)
        XCTAssertEqual(reads.count, 4)
        await controller.dispose()
    }

    // MARK: - Rotation notices

    func testRotationNoticeWithANewerGenerationTriggersExactlyOneRead() async throws {
        let reads = MediaKeyReads(MediaKeyFixture.standard())
        let sink = CallRecordingSink()
        let sleeps = OneShotSleeps()
        let controller = makeController(reads: reads, sink: sink, sleeps: sleeps, failures: FailureBox())
        try await controller.refresh()
        XCTAssertEqual(reads.count, 1)

        let valid = MediaKeyFixture.notice()
        let ignored: [(String, Data)] = [
            ("installed generation", MediaKeyFixture.notice(generation: "5")),
            ("older generation", MediaKeyFixture.notice(generation: "4")),
            ("wrong room", MediaKeyFixture.notice(room: "room_of_another_call")),
            ("not JSON", Data("not json".utf8)),
            ("truncated JSON", Data("{\"v\":1".utf8)),
            ("extra key", MediaKeyFixture.notice(extra: ",\"x\":1")),
            ("duplicate key", MediaKeyFixture.notice(extra: ",\"reason\":\"member_revoked\"")),
            ("missing key", Data(
                "{\"v\":1,\"room_id\":\"\(MediaKeyFixture.roomId)\",\"publisher_identity\":\"\(MediaKeyFixture.receiverB)\",\"key_generation\":6}".utf8
            )),
            ("bool generation", MediaKeyFixture.notice(generation: "true")),
            ("float generation", MediaKeyFixture.notice(generation: "6.0")),
            ("exponent generation", MediaKeyFixture.notice(generation: "6e0")),
            ("string generation", MediaKeyFixture.notice(generation: "\"6\"")),
            ("negative generation", MediaKeyFixture.notice(generation: "-6")),
            ("unknown reason", MediaKeyFixture.notice(reason: "\"rotated\"")),
            ("version 2", MediaKeyFixture.notice(version: "2")),
            ("uppercase identity", MediaKeyFixture.notice(identity: String(repeating: "B", count: 32))),
            ("nested value", MediaKeyFixture.notice(reason: "{\"r\":1}")),
            ("trailing content", valid + Data(" x".utf8)),
            ("empty payload", Data()),
            ("513 bytes", valid + Data(repeating: 0x20, count: 513 - valid.count)),
        ]
        for (name, payload) in ignored {
            await controller.onRotationNotice(payload)
            XCTAssertEqual(reads.count, 1, name)
        }
        await settle()
        XCTAssertEqual(reads.count, 1, "ignored notices never read keys")

        reads.serve(MediaKeyFixture.standard(receiverBGeneration: 6))
        await controller.onRotationNotice(valid)
        let refreshed = await eventually { sink.calls.count == 7 }
        XCTAssertTrue(refreshed)
        await settle()
        XCTAssertEqual(reads.count, 2, "one newer notice reads keys exactly once")
        XCTAssertEqual(Array(sink.calls.dropFirst(4)), [
            .install(identity: MediaKeyFixture.receiverB, keyIndex: 6, key: MediaKeyFixture.key(0x22)),
            .install(identity: MediaKeyFixture.sender, keyIndex: 2, key: MediaKeyFixture.key(0x33)),
            .activate(identity: MediaKeyFixture.sender, keyIndex: 2),
        ])

        await controller.onRotationNotice(valid)
        await settle()
        XCTAssertEqual(reads.count, 2, "a repeated notice reads nothing")
        XCTAssertTrue(sleeps.durations.isEmpty)
        await controller.dispose()
    }

    func testSubscribeOnlyConnectionIgnoresNoticesAboutItself() async throws {
        let reads = MediaKeyReads(MediaKeyFixture.resource(
            sender: nil,
            receivers: [RTCMediaKeyReceiver(publisherIdentity: MediaKeyFixture.receiverA, currentKey: MediaKeyFixture.current(0, 0x11))]
        ))
        let sink = CallRecordingSink()
        let controller = makeController(
            reads: reads,
            sink: sink,
            sleeps: OneShotSleeps(),
            failures: FailureBox(),
            localIdentity: MediaKeyFixture.peerD
        )
        try await controller.refresh()
        XCTAssertEqual(sink.calls, [
            .install(identity: MediaKeyFixture.receiverA, keyIndex: 0, key: MediaKeyFixture.key(0x11)),
        ])

        await controller.onRotationNotice(MediaKeyFixture.notice(identity: MediaKeyFixture.peerD, generation: "9"))
        await settle()
        XCTAssertEqual(reads.count, 1)
        let active = await controller.activeSenderKeyIndex
        XCTAssertNil(active)
        await controller.dispose()
    }

    func testFailedActivationLeavesSenderUnrecordedAndMapsNonOneSaySinkErrors() async throws {
        let reads = MediaKeyReads(MediaKeyFixture.standard())
        let sink = CallRecordingSink()
        sink.failNextActivate(with: UnwrappedSinkError())
        let controller = makeController(reads: reads, sink: sink, sleeps: OneShotSleeps(), failures: FailureBox())

        do {
            try await controller.refresh()
            XCTFail("expected a non-retryable sdk.rtc_encryption error")
        } catch let error as OneSayError {
            XCTAssertEqual(error.type, "sdk.rtc_encryption")
            XCTAssertFalse(error.isRetryable)
        } catch {
            XCTFail("unexpected error \(error)")
        }
        let unsetActive = await controller.activeSenderKeyIndex
        XCTAssertNil(unsetActive)

        // Receivers stay recorded; the sender was not recorded, so the next refresh installs and activates it again.
        try await controller.refresh()
        XCTAssertEqual(sink.calls.suffix(2), [
            .install(identity: MediaKeyFixture.sender, keyIndex: 2, key: MediaKeyFixture.key(0x33)),
            .activate(identity: MediaKeyFixture.sender, keyIndex: 2),
        ])
        let active = await controller.activeSenderKeyIndex
        XCTAssertEqual(active, 2)

        // A raw install error also maps to a non-retryable sdk.rtc_encryption error.
        let installSink = CallRecordingSink()
        installSink.failNextInstall(with: UnwrappedSinkError())
        let installController = makeController(
            reads: MediaKeyReads(MediaKeyFixture.standard()),
            sink: installSink,
            sleeps: OneShotSleeps(),
            failures: FailureBox()
        )
        do {
            try await installController.refresh()
            XCTFail("expected a non-retryable sdk.rtc_encryption error")
        } catch let error as OneSayError {
            XCTAssertEqual(error.type, "sdk.rtc_encryption")
            XCTAssertFalse(error.isRetryable)
        } catch {
            XCTFail("unexpected error \(error)")
        }
        await controller.dispose()
        await installController.dispose()
    }

    // MARK: - Legacy epoch keys

    func testLegacyEpochKeysInstallReceiversThenSenderEpochsWithTheCurrentEpochLast() async throws {
        // floor(2026-12-08T13:00:10Z / 30 s) = 59_891_160, ring slot 8; the next epoch is slot 9.
        let currentEpoch: Int64 = 59_891_160
        let resource = RTCMediaKeysResource(
            connectionId: MediaKeyFixture.connectionId,
            connectionGeneration: 1,
            mediaEncryption: "e2ee",
            rootVersion: "v1",
            issuedAt: "2026-12-08T13:00:10Z",
            expiresAt: "2026-12-08T13:01:00Z",
            sender: RTCMediaKeySender(
                publisherIdentity: MediaKeyFixture.sender,
                keys: [
                    RTCMediaKeyEntry(
                        epoch: currentEpoch,
                        keyIndex: 8,
                        startsAt: "2026-12-08T13:00:00Z",
                        endsAt: "2026-12-08T13:00:30Z",
                        key: MediaKeyFixture.key(0x33).base64EncodedString()
                    ),
                    RTCMediaKeyEntry(
                        epoch: currentEpoch + 1,
                        keyIndex: 9,
                        startsAt: "2026-12-08T13:00:30Z",
                        endsAt: "2026-12-08T13:01:00Z",
                        key: MediaKeyFixture.key(0x44).base64EncodedString()
                    ),
                ]
            ),
            receivers: [
                RTCMediaKeyReceiver(
                    publisherIdentity: MediaKeyFixture.receiverA,
                    keys: [
                        RTCMediaKeyEntry(
                            epoch: currentEpoch,
                            keyIndex: 8,
                            startsAt: "2026-12-08T13:00:00Z",
                            endsAt: "2026-12-08T13:00:30Z",
                            key: MediaKeyFixture.key(0x11).base64EncodedString()
                        ),
                    ]
                ),
            ]
        )
        let reads = MediaKeyReads(resource)
        let sink = CallRecordingSink()
        let controller = makeController(reads: reads, sink: sink, sleeps: OneShotSleeps(), failures: FailureBox())

        try await controller.refresh()
        XCTAssertEqual(sink.calls, [
            .install(identity: MediaKeyFixture.receiverA, keyIndex: 8, key: MediaKeyFixture.key(0x11)),
            .install(identity: MediaKeyFixture.sender, keyIndex: 9, key: MediaKeyFixture.key(0x44)),
            .install(identity: MediaKeyFixture.sender, keyIndex: 8, key: MediaKeyFixture.key(0x33)),
            .activate(identity: MediaKeyFixture.sender, keyIndex: 8),
        ])
        let active = await controller.activeSenderKeyIndex
        XCTAssertEqual(active, 8)

        try await controller.refresh()
        XCTAssertEqual(sink.calls.count, 4, "installed epochs are not installed again")
        await controller.dispose()

        // A window longer than two epochs fails closed.
        let longWindow = RTCMediaKeysResource(
            connectionId: MediaKeyFixture.connectionId,
            connectionGeneration: 1,
            mediaEncryption: "e2ee",
            rootVersion: "v1",
            issuedAt: "2026-12-08T13:00:10Z",
            expiresAt: "2026-12-08T13:01:11Z",
            sender: nil,
            receivers: resource.receivers
        )
        let longSink = CallRecordingSink()
        let longController = makeController(
            reads: MediaKeyReads(longWindow),
            sink: longSink,
            sleeps: OneShotSleeps(),
            failures: FailureBox()
        )
        do {
            try await longController.refresh()
            XCTFail("expected an sdk.rtc_encryption error")
        } catch let error as OneSayError {
            XCTAssertEqual(error.type, "sdk.rtc_encryption")
        } catch {
            XCTFail("unexpected error \(error)")
        }
        XCTAssertTrue(longSink.calls.isEmpty)
        await longController.dispose()
    }

    // MARK: - Failures, backoff and self-heal

    func testJoinRefreshFailurePropagatesWithoutBackgroundRetry() async {
        let reads = MediaKeyReads(failing: OneSayError(
            code: .serviceUnavailable,
            message: "Service unavailable.",
            type: "sdk.http_transient",
            httpStatus: 503,
            isRetryable: true
        ))
        let sleeps = OneShotSleeps()
        let failures = FailureBox()
        let controller = makeController(reads: reads, sink: CallRecordingSink(), sleeps: sleeps, failures: failures)
        do {
            try await controller.refresh()
            XCTFail("expected the read error")
        } catch let error as OneSayError {
            XCTAssertEqual(error.httpStatus, 503)
        } catch {
            XCTFail("unexpected error \(error)")
        }
        await settle()
        XCTAssertEqual(reads.count, 1)
        XCTAssertTrue(sleeps.durations.isEmpty)
        XCTAssertTrue(failures.errors.isEmpty)
        await controller.dispose()
    }

    func testRetryableBackgroundFailureBacksOffOneShotThenReportsOnce() async {
        let reads = MediaKeyReads(failing: OneSayError(
            code: .serviceUnavailable,
            message: "Service unavailable.",
            type: "sdk.http_transient",
            httpStatus: 503,
            isRetryable: true
        ))
        let sink = CallRecordingSink()
        let sleeps = OneShotSleeps()
        let failures = FailureBox()
        let controller = makeController(reads: reads, sink: sink, sleeps: sleeps, failures: failures)

        await controller.onReconnected()
        let reported = await eventually { failures.errors.count == 1 }
        XCTAssertTrue(reported)
        await settle()
        XCTAssertEqual(sleeps.durations, [1, 2, 4, 8, 16].map { UInt64($0) * 1_000_000_000 })
        XCTAssertEqual(reads.count, 6)
        XCTAssertEqual(failures.errors.count, 1)
        XCTAssertEqual(failures.errors.first?.httpStatus, 503)
        XCTAssertTrue(sink.calls.isEmpty)
        await controller.dispose()
    }

    func testNonRetryableBackgroundFailureReportsOnceWithoutRetry() async {
        let reads = MediaKeyReads(failing: OneSayError(
            code: .resourceStateInvalid,
            message: "The connection is not active.",
            type: "resource",
            httpStatus: 409,
            isRetryable: false
        ))
        let sleeps = OneShotSleeps()
        let failures = FailureBox()
        let controller = makeController(reads: reads, sink: CallRecordingSink(), sleeps: sleeps, failures: failures)

        await controller.onReconnected()
        let reported = await eventually { failures.errors.count == 1 }
        XCTAssertTrue(reported)
        await settle()
        XCTAssertEqual(reads.count, 1)
        XCTAssertTrue(sleeps.durations.isEmpty)
        XCTAssertEqual(failures.errors.count, 1)
        XCTAssertEqual(failures.errors.first?.httpStatus, 409)
        await controller.dispose()
    }

    func testSelfHealIsBoundedAndKnownPeersNeedNoRead() async throws {
        let reads = MediaKeyReads(MediaKeyFixture.standard())
        let sink = CallRecordingSink()
        let sleeps = OneShotSleeps()
        let controller = makeController(reads: reads, sink: sink, sleeps: sleeps, failures: FailureBox())
        try await controller.refresh()

        await controller.onTrackSubscribed(publisherIdentity: MediaKeyFixture.receiverA)
        await controller.onTrackSubscribed(publisherIdentity: "not-a-publisher-identity")
        await settle()
        XCTAssertEqual(reads.count, 1, "a known peer or a malformed identity reads nothing")

        // Encryption errors that bring no new key back off and stop after five reads.
        for expected in 2...6 {
            await controller.onEncryptionError(participantIdentity: nil)
            let done = await eventually { reads.count == expected }
            XCTAssertTrue(done, "self-heal read \(expected)")
            await settle()
        }
        await controller.onEncryptionError(participantIdentity: nil)
        await settle()
        XCTAssertEqual(reads.count, 6)
        XCTAssertEqual(sleeps.durations, [1, 2, 4, 8].map { UInt64($0) * 1_000_000_000 })
        XCTAssertEqual(sink.calls.count, 4)

        // A reconnect resets the bound; a track from an unknown publisher self-heals once.
        reads.serve(MediaKeyFixture.standard(extraReceivers: [
            RTCMediaKeyReceiver(publisherIdentity: MediaKeyFixture.peerD, currentKey: MediaKeyFixture.current(1, 0x55)),
        ]))
        await controller.onReconnected()
        let reconnected = await eventually { sink.calls.count == 7 }
        XCTAssertTrue(reconnected)
        XCTAssertEqual(Array(sink.calls.dropFirst(4)), [
            .install(identity: MediaKeyFixture.peerD, keyIndex: 1, key: MediaKeyFixture.key(0x55)),
            .install(identity: MediaKeyFixture.sender, keyIndex: 2, key: MediaKeyFixture.key(0x33)),
            .activate(identity: MediaKeyFixture.sender, keyIndex: 2),
        ])
        await controller.onTrackSubscribed(publisherIdentity: MediaKeyFixture.peerD)
        await settle()
        XCTAssertEqual(reads.count, 7)
        await controller.dispose()
    }

    func testDisposeStopsEveryEntryPoint() async throws {
        let reads = MediaKeyReads(MediaKeyFixture.standard())
        let sink = CallRecordingSink()
        let controller = makeController(reads: reads, sink: sink, sleeps: OneShotSleeps(), failures: FailureBox())
        try await controller.refresh()
        await controller.dispose()

        do {
            try await controller.refresh()
            XCTFail("expected an sdk.rtc_encryption error after dispose")
        } catch let error as OneSayError {
            XCTAssertEqual(error.type, "sdk.rtc_encryption")
        } catch {
            XCTFail("unexpected error \(error)")
        }
        await controller.onRotationNotice(MediaKeyFixture.notice(generation: "9"))
        await controller.onReconnected()
        await controller.onEncryptionError(participantIdentity: nil)
        await controller.onTrackSubscribed(publisherIdentity: MediaKeyFixture.peerD)
        await settle()
        XCTAssertEqual(reads.count, 1)
        XCTAssertEqual(sink.calls.count, 4)
    }

    // MARK: - Pure helpers

    func testServerOriginRotationNoticeFilter() {
        let payload = MediaKeyFixture.notice()
        let topic = "onesay.e2ee.rotate"
        XCTAssertTrue(OneSayMediaKeyController.isServerRotationNotice(participantPresent: false, topic: topic, payload: payload))
        XCTAssertTrue(OneSayMediaKeyController.isServerRotationNotice(
            participantPresent: false,
            topic: topic,
            payload: payload,
            isReliable: true
        ))
        XCTAssertFalse(OneSayMediaKeyController.isServerRotationNotice(participantPresent: true, topic: topic, payload: payload))
        XCTAssertFalse(OneSayMediaKeyController.isServerRotationNotice(
            participantPresent: false,
            topic: topic,
            payload: payload,
            isReliable: false
        ))
        XCTAssertFalse(OneSayMediaKeyController.isServerRotationNotice(
            participantPresent: false,
            topic: "onesay.e2ee.rotate.v2",
            payload: payload
        ))
        XCTAssertFalse(OneSayMediaKeyController.isServerRotationNotice(participantPresent: false, topic: topic, payload: Data()))
        XCTAssertFalse(OneSayMediaKeyController.isServerRotationNotice(
            participantPresent: false,
            topic: topic,
            payload: Data(repeating: 0x20, count: 513)
        ))
        XCTAssertTrue(OneSayMediaKeyController.isServerRotationNotice(
            participantPresent: false,
            topic: topic,
            payload: Data(repeating: 0x20, count: 512)
        ))

        XCTAssertEqual(OneSayMediaKeyController.rotationTopic, topic)
        XCTAssertEqual(OneSayMediaKeyController.ringSize, 16)
        XCTAssertEqual(OneSayMediaKeyController.backoffSeconds, [1, 2, 4, 8, 16, 30])
        XCTAssertEqual(OneSayMediaKeyController.maxBackoffRetries, 5)
        XCTAssertEqual(OneSayMediaKeyController.maxReceivers, 64)
        XCTAssertEqual(OneSayMediaKeyController.maxRotationNoticeBytes, 512)
    }

    func testRFC3339ParsingNeedsNoClock() {
        XCTAssertEqual(OneSayMediaKeyController.parseRFC3339Milliseconds("2026-12-08T13:00:10Z"), 1_796_734_810_000)
        XCTAssertEqual(OneSayMediaKeyController.parseRFC3339Milliseconds("2026-12-08T13:00:10.123456789Z"), 1_796_734_810_123)
        XCTAssertEqual(OneSayMediaKeyController.parseRFC3339Milliseconds("2026-12-08T21:00:10+08:00"), 1_796_734_810_000)
        XCTAssertEqual(OneSayMediaKeyController.parseRFC3339Milliseconds("1970-01-01T00:00:00Z"), 0)
        XCTAssertNil(OneSayMediaKeyController.parseRFC3339Milliseconds("2026-12-08 13:00:10Z"))
        XCTAssertNil(OneSayMediaKeyController.parseRFC3339Milliseconds("2026-02-30T00:00:00Z"))
        XCTAssertNil(OneSayMediaKeyController.parseRFC3339Milliseconds("2026-12-08T13:00:10"))
        XCTAssertNil(OneSayMediaKeyController.parseRFC3339Milliseconds("2026-12-08T13:00:10.Z"))
    }
}
