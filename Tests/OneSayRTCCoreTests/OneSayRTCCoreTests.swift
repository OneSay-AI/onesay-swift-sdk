import Foundation
import XCTest
@testable import OneSayControl
@testable import OneSayRTCCore

private final class RecordingTransport: OneSayHTTPTransport, @unchecked Sendable {
    private let lock = NSLock()
    private var _requests: [OneSayHTTPRequest] = []
    private let handler: @Sendable (Int, OneSayHTTPRequest) async throws -> OneSayHTTPResponse

    init(handler: @escaping @Sendable (Int, OneSayHTTPRequest) async throws -> OneSayHTTPResponse) {
        self.handler = handler
    }

    var requests: [OneSayHTTPRequest] {
        lock.lock()
        defer { lock.unlock() }
        return _requests
    }

    func send(_ request: OneSayHTTPRequest) async throws -> OneSayHTTPResponse {
        let index: Int = lock.withLock {
            let current = _requests.count
            _requests.append(request)
            return current
        }
        return try await handler(index, request)
    }
}

private final class RecordingSleep: @unchecked Sendable {
    private let lock = NSLock()
    private var _durationsNs: [UInt64] = []

    var durationsNs: [UInt64] {
        lock.lock()
        defer { lock.unlock() }
        return _durationsNs
    }

    func sleep(_ nanoseconds: UInt64) async throws {
        lock.withLock {
            _durationsNs.append(nanoseconds)
        }
        try Task.checkCancellation()
    }
}

private final class RecordingKeySink: OneSayMediaKeySink, @unchecked Sendable {
    struct Installed: Equatable, Sendable {
        let identity: String
        let keyIndex: Int
        let keyData: Data
    }

    struct Activated: Equatable, Sendable {
        let identity: String
        let keyIndex: Int
    }

    private let lock = NSLock()
    private var _installed: [Installed] = []
    private var _activated: [Activated] = []

    var installed: [Installed] {
        lock.lock()
        defer { lock.unlock() }
        return _installed
    }

    var activated: [Activated] {
        lock.lock()
        defer { lock.unlock() }
        return _activated
    }

    func installMediaKey(_ keyData: Data, participantIdentity: String, keyIndex: Int) async throws {
        // Copy raw bytes so poller-side zeroization of its temporary buffer leaves sink snapshot intact.
        let copy = Data([UInt8](keyData))
        lock.withLock {
            _installed.append(Installed(identity: participantIdentity, keyIndex: keyIndex, keyData: copy))
        }
    }

    func activateSenderKeyIndex(_ keyIndex: Int, participantIdentity: String) async throws {
        lock.withLock {
            _activated.append(Activated(identity: participantIdentity, keyIndex: keyIndex))
        }
    }
}

private actor AsyncGate {
    private var waiters: [CheckedContinuation<Void, Never>] = []
    private var isOpen: Bool = false

    func wait() async {
        if isOpen { return }
        await withCheckedContinuation { continuation in
            waiters.append(continuation)
        }
    }

    func open() {
        isOpen = true
        let pending = waiters
        waiters.removeAll()
        for continuation in pending {
            continuation.resume()
        }
    }
}

final class OneSayRTCCoreTests: XCTestCase {
    private func makeTestJWT(payloadJSON: String) -> String {
        func base64URL(_ text: String) -> String {
            Data(text.utf8)
                .base64EncodedString()
                .replacingOccurrences(of: "+", with: "-")
                .replacingOccurrences(of: "/", with: "_")
                .replacingOccurrences(of: "=", with: "")
        }
        let header = base64URL("{\"alg\":\"HS256\",\"typ\":\"JWT\"}")
        let payload = base64URL(payloadJSON)
        let sig = base64URL("test-signature")
        return "\(header).\(payload).\(sig)"
    }

    private static func makeGuestJoinResponseJSON(
        token: String,
        rejoinSecret: String? = String(repeating: "r", count: 43),
        expiresAt: String = "2026-12-08T14:00:00Z",
        consentState: String = "granted",
        consentEpoch: Int64 = 1
    ) -> Data {
        let rejoinField = rejoinSecret.map { "\"rejoin_secret\": \"\($0)\"," } ?? ""
        let json = """
        {
          "data": {
            "agent_call_link_id": "aclink_00000000000000000000000000",
            "connection_id": "conn_00000000000000000000000000",
            "room_id": "room_00000000000000000000000000",
            "participant_id": "part_00000000000000000000000000",
            "service_kind": "rtc",
            "connection_generation": 1,
            "state": "active",
            "expires_at": "\(expiresAt)",
            "connection_material": {
              "type": "livekit.v1",
              "server_url": "wss://realtime.onesay.com",
              "access_token": "\(token)",
              "expires_at": "\(expiresAt)"
            },
            "capabilities": {
              "audio": true,
              "data_packets": true,
              "data_tracks": true,
              "e2ee": false
            },
            "microphone_publication": {
              "publication_id": "pub_00000000000000000000000000",
              "binding_material": {
                "type": "rtc.publication.v1",
                "bind_handle": "\(String(repeating: "b", count: 64))",
                "expires_at": "\(expiresAt)"
              }
            },
            \(rejoinField)
            "content_consent_state": "\(consentState)",
            "content_consent_epoch": \(consentEpoch)
          }
        }
        """
        return Data(json.utf8)
    }

    // MARK: - Mode A: Guest Join + In-Memory Rejoin Secret Cache + Consent Mutations

    func testGuestModeCachesRejoinSecretInMemoryAndRotatesIdempotencyKeyOnReconnect() async throws {
        let jwt1 = makeTestJWT(payloadJSON: "{\"sub\":\"guest-1\",\"attributes\":{\"onesay.consent.content_delivery\":\"granted\",\"onesay.consent.epoch\":\"1\"}}")
        let jwt2 = makeTestJWT(payloadJSON: "{\"sub\":\"guest-1\",\"attributes\":{\"onesay.consent.content_delivery\":\"granted\",\"onesay.consent.epoch\":\"1\"}}")
        let transport = RecordingTransport { index, request in
            if request.url.path.hasSuffix("/agent-calls/join") {
                let token = index == 0 ? jwt1 : jwt2
                return OneSayHTTPResponse(
                    statusCode: 200,
                    headers: ["X-OneSay-Request-ID": "req_guest_\(index)"],
                    body: Self.makeGuestJoinResponseJSON(token: token)
                )
            }
            let withdraw = """
            {
              "data": {
                "visitor_content_consent_id": "vcc_00000000000000000000000000",
                "room_id": "room_00000000000000000000000000",
                "purpose": "conversation.content_delivery",
                "state": "withdrawn",
                "consent_epoch": 2,
                "updated_at": "2026-12-08T13:10:00Z"
              }
            }
            """
            return OneSayHTTPResponse(statusCode: 200, body: Data(withdraw.utf8))
        }

        let core = OneSayTokenSourceCore(
            mode: .guest(
                environment: .production,
                joinSecret: String(repeating: "j", count: 43),
                displayName: "Alice",
                visitorContentConsent: VisitorContentConsentDecisionInput(decision: "granted"),
                idempotencyKey: "guest0000001"
            ),
            transport: transport
        )

        let first = try await core.fetch()
        XCTAssertEqual(first.serverUrl, "wss://realtime.onesay.com")
        XCTAssertEqual(first.participantToken, jwt1)
        XCTAssertEqual(first.participantName, "Alice")
        XCTAssertEqual(first.roomName, "room_00000000000000000000000000")
        let hasRejoin = await core.hasCachedRejoinSecret
        XCTAssertTrue(hasRejoin)
        let admission = await core.lastAdmission
        XCTAssertEqual(admission?.consent, OneSayVisitorConsentSnapshot(state: .granted, epoch: 1))

        // Second fetch (reconnect): reuses cached rejoin_secret, omits visitor_content_consent, uses fresh Idempotency-Key.
        let second = try await core.fetch()
        XCTAssertEqual(second.participantToken, jwt2)

        XCTAssertEqual(transport.requests.count, 2)
        XCTAssertNil(transport.requests[0].headers["Authorization"])
        XCTAssertNil(transport.requests[1].headers["Authorization"])
        XCTAssertEqual(transport.requests[0].headers["Idempotency-Key"], "guest0000001")
        XCTAssertNotEqual(transport.requests[1].headers["Idempotency-Key"], "guest0000001")

        let secondBody = try XCTUnwrap(String(data: try XCTUnwrap(transport.requests[1].body), encoding: .utf8))
        XCTAssertTrue(secondBody.contains(String(repeating: "r", count: 43)))
        XCTAssertFalse(secondBody.contains("visitor_content_consent"))

        // Withdraw visitor consent using cached in-memory secrets.
        let withdrawn = try await core.withdrawVisitorContentConsent()
        XCTAssertEqual(withdrawn.state, .withdrawn)
        XCTAssertEqual(withdrawn.consentEpoch, 2)
        let updatedAdmission = await core.lastAdmission
        XCTAssertEqual(updatedAdmission?.consent, OneSayVisitorConsentSnapshot(state: .withdrawn, epoch: 2))
    }

    // MARK: - Mode B: Authenticated 202 Room Preparation Retry + Clamped Backoff + usedInitialKey Rotation

    func testAuthenticatedMode202RetryClampsDelayVerifiesRoomAndRotatesInitialKeyOnReconnect() async throws {
        let jwt = makeTestJWT(payloadJSON: "{\"sub\":\"user-1\"}")
        let transport = RecordingTransport { index, _ in
            if index == 0 {
                // 202 with excessively large retry_after_ms -> must clamp to 5_000 ms!
                let prep = """
                {
                  "data": {
                    "room_id": "room_00000000000000000000000000",
                    "state": "preparing",
                    "retry_after_ms": 99999
                  }
                }
                """
                return OneSayHTTPResponse(statusCode: 202, body: Data(prep.utf8))
            }
            let admitted = """
            {
              "data": {
                "connection_id": "conn_00000000000000000000000000",
                "room_id": "room_00000000000000000000000000",
                "participant_id": "part_00000000000000000000000000",
                "app_session_id": "appsess_00000000000000000000000000",
                "service_kind": "rtc",
                "connection_generation": 1,
                "state": "active",
                "expires_at": "2026-12-08T14:00:00Z",
                "connection_material": {
                  "type": "livekit.v1",
                  "server_url": "wss://realtime.onesay.com",
                  "access_token": "\(jwt)",
                  "expires_at": "2026-12-08T14:00:00Z"
                },
                "capabilities": {
                  "audio": true,
                  "data_packets": true,
                  "data_tracks": true,
                  "e2ee": false
                }
              }
            }
            """
            return OneSayHTTPResponse(statusCode: 200, body: Data(admitted.utf8))
        }
        let sleepRecorder = RecordingSleep()
        let control = try OneSayControlClient(
            environment: .production,
            bearerToken: "short-lived-app-token",
            transport: transport
        )
        let core = OneSayTokenSourceCore(
            mode: .authenticated(
                control: control,
                roomId: "room_00000000000000000000000000",
                appSessionId: "appsess_00000000000000000000000000",
                idempotencyKey: "auth00000001"
            ),
            transport: transport,
            sleepNanoseconds: { try await sleepRecorder.sleep($0) }
        )

        let first = try await core.fetch()
        XCTAssertEqual(first.participantToken, jwt)
        XCTAssertEqual(sleepRecorder.durationsNs, [5_000_000_000], "retry_after_ms must be capped at 5_000 ms")
        XCTAssertEqual(transport.requests.count, 2)
        XCTAssertEqual(transport.requests[0].headers["Idempotency-Key"], "auth00000001")
        XCTAssertEqual(transport.requests[1].headers["Idempotency-Key"], "auth00000001:ready-1")

        // Subsequent reconnect fetch in non-delegated mode MUST mint a fresh UUID key (never reuse auth00000001).
        _ = try await core.fetch()
        XCTAssertEqual(transport.requests.count, 3)
        let reconnectKey = try XCTUnwrap(transport.requests[2].headers["Idempotency-Key"])
        XCTAssertNotEqual(reconnectKey, "auth00000001")
        XCTAssertTrue(OneSayIdempotency.isValid(reconnectKey))
    }

    func testAuthenticatedMode202RejectsMismatchedRoomID() async throws {
        let transport = RecordingTransport { _, _ in
            let wrongRoom = """
            {
              "data": {
                "room_id": "room_99999999999999999999999999",
                "state": "preparing",
                "retry_after_ms": 100
              }
            }
            """
            return OneSayHTTPResponse(statusCode: 202, body: Data(wrongRoom.utf8))
        }
        let control = try OneSayControlClient(
            environment: .production,
            bearerToken: "short-lived-app-token",
            transport: transport
        )
        let core = OneSayTokenSourceCore(
            mode: .authenticated(
                control: control,
                roomId: "room_00000000000000000000000000",
                appSessionId: "appsess_00000000000000000000000000"
            ),
            transport: transport
        )
        do {
            _ = try await core.fetch()
            XCTFail("Expected mismatched room_id error")
        } catch let error as OneSayError {
            XCTAssertEqual(error.code, .messageInvalid)
            XCTAssertEqual(error.type, "sdk.response_invalid")
            XCTAssertFalse(error.isRetryable)
        }
    }

    // MARK: - Mode C: Device Mode (ZERO OneSay-Registry-Digest, Default Profile, 202 Retry, Key Rotation)

    func testDeviceModeSendsZeroRegistryDigestAndRotatesIdempotencyKey() async throws {
        let jwt = makeTestJWT(payloadJSON: "{\"sub\":\"dev-1\"}")
        let transport = RecordingTransport { _, _ in
            let body = """
            {
              "data": {
                "room_id": "room_00000000000000000000000000",
                "app_session_id": "appsess_00000000000000000000000000",
                "connection": {
                  "connection_id": "conn_00000000000000000000000000",
                  "room_id": "room_00000000000000000000000000",
                  "participant_id": "part_00000000000000000000000000",
                  "app_session_id": "appsess_00000000000000000000000000",
                  "service_kind": "rtc",
                  "connection_generation": 1,
                  "state": "active",
                  "expires_at": "2026-12-08T14:00:00Z",
                  "connection_material": {
                    "type": "livekit.v1",
                    "server_url": "wss://realtime.onesay.com",
                    "access_token": "\(jwt)",
                    "expires_at": "2026-12-08T14:00:00Z"
                  },
                  "capabilities": {
                    "audio": true,
                    "data_packets": true,
                    "data_tracks": true,
                    "e2ee": false
                  }
                },
                "publication": {
                  "publication_id": "pub_00000000000000000000000000",
                  "signal_id": "sig_00000000000000000000000000",
                  "room_id": "room_00000000000000000000000000",
                  "participant_id": "part_00000000000000000000000000",
                  "source_id": "src_00000000000000000000000000",
                  "connection_id": "conn_00000000000000000000000000",
                  "connection_generation": 1,
                  "publication_generation": 1,
                  "profile": "audio.pcm16",
                  "media_direction": "publish",
                  "desired_state": "active",
                  "state": "active",
                  "authority_expires_at": "2026-12-08T14:00:00Z",
                  "binding_material": {
                    "type": "rtc.publication.v1",
                    "bind_handle": "\(String(repeating: "c", count: 64))",
                    "expires_at": "2026-12-08T14:00:00Z"
                  }
                }
              }
            }
            """
            return OneSayHTTPResponse(statusCode: 201, body: Data(body.utf8))
        }

        let core = OneSayTokenSourceCore(
            mode: .device(
                environment: .production,
                deviceId: "dev_00000000000000000000000000",
                deviceAccessTokenProvider: { "device-short-lived-access-token" },
                idempotencyKey: "device000002"
            ),
            transport: transport
        )

        let first = try await core.fetch(participantNameOverride: "DeskCompanion")
        XCTAssertEqual(first.participantToken, jwt)
        XCTAssertEqual(first.participantName, "DeskCompanion")
        _ = try await core.fetch()

        XCTAssertEqual(transport.requests.count, 2)
        for req in transport.requests {
            XCTAssertNil(req.headers[OneSaySpecMetadata.registryDigestHeader])
            XCTAssertEqual(req.headers["Authorization"], "Bearer device-short-lived-access-token")
            let bodyText = String(decoding: try XCTUnwrap(req.body), as: UTF8.self)
            XCTAssertTrue(bodyText.contains("\"call\""), "the Device mode's default agent profile is call")
        }
        XCTAssertEqual(transport.requests[0].headers["Idempotency-Key"], "device000002")
        XCTAssertNotEqual(transport.requests[1].headers["Idempotency-Key"], "device000002")
    }

    func testDeviceMode202RoomPreparationRetryClampsDelayAndVerifiesRoom() async throws {
        let jwt = makeTestJWT(payloadJSON: "{\"sub\":\"dev-202\"}")
        let transport = RecordingTransport { index, _ in
            if index == 0 {
                let prep = """
                {
                  "data": {
                    "room_id": "room_00000000000000000000000000",
                    "state": "preparing",
                    "retry_after_ms": 99999
                  }
                }
                """
                return OneSayHTTPResponse(statusCode: 202, headers: ["X-OneSay-Request-ID": "req_dev_202"], body: Data(prep.utf8))
            }
            let started = """
            {
              "data": {
                "room_id": "room_00000000000000000000000000",
                "app_session_id": "appsess_00000000000000000000000000",
                "connection": {
                  "connection_id": "conn_00000000000000000000000000",
                  "room_id": "room_00000000000000000000000000",
                  "participant_id": "part_00000000000000000000000000",
                  "app_session_id": "appsess_00000000000000000000000000",
                  "service_kind": "rtc",
                  "connection_generation": 1,
                  "state": "active",
                  "expires_at": "2026-12-08T14:00:00Z",
                  "connection_material": {
                    "type": "livekit.v1",
                    "server_url": "wss://realtime.onesay.com",
                    "access_token": "\(jwt)",
                    "expires_at": "2026-12-08T14:00:00Z"
                  },
                  "capabilities": {
                    "audio": true,
                    "data_packets": true,
                    "data_tracks": true,
                    "e2ee": false
                  }
                },
                "publication": {
                  "publication_id": "pub_00000000000000000000000000",
                  "signal_id": "sig_00000000000000000000000000",
                  "room_id": "room_00000000000000000000000000",
                  "participant_id": "part_00000000000000000000000000",
                  "source_id": "src_00000000000000000000000000",
                  "connection_id": "conn_00000000000000000000000000",
                  "connection_generation": 1,
                  "publication_generation": 1,
                  "profile": "audio.pcm16",
                  "media_direction": "publish",
                  "desired_state": "active",
                  "state": "active",
                  "authority_expires_at": "2026-12-08T14:00:00Z",
                  "binding_material": {
                    "type": "rtc.publication.v1",
                    "bind_handle": "\(String(repeating: "d", count: 64))",
                    "expires_at": "2026-12-08T14:00:00Z"
                  }
                }
              }
            }
            """
            return OneSayHTTPResponse(statusCode: 201, body: Data(started.utf8))
        }
        let sleepRecorder = RecordingSleep()
        let core = OneSayTokenSourceCore(
            mode: .device(
                environment: .production,
                deviceId: "dev_00000000000000000000000000",
                deviceAccessTokenProvider: { "device-short-lived-access-token" },
                idempotencyKey: "device000003"
            ),
            transport: transport,
            sleepNanoseconds: { try await sleepRecorder.sleep($0) }
        )

        let response = try await core.fetch()
        XCTAssertEqual(response.participantToken, jwt)
        XCTAssertEqual(response.roomName, "room_00000000000000000000000000")
        XCTAssertEqual(sleepRecorder.durationsNs, [5_000_000_000])
        XCTAssertEqual(transport.requests.count, 2)
        XCTAssertEqual(transport.requests[0].headers["Idempotency-Key"], "device000003")
        XCTAssertEqual(transport.requests[1].headers["Idempotency-Key"], "device000003:ready-1")
        XCTAssertNil(transport.requests[0].headers[OneSaySpecMetadata.registryDigestHeader])
        XCTAssertNil(transport.requests[1].headers[OneSaySpecMetadata.registryDigestHeader])
    }

    // MARK: - P1-1 & P1-3 Validation, Guest Retry Consent Preservation & 255-Byte Key Overflow

    func testResponseValidationDelegatedKeyRequirementGuestRetryConsentAndOverflowNoSleep() async throws {
        // 1. Delegated mode without explicit idempotencyKey fails fast before touching transport.
        let neverTransport = RecordingTransport { _, _ in
            XCTFail("Transport should not be called")
            return OneSayHTTPResponse(statusCode: 200)
        }
        let control = try OneSayControlClient(
            environment: .production,
            bearerToken: "short-lived-app-token",
            transport: neverTransport
        )
        let missingDelegKeyCore = OneSayTokenSourceCore(
            mode: .authenticated(
                control: control,
                roomId: "room_00000000000000000000000000",
                appSessionId: "appsess_00000000000000000000000000",
                delegationId: "dlg_00000000000000000000000000"
            ),
            transport: neverTransport
        )
        do {
            _ = try await missingDelegKeyCore.fetch()
            XCTFail("Expected missing delegated idempotencyKey to throw sdk.invalid_input")
        } catch let err as OneSayError {
            XCTAssertEqual(err.type, "sdk.invalid_input")
        }

        // 2. Guest control-char displayName and short joinSecret fail fast with sdk.invalid_input.
        let badGuestName = OneSayTokenSourceCore(
            mode: .guest(
                environment: .production,
                joinSecret: String(repeating: "j", count: 43),
                displayName: "Bad\u{0007}Name"
            ),
            transport: neverTransport
        )
        do {
            _ = try await badGuestName.fetch()
            XCTFail("Expected control-character displayName rejection")
        } catch let err as OneSayError {
            XCTAssertEqual(err.type, "sdk.invalid_input")
        }

        let badJoinSecret = OneSayTokenSourceCore(
            mode: .guest(
                environment: .production,
                joinSecret: "too-short",
                displayName: "Alice"
            ),
            transport: neverTransport
        )
        do {
            _ = try await badJoinSecret.fetch()
            XCTFail("Expected malformed joinSecret rejection")
        } catch let err as OneSayError {
            XCTAssertEqual(err.type, "sdk.invalid_input")
        }

        // 3. Guest retry after transient first-join 503 failure STILL sends visitorContentConsent!
        let jwt = makeTestJWT(payloadJSON: "{\"sub\":\"guest-retry\"}")
        let retryTransport = RecordingTransport { index, _ in
            if index == 0 {
                return OneSayHTTPResponse(statusCode: 503, body: Data("unavailable".utf8))
            }
            return OneSayHTTPResponse(statusCode: 200, body: Self.makeGuestJoinResponseJSON(token: jwt))
        }
        let guestRetryCore = OneSayTokenSourceCore(
            mode: .guest(
                environment: .production,
                joinSecret: String(repeating: "k", count: 43),
                displayName: "Bob",
                visitorContentConsent: VisitorContentConsentDecisionInput(decision: "granted"),
                idempotencyKey: "guest0000009"
            ),
            transport: retryTransport
        )
        do {
            _ = try await guestRetryCore.fetch()
            XCTFail("Expected first join attempt to fail with 503")
        } catch let err as OneSayError {
            XCTAssertEqual(err.httpStatus, 503)
        }
        let retryResult = try await guestRetryCore.fetch(participantNameOverride: "BobRetry")
        XCTAssertEqual(retryResult.participantName, "BobRetry")
        let secondReqBody = String(decoding: try XCTUnwrap(retryTransport.requests[1].body), as: UTF8.self)
        XCTAssertTrue(
            secondReqBody.contains("visitor_content_consent"),
            "Retry after failed initial guest join MUST still include visitor_content_consent"
        )

        // 4. Malformed server responses classify as sdk.response_invalid (never sdk.invalid_input):
        //    (a) Guest empty rejoin_secret; (b) Non-3-segment JWT; (c) Authenticated revoked state; (d) 202 retry_after_ms == 0.
        let malformedGuestTransport = RecordingTransport { _, _ in
            OneSayHTTPResponse(
                statusCode: 200,
                headers: ["X-OneSay-Request-ID": "req_bad_rejoin"],
                body: Self.makeGuestJoinResponseJSON(token: jwt, rejoinSecret: "bad")
            )
        }
        let malformedGuestCore = OneSayTokenSourceCore(
            mode: .guest(
                environment: .production,
                joinSecret: String(repeating: "m", count: 43),
                displayName: "Charlie"
            ),
            transport: malformedGuestTransport
        )
        do {
            _ = try await malformedGuestCore.fetch()
            XCTFail("Expected invalid rejoin_secret to throw sdk.response_invalid")
        } catch let err as OneSayError {
            XCTAssertEqual(err.type, "sdk.response_invalid")
            XCTAssertEqual(err.requestId, "req_bad_rejoin")
        }

        let badJWTTransport = RecordingTransport { _, _ in
            OneSayHTTPResponse(
                statusCode: 200,
                body: Self.makeGuestJoinResponseJSON(token: "not-a-three-segment-jwt")
            )
        }
        let badJWTCore = OneSayTokenSourceCore(
            mode: .guest(
                environment: .production,
                joinSecret: String(repeating: "n", count: 43),
                displayName: "Dana"
            ),
            transport: badJWTTransport
        )
        do {
            _ = try await badJWTCore.fetch()
            XCTFail("Expected non-3-segment JWT to throw sdk.response_invalid")
        } catch let err as OneSayError {
            XCTAssertEqual(err.type, "sdk.response_invalid")
        }

        let bad202Transport = RecordingTransport { _, _ in
            let body = """
            { "data": { "room_id": "room_00000000000000000000000000", "state": "preparing", "retry_after_ms": 0 } }
            """
            return OneSayHTTPResponse(statusCode: 202, body: Data(body.utf8))
        }
        let bad202Control = try OneSayControlClient(
            environment: .production,
            bearerToken: "short-lived-app-token",
            transport: bad202Transport
        )
        let bad202Core = OneSayTokenSourceCore(
            mode: .authenticated(
                control: bad202Control,
                roomId: "room_00000000000000000000000000",
                appSessionId: "appsess_00000000000000000000000000"
            ),
            transport: bad202Transport
        )
        do {
            _ = try await bad202Core.fetch()
            XCTFail("Expected retry_after_ms == 0 to throw sdk.response_invalid")
        } catch let err as OneSayError {
            XCTAssertEqual(err.type, "sdk.response_invalid")
        }

        // 5. 202 retry with 250-char base key (> 255 bytes after :ready-1) throws retryable sdk.rtc_room_preparing BEFORE sleeping!
        let overflow202Transport = RecordingTransport { _, _ in
            let body = """
            { "data": { "room_id": "room_00000000000000000000000000", "state": "preparing", "retry_after_ms": 500 } }
            """
            return OneSayHTTPResponse(statusCode: 202, headers: ["X-OneSay-Request-ID": "req_ovf_202"], body: Data(body.utf8))
        }
        let overflowSleep = RecordingSleep()
        let overflowControl = try OneSayControlClient(
            environment: .production,
            bearerToken: "short-lived-app-token",
            transport: overflow202Transport
        )
        let overflowCore = OneSayTokenSourceCore(
            mode: .authenticated(
                control: overflowControl,
                roomId: "room_00000000000000000000000000",
                appSessionId: "appsess_00000000000000000000000000",
                idempotencyKey: String(repeating: "a", count: 250)
            ),
            transport: overflow202Transport,
            sleepNanoseconds: { try await overflowSleep.sleep($0) }
        )
        do {
            _ = try await overflowCore.fetch()
            XCTFail("Expected 255-byte derived key overflow to throw retryable sdk.rtc_room_preparing")
        } catch let err as OneSayError {
            XCTAssertEqual(err.type, "sdk.rtc_room_preparing")
            XCTAssertEqual(err.code, .serviceUnavailable)
            XCTAssertTrue(err.isRetryable)
            XCTAssertEqual(err.retryAfterMs, 500)
            XCTAssertEqual(err.requestId, "req_ovf_202")
        }
        XCTAssertTrue(overflowSleep.durationsNs.isEmpty, "Must not sleep before throwing on 255-byte key overflow")
    }

    // MARK: - clearSecrets() In-Flight Cancellation Race Test

    func testClearSecretsCancelsInFlightFetchAndBlocksSecretPersistence() async throws {
        let requestStarted = AsyncGate()
        let releaseTransport = AsyncGate()
        let jwt = makeTestJWT(payloadJSON: "{\"sub\":\"guest-race\"}")
        let responseBody = Self.makeGuestJoinResponseJSON(token: jwt, rejoinSecret: String(repeating: "x", count: 43))

        let transport = RecordingTransport { _, _ in
            await requestStarted.open()
            await releaseTransport.wait()
            // Even if transport returns a response right as clearSecrets() races, core MUST drop it.
            return OneSayHTTPResponse(statusCode: 200, body: responseBody)
        }

        let core = OneSayTokenSourceCore(
            mode: .guest(
                environment: .production,
                joinSecret: String(repeating: "q", count: 43),
                displayName: "RaceVisitor"
            ),
            transport: transport
        )

        let fetchTask = Task {
            try await core.fetch()
        }

        await requestStarted.wait()
        await core.clearSecrets()
        await releaseTransport.open()

        do {
            _ = try await fetchTask.value
            XCTFail("Expected in-flight fetch to fail after clearSecrets()")
        } catch let error as OneSayError {
            XCTAssertEqual(error.type, "sdk.request_cancelled")
        }

        let cleared = await core.isCleared
        let hasRejoin = await core.hasCachedRejoinSecret
        let admission = await core.lastAdmission
        XCTAssertTrue(cleared)
        XCTAssertFalse(hasRejoin, "rejoin_secret must never be stored after clearSecrets()")
        XCTAssertNil(admission)

        // Subsequent fetch after clearSecrets() must fail immediately without hitting transport.
        let countBefore = transport.requests.count
        do {
            _ = try await core.fetch()
            XCTFail("Expected post-clear fetch to throw cancelled")
        } catch let error as OneSayError {
            XCTAssertEqual(error.type, "sdk.request_cancelled")
        }
        XCTAssertEqual(transport.requests.count, countBefore)
    }

    func testClearSecretsCancelsInFlight202PreparationSleep() async throws {
        let sleepStarted = AsyncGate()
        let releaseSleep = AsyncGate()
        let transport = RecordingTransport { _, _ in
            let prep = """
            {
              "data": {
                "room_id": "room_00000000000000000000000000",
                "state": "preparing",
                "retry_after_ms": 500
              }
            }
            """
            return OneSayHTTPResponse(statusCode: 202, body: Data(prep.utf8))
        }
        let control = try OneSayControlClient(
            environment: .production,
            bearerToken: "short-lived-app-token",
            transport: transport
        )
        let core = OneSayTokenSourceCore(
            mode: .authenticated(
                control: control,
                roomId: "room_00000000000000000000000000",
                appSessionId: "appsess_00000000000000000000000000"
            ),
            transport: transport,
            sleepNanoseconds: { _ in
                await sleepStarted.open()
                await releaseSleep.wait()
            }
        )

        let fetchTask = Task {
            try await core.fetch()
        }
        await sleepStarted.wait()
        await core.clearSecrets()
        await releaseSleep.open()

        do {
            _ = try await fetchTask.value
            XCTFail("Expected 202 preparation sleep to abort when clearSecrets() fires")
        } catch let error as OneSayError {
            XCTAssertEqual(error.type, "sdk.request_cancelled")
        }
        XCTAssertEqual(transport.requests.count, 1, "Must not issue a second HTTP attempt after clearSecrets()")
    }

    func testDelegated202RefusesSilentRekeying() async throws {
        let transport = RecordingTransport { _, _ in
            let prep = """
            {
              "data": {
                "room_id": "room_00000000000000000000000000",
                "state": "preparing",
                "retry_after_ms": 12000
              }
            }
            """
            return OneSayHTTPResponse(statusCode: 202, headers: ["X-OneSay-Request-ID": "req_del_202"], body: Data(prep.utf8))
        }
        let control = try OneSayControlClient(
            environment: .production,
            bearerToken: "short-lived-app-token",
            transport: transport
        )
        let core = OneSayTokenSourceCore(
            mode: .authenticated(
                control: control,
                roomId: "room_00000000000000000000000000",
                appSessionId: "appsess_00000000000000000000000000",
                delegationId: "dlg_00000000000000000000000000",
                idempotencyKey: "deleg0000001"
            ),
            transport: transport
        )
        do {
            _ = try await core.fetch()
            XCTFail("Expected delegated 202 to refuse silent re-keying")
        } catch let error as OneSayError {
            XCTAssertEqual(error.code, .serviceUnavailable)
            XCTAssertEqual(error.retryAfterMs, 5000)
            XCTAssertEqual(error.requestId, "req_del_202")
            XCTAssertTrue(error.isRetryable)
        }
        XCTAssertEqual(transport.requests.count, 1)
        XCTAssertEqual(transport.requests[0].headers[OneSaySpecMetadata.delegationIDHeader], "dlg_00000000000000000000000000")
    }

    // MARK: - Zero Local Wall-Clock JWT Expiry Rejection & 64 KiB Response Cap

    func testZeroWallClockExpiryRejectionAnd64KiBCap() async throws {
        // Token with past expires_at (2020) and past JWT exp claim MUST STILL SUCCEED (server validates expiry).
        let pastJWT = makeTestJWT(payloadJSON: "{\"sub\":\"skewed-clock\",\"exp\":1577836800}")
        let transport = RecordingTransport { _, _ in
            OneSayHTTPResponse(
                statusCode: 200,
                body: Self.makeGuestJoinResponseJSON(token: pastJWT, expiresAt: "2020-01-01T00:00:00Z")
            )
        }
        let core = OneSayTokenSourceCore(
            mode: .guest(
                environment: .production,
                joinSecret: String(repeating: "s", count: 43),
                displayName: "SkewedClockUser"
            ),
            transport: transport
        )
        let response = try await core.fetch()
        XCTAssertEqual(response.participantToken, pastJWT)

        // 64 KiB + 1 byte payload MUST be rejected.
        let oversizedTransport = RecordingTransport { _, _ in
            OneSayHTTPResponse(
                statusCode: 200,
                body: Data(repeating: 0x41, count: OneSayResponseLimits.rtcAndGuestMaxBytes + 1)
            )
        }
        let cappedCore = OneSayTokenSourceCore(
            mode: .guest(
                environment: .production,
                joinSecret: String(repeating: "c", count: 43),
                displayName: "CapUser"
            ),
            transport: oversizedTransport
        )
        do {
            _ = try await cappedCore.fetch()
            XCTFail("Expected responseTooLarge for > 64 KiB admission payload")
        } catch let error as OneSayError {
            XCTAssertEqual(error.type, "sdk.response_too_large")
        }
    }

    // MARK: - Monotonic (state, epoch) Consent State Machine

    func testConsentStateMachineStrictMonotonicOrderingAndAttributeParsing() async {
        let machine = OneSayConsentStateMachine()

        // Default before authoritative server snapshot is denied @ epoch 0.
        let initialEffective = await machine.effectiveState()
        let initialEpoch = await machine.effectiveEpoch()
        XCTAssertEqual(initialEffective, .denied)
        XCTAssertEqual(initialEpoch, 0)

        // Invalid epoch 0 is ignored.
        let appliedZero = await machine.apply(OneSayVisitorConsentSnapshot(state: .granted, epoch: 0))
        XCTAssertFalse(appliedZero)

        // Advance to granted @ epoch 2 via attributes.
        let applied2 = await machine.apply(attributes: [
            OneSayConsentAttributes.contentDeliveryKey: "granted",
            OneSayConsentAttributes.epochKey: "2",
        ])
        XCTAssertTrue(applied2)
        let snap2 = await machine.currentSnapshot()
        XCTAssertEqual(snap2, OneSayVisitorConsentSnapshot(state: .granted, epoch: 2))

        // Out-of-order lower epoch 1 MUST be rejected (never regresses).
        let appliedStale = await machine.apply(OneSayVisitorConsentSnapshot(state: .denied, epoch: 1))
        XCTAssertFalse(appliedStale)
        let afterStale = await machine.currentSnapshot()
        XCTAssertEqual(afterStale, OneSayVisitorConsentSnapshot(state: .granted, epoch: 2))

        // Same-epoch transition to `.denied` is rejected.
        let appliedSameDenied = await machine.apply(OneSayVisitorConsentSnapshot(state: .denied, epoch: 2))
        XCTAssertFalse(appliedSameDenied)

        // Same-epoch transition toward `.withdrawn` IS allowed!
        let appliedSameWithdrawn = await machine.apply(OneSayVisitorConsentSnapshot(state: .withdrawn, epoch: 2))
        XCTAssertTrue(appliedSameWithdrawn)
        let snapWithdrawn = await machine.currentSnapshot()
        XCTAssertEqual(snapWithdrawn, OneSayVisitorConsentSnapshot(state: .withdrawn, epoch: 2))

        // Same-epoch transition from `.withdrawn` back to `.granted` MUST be rejected!
        let appliedRevert = await machine.apply(OneSayVisitorConsentSnapshot(state: .granted, epoch: 2))
        XCTAssertFalse(appliedRevert)

        // Higher epoch 3 from JWT attributes advances cleanly.
        let jwt3 = makeTestJWT(payloadJSON: "{\"attributes\":{\"onesay.consent.content_delivery\":\"granted\",\"onesay.consent.epoch\":\"3\"}}")
        let appliedJWT3 = await machine.apply(jwt: jwt3)
        XCTAssertTrue(appliedJWT3)
        let snap3 = await machine.currentSnapshot()
        XCTAssertEqual(snap3, OneSayVisitorConsentSnapshot(state: .granted, epoch: 3))
    }

    // MARK: - Opt-In E2EE Key Poller Transient Failure Retention

    func testE2EEKeyPollerRetainsExistingKeysOnTransientFailures() async {
        let keyEpoch1 = Data(repeating: 0x11, count: 32)
        let keyEpoch2 = Data(repeating: 0x22, count: 32)
        let sink = RecordingKeySink()
        let attemptBox = AttemptCounter()
        let errorBox = ErrorRecorder()

        let poller = OneSayE2EEKeyPoller(
            connectionId: "conn_00000000000000000000000000",
            connectionGeneration: 1,
            fetchKeys: {
                let attempt = attemptBox.next()
                if attempt == 0 {
                    return RTCMediaKeysResource(
                        connectionId: "conn_00000000000000000000000000",
                        connectionGeneration: 1,
                        mediaEncryption: "e2ee",
                        rootVersion: "v1",
                        issuedAt: "2026-12-08T13:00:00Z",
                        expiresAt: "2026-12-08T13:00:30Z",
                        sender: RTCMediaKeySender(
                            publisherIdentity: "abcdef0123456789abcdef0123456789",
                            keys: [
                                RTCMediaKeyEntry(
                                    epoch: 100,
                                    keyIndex: 4,
                                    startsAt: "2026-12-08T13:00:00Z",
                                    endsAt: "2026-12-08T13:00:30Z",
                                    key: keyEpoch1.base64EncodedString()
                                ),
                            ]
                        ),
                        receivers: []
                    )
                }
                if attempt == 1 {
                    throw OneSayError(
                        code: .rateLimited,
                        message: "Transient 429 during E2EE poll",
                        httpStatus: 429,
                        retryAfterMs: 2000,
                        isRetryable: true
                    )
                }
                return RTCMediaKeysResource(
                    connectionId: "conn_00000000000000000000000000",
                    connectionGeneration: 1,
                    mediaEncryption: "e2ee",
                    rootVersion: "v1",
                    issuedAt: "2026-12-08T13:00:15Z",
                    expiresAt: "2026-12-08T13:01:00Z",
                    sender: RTCMediaKeySender(
                        publisherIdentity: "abcdef0123456789abcdef0123456789",
                        keys: [
                            RTCMediaKeyEntry(
                                epoch: 100,
                                keyIndex: 4,
                                startsAt: "2026-12-08T13:00:00Z",
                                endsAt: "2026-12-08T13:00:30Z",
                                key: keyEpoch1.base64EncodedString()
                            ),
                            RTCMediaKeyEntry(
                                epoch: 101,
                                keyIndex: 5,
                                startsAt: "2026-12-08T13:00:30Z",
                                endsAt: "2026-12-08T13:01:00Z",
                                key: keyEpoch2.base64EncodedString()
                            ),
                        ]
                    ),
                    receivers: []
                )
            },
            sink: sink,
            onError: { event in
                errorBox.record(event)
            }
        )

        // Poll 1: installs epoch 100 key.
        let ok1 = await poller.refreshOnce()
        XCTAssertTrue(ok1)
        XCTAssertEqual(sink.installed.count, 1)
        XCTAssertEqual(sink.installed[0].keyData, keyEpoch1)
        XCTAssertEqual(sink.installed[0].keyIndex, 4)

        // Poll 2: transient HTTP 429 -> retains existing key, reports non-fatal event, does NOT clear installed keys!
        let ok2 = await poller.refreshOnce()
        XCTAssertFalse(ok2)
        let installedAfterError = await poller.installedKeyCount
        let failuresAfterError = await poller.consecutiveFailureCount
        XCTAssertEqual(installedAfterError, 1)
        XCTAssertEqual(failuresAfterError, 1)
        XCTAssertEqual(errorBox.events.count, 1)
        XCTAssertTrue(errorBox.events[0].retainedExistingKeys)
        XCTAssertEqual(errorBox.events[0].error.code, .rateLimited)

        // Poll 3: recovers cleanly, deduplicates epoch 100, and installs epoch 101!
        let ok3 = await poller.refreshOnce()
        XCTAssertTrue(ok3)
        let failuresAfterRecovery = await poller.consecutiveFailureCount
        let installedAfterRecovery = await poller.installedKeyCount
        XCTAssertEqual(failuresAfterRecovery, 0)
        XCTAssertEqual(installedAfterRecovery, 2)
        XCTAssertEqual(sink.installed.count, 2)
        XCTAssertEqual(sink.installed[1].keyData, keyEpoch2)
        XCTAssertEqual(sink.installed[1].keyIndex, 5)

        await poller.stop()
    }

    func testE2EEKeyPollerStagesFutureSenderEpochActivatesOnScheduleAndValidatesKeyIndex() async throws {
        let keyEpoch100 = Data(repeating: 0x33, count: 32)
        let keyEpoch101 = Data(repeating: 0x44, count: 32)
        let sink = RecordingKeySink()
        let errorBox = ErrorRecorder()
        let scheduleGate = AsyncGate()
        let releaseScheduleGate = AsyncGate()
        let formatter = ISO8601DateFormatter()
        let fixedNow = try XCTUnwrap(formatter.date(from: "2026-12-08T13:00:10Z"))
        let attemptBox = AttemptCounter()

        let poller = OneSayE2EEKeyPoller(
            connectionId: "conn_00000000000000000000000000",
            connectionGeneration: 1,
            fetchKeys: {
                let attempt = attemptBox.next()
                if attempt == 0 {
                    // Epoch 100 is active (13:00:00..13:00:30); Epoch 101 is future (starts 13:00:30 > fixedNow 13:00:10).
                    return RTCMediaKeysResource(
                        connectionId: "conn_00000000000000000000000000",
                        connectionGeneration: 1,
                        mediaEncryption: "e2ee",
                        rootVersion: "v1",
                        issuedAt: "2026-12-08T13:00:10Z",
                        expiresAt: "2026-12-08T13:01:00Z",
                        sender: RTCMediaKeySender(
                            publisherIdentity: "abcdef0123456789abcdef0123456789",
                            keys: [
                                RTCMediaKeyEntry(
                                    epoch: 100,
                                    keyIndex: 4,
                                    startsAt: "2026-12-08T13:00:00Z",
                                    endsAt: "2026-12-08T13:00:30Z",
                                    key: keyEpoch100.base64EncodedString()
                                ),
                                RTCMediaKeyEntry(
                                    epoch: 101,
                                    keyIndex: 5,
                                    startsAt: "2026-12-08T13:00:30Z",
                                    endsAt: "2026-12-08T13:01:00Z",
                                    key: keyEpoch101.base64EncodedString()
                                ),
                            ]
                        ),
                        receivers: []
                    )
                }
                // Poll 2 returns invalid keyIndex (epoch 102 % 16 == 6, but server sent 7) -> must fail with sdk.rtc_encryption and retain existing keys!
                return RTCMediaKeysResource(
                    connectionId: "conn_00000000000000000000000000",
                    connectionGeneration: 1,
                    mediaEncryption: "e2ee",
                    rootVersion: "v1",
                    issuedAt: "2026-12-08T13:00:20Z",
                    expiresAt: "2026-12-08T13:01:00Z",
                    sender: RTCMediaKeySender(
                        publisherIdentity: "abcdef0123456789abcdef0123456789",
                        keys: [
                            RTCMediaKeyEntry(
                                epoch: 102,
                                keyIndex: 7,
                                startsAt: "2026-12-08T13:01:00Z",
                                endsAt: "2026-12-08T13:01:30Z",
                                key: keyEpoch101.base64EncodedString()
                            ),
                        ]
                    ),
                    receivers: []
                )
            },
            sink: sink,
            onError: { event in
                errorBox.record(event)
            },
            sleepNanoseconds: { _ in
                await scheduleGate.open()
                await releaseScheduleGate.wait()
            },
            now: { fixedNow }
        )

        // Poll 1: stages BOTH epochs 100 and 101, but activates ONLY active epoch 100 (keyIndex 4)!
        let ok1 = await poller.refreshOnce()
        XCTAssertTrue(ok1)
        XCTAssertEqual(sink.installed.count, 2)
        XCTAssertEqual(sink.activated, [RecordingKeySink.Activated(identity: "abcdef0123456789abcdef0123456789", keyIndex: 4)])
        let activeEpochBefore = await poller.activeSenderEpoch
        let activeIndexBefore = await poller.activeSenderKeyIndex
        XCTAssertEqual(activeEpochBefore, 100)
        XCTAssertEqual(activeIndexBefore, 4)

        // Wait for scheduled future-epoch timer to arm, then release it so epoch 101 activates at its starts_at boundary.
        await scheduleGate.wait()
        await releaseScheduleGate.open()
        for _ in 0..<50 {
            if await poller.activeSenderEpoch == 101 {
                break
            }
            try await Task.sleep(nanoseconds: 5_000_000)
        }
        let activeEpochAfter = await poller.activeSenderEpoch
        let activeIndexAfter = await poller.activeSenderKeyIndex
        XCTAssertEqual(activeEpochAfter, 101)
        XCTAssertEqual(activeIndexAfter, 5)
        XCTAssertEqual(
            sink.activated,
            [
                RecordingKeySink.Activated(identity: "abcdef0123456789abcdef0123456789", keyIndex: 4),
                RecordingKeySink.Activated(identity: "abcdef0123456789abcdef0123456789", keyIndex: 5),
            ]
        )

        // Poll 2: mismatched keyIndex != epoch % 16 fails cleanly with sdk.rtc_encryption and retains existing keys.
        let ok2 = await poller.refreshOnce()
        XCTAssertFalse(ok2)
        XCTAssertEqual(errorBox.events.count, 1)
        XCTAssertEqual(errorBox.events[0].error.type, "sdk.rtc_encryption")
        XCTAssertTrue(errorBox.events[0].retainedExistingKeys)
        let installedAfterInvalid = await poller.installedKeyCount
        XCTAssertEqual(installedAfterInvalid, 2)

        await poller.stop()
    }
}

private final class AttemptCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var value: Int = 0
    func next() -> Int {
        lock.lock()
        defer { value += 1; lock.unlock() }
        return value
    }
}

private final class ErrorRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var _events: [OneSayE2EEKeyPollErrorEvent] = []
    var events: [OneSayE2EEKeyPollErrorEvent] {
        lock.lock()
        defer { lock.unlock() }
        return _events
    }
    func record(_ event: OneSayE2EEKeyPollErrorEvent) {
        lock.lock()
        _events.append(event)
        lock.unlock()
    }
}
