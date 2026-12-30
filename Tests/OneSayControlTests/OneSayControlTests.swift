import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import XCTest
@testable import OneSayControl

private final class StubURLProtocol: URLProtocol {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var _handler: (@Sendable (URLRequest) -> (URLResponse?, [Data], Error?))?
    nonisolated(unsafe) private static var _observedURLs: [URL] = []

    static func configure(handler: @escaping @Sendable (URLRequest) -> (URLResponse?, [Data], Error?)) {
        lock.lock()
        _handler = handler
        _observedURLs = []
        lock.unlock()
    }

    static var observedURLs: [URL] {
        lock.lock()
        defer { lock.unlock() }
        return _observedURLs
    }

    override class func canInit(with request: URLRequest) -> Bool {
        true
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        let handler: (@Sendable (URLRequest) -> (URLResponse?, [Data], Error?))? = Self.lock.withLock {
            if let url = request.url {
                Self._observedURLs.append(url)
            }
            return Self._handler
        }
        guard let handler else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        let (response, chunks, error) = handler(request)
        if let response {
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        }
        for chunk in chunks {
            client?.urlProtocol(self, didLoad: chunk)
        }
        if let error {
            client?.urlProtocol(self, didFailWithError: error)
        } else {
            client?.urlProtocolDidFinishLoading(self)
        }
    }

    override func stopLoading() {}
}

private final class MockHTTPTransport: OneSayHTTPTransport, @unchecked Sendable {
    private let lock = NSLock()
    private var _requests: [OneSayHTTPRequest] = []
    private let handler: @Sendable (OneSayHTTPRequest) async throws -> OneSayHTTPResponse

    init(handler: @escaping @Sendable (OneSayHTTPRequest) async throws -> OneSayHTTPResponse) {
        self.handler = handler
    }

    var requests: [OneSayHTTPRequest] {
        lock.lock()
        defer { lock.unlock() }
        return _requests
    }

    func send(_ request: OneSayHTTPRequest) async throws -> OneSayHTTPResponse {
        lock.withLock {
            _requests.append(request)
        }
        return try await handler(request)
    }
}

final class OneSayControlTests: XCTestCase {
    // MARK: - Conformance Fixtures Resolution

    private struct ConformanceFixtureLocations {
        let consentDigestsURL: URL?
        let idempotencyURL: URL?
        let isMonorepo: Bool
    }

    private func locateConformanceFixtures(filePath: StaticString = #filePath) -> ConformanceFixtureLocations {
        let fm = FileManager.default
        if let envDir = ProcessInfo.processInfo.environment["ONESAY_CONFORMANCE_DIR"], !envDir.isEmpty {
            let base = URL(fileURLWithPath: envDir, isDirectory: true)
            return ConformanceFixtureLocations(
                consentDigestsURL: base.appendingPathComponent("consent-digests.json"),
                idempotencyURL: base.appendingPathComponent("http-idempotency.json"),
                isMonorepo: true
            )
        }

        // Walk upward from Tests/OneSayControlTests/OneSayControlTests.swift to check for monorepo layout.
        let packageRoot = URL(fileURLWithPath: String(describing: filePath))
            .deletingLastPathComponent() // OneSayControlTests
            .deletingLastPathComponent() // Tests
            .deletingLastPathComponent() // swift
        let parentDir = packageRoot.deletingLastPathComponent()
        if packageRoot.lastPathComponent == "swift" && parentDir.lastPathComponent == "sdks" {
            let repoRoot = parentDir.deletingLastPathComponent()
            let consentURL = repoRoot
                .appendingPathComponent("generated")
                .appendingPathComponent("conformance")
                .appendingPathComponent("consent")
                .appendingPathComponent("confirmation.json")
            let idemURL = repoRoot
                .appendingPathComponent("specs")
                .appendingPathComponent("openapi")
                .appendingPathComponent("idempotency-key.fixtures.json")
            if fm.fileExists(atPath: consentURL.path) && fm.fileExists(atPath: idemURL.path) {
                return ConformanceFixtureLocations(
                    consentDigestsURL: consentURL,
                    idempotencyURL: idemURL,
                    isMonorepo: true
                )
            }
        }
        return ConformanceFixtureLocations(consentDigestsURL: nil, idempotencyURL: nil, isMonorepo: false)
    }

    // MARK: - Conformance Suite 1: All 79 Consent Confirmation Canonical JSON & SHA-256 Digest Vectors

    func testConsentConfirmationCanonicalJSONAndSHA256GoldenVectors() throws {
        // Always verify pure Swift SHA-256 against NIST FIPS 180-4 empty & "abc" test vectors.
        XCTAssertEqual(
            OneSayCanonicalJSON.sha256Hex(""),
            "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
        )
        XCTAssertEqual(
            OneSayCanonicalJSON.sha256Hex("abc"),
            "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
        )

        // Verify UTF-8 byte key sorting (U+FFFD 0xEF 0xBF 0xBD sorts before U+10000 0xF0 0x90 0x80 0x80) and HTML/line-sep escaping.
        let unicodeObj: OneSayJSONValue = .object([
            "\u{10000}": .string("\u{08}\t\n\u{0C}\r\\\""),
            "\u{FFFD}": .string("<&>\u{2028}\u{2029}"),
            "2": .string("two"),
            "10": .string("ten"),
        ])
        let serialized = try OneSayCanonicalJSON.serialize(unicodeObj)
        XCTAssertEqual(
            serialized,
            "{\"10\":\"ten\",\"2\":\"two\",\"\u{FFFD}\":\"\\u003c\\u0026\\u003e\\u2028\\u2029\",\"\u{10000}\":\"\\b\\t\\n\\f\\r\\\\\\\"\"}"
        )

        // Negative integer, non-finite float, and out-of-safe-integer Double must be rejected without trapping.
        XCTAssertThrowsError(try OneSayCanonicalJSON.serialize(.integer(-1)))
        XCTAssertThrowsError(try OneSayCanonicalJSON.serialize(.number(1.5)))
        XCTAssertThrowsError(try OneSayCanonicalJSON.serialize(.number(Double(Int64.max))))
        XCTAssertThrowsError(try OneSayCanonicalJSON.serialize(.number(.nan)))
        XCTAssertThrowsError(try OneSayCanonicalJSON.serialize(.number(.infinity)))

        let locations = locateConformanceFixtures()
        guard let url = locations.consentDigestsURL else {
            XCTAssertFalse(locations.isMonorepo, "Monorepo consent conformance file must exist")
            return
        }

        struct DigestVector: Decodable {
            let id: String
            let canonical_json: String
            let sha256: String
            let normalized: OneSayJSONValue
        }
        struct BundleFormat: Decodable {
            let domain_prefix: String
            let digests: [DigestVector]
        }
        struct RepoFixtures: Decodable {
            let domain_prefix: String
            let digests: [DigestVector]
        }
        struct RepoFormat: Decodable {
            let fixtures: RepoFixtures
        }

        let rawData = try Data(contentsOf: url)
        let domainPrefix: String
        let digests: [DigestVector]
        if let bundle = try? JSONDecoder().decode(BundleFormat.self, from: rawData) {
            domainPrefix = bundle.domain_prefix
            digests = bundle.digests
        } else {
            let repo = try JSONDecoder().decode(RepoFormat.self, from: rawData)
            domainPrefix = repo.fixtures.domain_prefix
            digests = repo.fixtures.digests
        }

        XCTAssertEqual(digests.count, 79, "Expected all 79 consent-confirmation-digests golden vectors")
        XCTAssertEqual(domainPrefix, OneSayCanonicalJSON.consentDomainPrefix)

        for vector in digests {
            let actualCanonical = try OneSayCanonicalJSON.serialize(vector.normalized)
            XCTAssertEqual(
                actualCanonical,
                vector.canonical_json,
                "Canonical JSON mismatch for vector \(vector.id)"
            )
            let actualDigest = try OneSayCanonicalJSON.consentDigest(
                for: vector.normalized,
                domainPrefix: domainPrefix
            )
            XCTAssertEqual(
                actualDigest,
                vector.sha256,
                "SHA-256 digest mismatch for vector \(vector.id)"
            )
            // Also cross-check pure Swift SHA-256 directly on every vector.
            let rawBytes = Array((domainPrefix + actualCanonical).utf8)
            let pureHex = OneSayCanonicalJSON.pureSwiftSHA256(rawBytes)
                .map { String(format: "%02x", $0) }
                .joined()
            XCTAssertEqual(pureHex, vector.sha256, "Pure Swift SHA-256 mismatch for vector \(vector.id)")
        }
    }

    // MARK: - Conformance Suite 2: All HTTP Idempotency-Key Vectors

    func testHTTPIdempotencyConformanceVectors() throws {
        // Built-in sanity checks (run everywhere).
        XCTAssertTrue(OneSayIdempotency.isValid("AAAAAAAA"))
        XCTAssertTrue(OneSayIdempotency.isValid(String(repeating: "Z", count: 255)))
        XCTAssertFalse(OneSayIdempotency.isValid("aaaaaaa"))
        XCTAssertFalse(OneSayIdempotency.isValid(String(repeating: "a", count: 256)))
        XCTAssertFalse(OneSayIdempotency.isValid(""))
        XCTAssertFalse(OneSayIdempotency.isValid("original-key\n"))
        XCTAssertFalse(OneSayIdempotency.isValid(" original-key"))
        XCTAssertFalse(OneSayIdempotency.isValid(nil))
        XCTAssertTrue(OneSayIdempotency.isValid(OneSayIdempotency.generate()))

        let locations = locateConformanceFixtures()
        guard let url = locations.idempotencyURL else {
            XCTAssertFalse(locations.isMonorepo, "Monorepo idempotency fixture file must exist")
            return
        }

        struct IdempotencyCase: Decodable {
            let id: String
            let value: OneSayJSONValue
            let valid: Bool
        }
        struct IdempotencySuite: Decodable {
            let cases: [IdempotencyCase]
        }

        let data = try Data(contentsOf: url)
        let suite = try JSONDecoder().decode(IdempotencySuite.self, from: data)
        XCTAssertEqual(suite.cases.count, 18, "Expected all 18 http-idempotency conformance vectors")

        for item in suite.cases {
            let inputKey: String?
            switch item.value {
            case .string(let s):
                inputKey = s
            default:
                inputKey = nil
            }
            XCTAssertEqual(
                OneSayIdempotency.isValid(inputKey),
                item.valid,
                "Idempotency validation mismatch for case '\(item.id)'"
            )
            if item.valid {
                XCTAssertNoThrow(try OneSayIdempotency.validate(inputKey))
            } else {
                XCTAssertThrowsError(try OneSayIdempotency.validate(inputKey))
            }
        }
    }

    // MARK: - Structured Error Decoding & X-OneSay-Request-ID

    func testOneSayErrorDecodingAndRequestIDAndRetryAfter() throws {
        let envelopeJSON = """
        {
          "error": {
            "code": "rate_limited",
            "message": "Too many requests",
            "type": "rate_limit_error",
            "request_id": "req_00000000000000000000000000",
            "retryable": true,
            "details": {
              "retry_after_ms": 2500
            }
          }
        }
        """
        let decoded = OneSayError.decode(
            data: Data(envelopeJSON.utf8),
            httpStatus: 429,
            headerRequestId: "req_header_fallback",
            retryAfterMs: OneSayError.parseRetryAfterMs("4")
        )
        XCTAssertEqual(decoded.code, .rateLimited)
        XCTAssertEqual(decoded.rawCode, "rate_limited")
        XCTAssertEqual(decoded.message, "Too many requests")
        XCTAssertEqual(decoded.requestId, "req_00000000000000000000000000")
        XCTAssertEqual(decoded.httpStatus, 429)
        XCTAssertEqual(decoded.retryAfterMs, 4000)
        XCTAssertTrue(decoded.isRetryable)

        // When envelope request_id is empty, fall back to X-OneSay-Request-ID header; retry_after_ms falls back to details.
        let envelopeNoReqId = """
        {
          "error": {
            "code": "service_unavailable",
            "message": "Try again shortly",
            "type": "server_error",
            "request_id": "",
            "retryable": true,
            "details": { "retry_after_ms": 1200 }
          }
        }
        """
        let fallbackErr = OneSayError.decode(
            data: Data(envelopeNoReqId.utf8),
            httpStatus: 503,
            headerRequestId: "req_from_header_01",
            retryAfterMs: nil
        )
        XCTAssertEqual(fallbackErr.requestId, "req_from_header_01")
        XCTAssertEqual(fallbackErr.retryAfterMs, 1200)
        XCTAssertTrue(fallbackErr.isRetryable)

        // Non-JSON 503 stays retryable and preserves X-OneSay-Request-ID.
        let plainErr = OneSayError.decode(
            data: Data("Bad Gateway".utf8),
            httpStatus: 502,
            headerRequestId: "req_gateway_01",
            retryAfterMs: 3000
        )
        XCTAssertEqual(plainErr.code, .serviceUnavailable)
        XCTAssertEqual(plainErr.requestId, "req_gateway_01")
        XCTAssertEqual(plainErr.retryAfterMs, 3000)
        XCTAssertTrue(plainErr.isRetryable)

        // Non-JSON 400 is non-retryable message_invalid.
        let bad400 = OneSayError.decode(
            data: Data("nope".utf8),
            httpStatus: 400,
            headerRequestId: "req_400_01"
        )
        XCTAssertEqual(bad400.code, .messageInvalid)
        XCTAssertEqual(bad400.requestId, "req_400_01")
        XCTAssertFalse(bad400.isRetryable)
    }

    // MARK: - Server API Key (osp_*) Rejection

    func testServerAPIKeyRejectedAtConstructionAndTokenProvider() async throws {
        // Construct fake keys dynamically to avoid embedding secret-shaped literals.
        let fakePrefixes = ["osp_" + "live_", "osp_" + "dev_", "osp_" + "test_", "osp_"]
        for prefix in fakePrefixes {
            let fakeKey = prefix + "sampletoken123456"
            XCTAssertTrue(OneSayCredentialGuard.isForbiddenServerAPIKey(fakeKey))
            XCTAssertThrowsError(try OneSayControlClient(bearerToken: fakeKey)) { error in
                let err = error as? OneSayError
                XCTAssertEqual(err?.code, .tokenInvalid)
                XCTAssertEqual(err?.type, "sdk.forbidden_server_credential")
            }
        }

        // Token provider returning osp_* must throw BEFORE touching network transport.
        let transport = MockHTTPTransport { _ in
            XCTFail("Transport must not be called when tokenProvider returns a server API key")
            return OneSayHTTPResponse(statusCode: 200)
        }
        let fakeRuntimeKey = "osp_" + "live_" + "runtimesecret123"
        let client = try OneSayControlClient(
            environment: .production,
            tokenProvider: { fakeRuntimeKey },
            transport: transport
        )
        do {
            _ = try await client.getRTCConnection(connectionId: "conn_00000000000000000000000000")
            XCTFail("Expected forbiddenServerCredential error")
        } catch let error as OneSayError {
            XCTAssertEqual(error.code, .tokenInvalid)
            XCTAssertEqual(error.type, "sdk.forbidden_server_credential")
        }
        XCTAssertTrue(transport.requests.isEmpty)
    }

    // MARK: - Canonical Headers, Device Principal Isolation, and Bounded Responses

    func testCanonicalHeadersDevicePrincipalIsolationAndResponseCap() async throws {
        XCTAssertEqual(OneSaySpecMetadata.idempotencyKeyHeader, "Idempotency-Key")
        XCTAssertEqual(OneSaySpecMetadata.delegationIDHeader, "OneSay-Delegation-Id")
        XCTAssertEqual(OneSaySpecMetadata.registryDigestHeader, "OneSay-Registry-Digest")
        XCTAssertEqual(OneSaySpecMetadata.requestIDHeader, "X-OneSay-Request-ID")
        XCTAssertEqual(OneSayEnvironment.defaultEnvironment, .production)
        XCTAssertEqual(OneSayEnvironment.production.baseURL.absoluteString, "https://api.onesay.com")

        // Custom non-loopback HTTP URL must be rejected.
        XCTAssertThrowsError(
            try OneSayControlClient(environment: .custom(URL(string: "http://api.example.invalid")!))
        )
        // Loopback HTTP URL is accepted for local testing.
        XCTAssertNoThrow(
            try OneSayControlClient(environment: .custom(URL(string: "http://127.0.0.1:4410")!))
        )

        let transport = MockHTTPTransport { request in
            if request.url.path.hasSuffix("/agent-calls") {
                if request.method == .POST {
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
                            "access_token": "tok.part.sig",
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
                            "bind_handle": "\(String(repeating: "a", count: 64))",
                            "expires_at": "2026-12-08T14:00:00Z"
                          }
                        }
                      }
                    }
                    """
                    return OneSayHTTPResponse(
                        statusCode: 200,
                        headers: ["X-OneSay-Request-ID": "req_device_01"],
                        body: Data(body.utf8)
                    )
                }
                let listBody = """
                {
                  "data": [
                    {
                      "id": "call_00000000000000000000000000",
                      "state": "ended",
                      "room_id": "room_00000000000000000000000000",
                      "end_reason": "budget_exceeded"
                    }
                  ]
                }
                """
                return OneSayHTTPResponse(
                    statusCode: 200,
                    headers: ["X-OneSay-Request-ID": "req_device_02"],
                    body: Data(listBody.utf8)
                )
            }
            if request.url.path.hasSuffix("/visitor-consent/withdraw") {
                let withdrawResp = """
                {
                  "data": {
                    "visitor_content_consent_id": "vcc_00000000000000000000000000",
                    "room_id": "room_00000000000000000000000000",
                    "purpose": "conversation.content_delivery",
                    "state": "withdrawn",
                    "consent_epoch": 2,
                    "updated_at": "2026-12-08T13:00:00Z"
                  }
                }
                """
                return OneSayHTTPResponse(
                    statusCode: 200,
                    headers: ["X-OneSay-Request-ID": "req_withdraw_01"],
                    body: Data(withdrawResp.utf8)
                )
            }
            return OneSayHTTPResponse(statusCode: 404, body: Data())
        }

        // Even with contractProtocol: .v6 configured, Device principal operations MUST NEVER send OneSay-Registry-Digest!
        let deviceClient = try OneSayControlClient(
            environment: .production,
            bearerToken: "short-lived-device-jwt-token",
            transport: transport,
            contractProtocol: .v6
        )
        let started = try await deviceClient.startDeviceAgentCall(
            deviceId: "dev_00000000000000000000000000",
            request: DeviceAgentCallStartRequest(agentProfile: "call"),
            idempotencyKey: "device000001"
        )
        XCTAssertEqual(started.requestId, "req_device_01")
        if case .started(let callResource) = started.value {
            XCTAssertEqual(callResource.roomId, "room_00000000000000000000000000")
        } else {
            XCTFail("Expected immediate started device call resource")
        }

        let states = try await deviceClient.getDeviceAgentCall(deviceId: "dev_00000000000000000000000000")
        XCTAssertEqual(states.value.first?.endReason, "budget_exceeded")

        // Additional device-principal operations (getOwnDeviceConfiguration, publishDeviceRPCMethods) MUST NEVER send OneSay-Registry-Digest.
        let deviceAuxTransport = MockHTTPTransport { _ in
            OneSayHTTPResponse(statusCode: 200, body: Data("{\"data\":{}}".utf8))
        }
        let deviceAuxClient = try OneSayControlClient(
            environment: .production,
            bearerToken: "short-lived-device-jwt-token",
            transport: deviceAuxTransport,
            contractProtocol: .v6
        )
        _ = try await deviceAuxClient.executeRaw(
            operation: .getOwnDeviceConfiguration,
            pathParams: ["device_id": "dev_00000000000000000000000000"]
        )
        _ = try await deviceAuxClient.executeRaw(
            operation: .publishDeviceRPCMethods,
            pathParams: ["device_id": "dev_00000000000000000000000000"],
            bodyData: Data("{}".utf8)
        )
        XCTAssertEqual(deviceAuxTransport.requests.count, 2)
        for req in deviceAuxTransport.requests {
            XCTAssertNil(req.headers[OneSaySpecMetadata.registryDigestHeader])
        }
        do {
            _ = try await deviceAuxClient.executeRaw(
                operation: .getOwnDeviceConfiguration,
                pathParams: ["device_id": "dev_00000000000000000000000000"],
                registryDigest: OneSayContractProtocol.v6.registryDigest
            )
            XCTFail("Expected explicit registryDigest on device principal op to fail fast")
        } catch let err as OneSayError {
            XCTAssertEqual(err.type, "sdk.invalid_input")
        }

        XCTAssertEqual(transport.requests.count, 2)
        for req in transport.requests {
            XCTAssertNil(
                req.headers[OneSaySpecMetadata.registryDigestHeader],
                "Device principal operation \(req.url.path) MUST NOT send OneSay-Registry-Digest"
            )
            XCTAssertEqual(req.headers["Authorization"], "Bearer short-lived-device-jwt-token")
        }

        // Visitor consent withdraw MUST be anonymous (zero Authorization) and send ZERO notice_version.
        let guestClient = try OneSayControlClient(
            environment: .production,
            auth: .anonymous,
            transport: transport
        )
        let withdrawResult = try await guestClient.withdrawVisitorContentConsent(
            VisitorConsentWithdrawRequest(joinSecret: "join-secret-val", rejoinSecret: "rejoin-secret-val"),
            idempotencyKey: "withdraw0001"
        )
        XCTAssertEqual(withdrawResult.value.state, .withdrawn)
        XCTAssertEqual(withdrawResult.value.consentEpoch, 2)
        let withdrawReq = try XCTUnwrap(transport.requests.last)
        XCTAssertNil(withdrawReq.headers["Authorization"])
        XCTAssertEqual(withdrawReq.headers[OneSaySpecMetadata.registryDigestHeader], OneSayContractProtocol.v6.registryDigest)
        let withdrawBodyString = String(decoding: try XCTUnwrap(withdrawReq.body), as: UTF8.self)
        XCTAssertFalse(withdrawBodyString.contains("notice_version"))

        // Bounded response size cap check (oversized response must throw sdk.response_too_large).
        let hugeTransport = MockHTTPTransport { _ in
            OneSayHTTPResponse(
                statusCode: 200,
                headers: ["X-OneSay-Request-ID": "req_huge_01"],
                body: Data(repeating: 0x20, count: OneSayResponseLimits.rtcAndGuestMaxBytes + 1)
            )
        }
        let boundedClient = try OneSayControlClient(
            environment: .production,
            bearerToken: "short-lived-user-token",
            transport: hugeTransport
        )
        do {
            _ = try await boundedClient.getRTCConnection(connectionId: "conn_00000000000000000000000000")
            XCTFail("Expected responseTooLarge error")
        } catch let err as OneSayError {
            XCTAssertEqual(err.type, "sdk.response_too_large")
            XCTAssertEqual(err.requestId, "req_huge_01")
        }
    }

    // MARK: - Protocol Declaration Header Rules (P0-1)

    func testProtocolDeclarationHeaderAdmissionRulesAndUnservedRejection() async throws {
        // Every unserved contract protocol (including the provisional one in the monorepo) must fail fast at client init.
        for proto in OneSayContractProtocol.allCases where !proto.isServed {
            XCTAssertThrowsError(try OneSayControlClient(contractProtocol: proto)) { error in
                let err = error as? OneSayError
                XCTAssertEqual(err?.type, "sdk.invalid_input")
            }
        }

        let transport = MockHTTPTransport { _ in
            OneSayHTTPResponse(statusCode: 200, body: Data("{\"data\":{}}".utf8))
        }
        let clientV6 = try OneSayControlClient(
            environment: .production,
            bearerToken: "short-lived-user-token",
            transport: transport,
            contractProtocol: .v6
        )

        // Non-declaration operations MUST NEVER send OneSay-Registry-Digest even when contractProtocol: .v6 is configured.
        _ = try await clientV6.executeRaw(
            operation: .getRTCConnection,
            pathParams: ["connection_id": "conn_00000000000000000000000000"]
        )
        _ = try await clientV6.executeRaw(
            operation: .revokeRTCConnection,
            pathParams: ["connection_id": "conn_00000000000000000000000000"],
            bodyData: Data("{}".utf8)
        )
        _ = try await clientV6.executeRaw(operation: .getCurrentUser)
        _ = try await clientV6.executeRaw(operation: .listProjects)

        // Protocol 7 pairing ops: while protocol 7 is unserved they MUST NEVER auto-attach OneSay-Registry-Digest; once it is
        // served they carry the client's declared digest (v6 here), as every served operation that admits the declaration does.
        let pairingStart = transport.requests.count
        _ = try await clientV6.executeRaw(
            operation: .lookupDevicePairingSession,
            query: ["user_code": "AB0119"]
        )
        _ = try await clientV6.executeRaw(
            operation: .claimDevicePairingSession,
            bodyData: Data("{\"user_code\":\"AB0119\"}".utf8)
        )
        _ = try await clientV6.executeRaw(operation: .listMyDevices)

        XCTAssertEqual(transport.requests.count, 7)
        let expectedPairingDigest: String? = OneSayContractProtocol(rawValue: 7)?.isServed == true
            ? OneSayContractProtocol.v6.registryDigest
            : nil
        for (index, req) in transport.requests.enumerated() {
            if index >= pairingStart {
                XCTAssertEqual(
                    req.headers[OneSaySpecMetadata.registryDigestHeader],
                    expectedPairingDigest,
                    "Pairing operation \(req.url.path) digest"
                )
            } else {
                XCTAssertNil(
                    req.headers[OneSaySpecMetadata.registryDigestHeader],
                    "Operation \(req.url.path) must not auto-attach OneSay-Registry-Digest"
                )
            }
        }

        // DR-1216: listDevices admits it too (call_setup, protocol 11).
        _ = try await clientV6.executeRaw(
            operation: .listDevices,
            query: ["environment_id": "penv_00000000000000000000000000"]
        )
        XCTAssertEqual(
            transport.requests.last?.headers[OneSaySpecMetadata.registryDigestHeader],
            OneSayContractProtocol.v6.registryDigest
        )

        // getRTCMediaKeys admits OneSay-Registry-Digest (Protocol 7 generation view declaration).
        _ = try await clientV6.executeRaw(
            operation: .getRTCMediaKeys,
            pathParams: ["connection_id": "conn_00000000000000000000000000"]
        )
        XCTAssertEqual(
            transport.requests.last?.headers[OneSaySpecMetadata.registryDigestHeader],
            OneSayContractProtocol.v6.registryDigest
        )

        // Explicit registryDigest override on a non-declaration op must fail fast.
        do {
            _ = try await clientV6.executeRaw(
                operation: .getRTCConnection,
                pathParams: ["connection_id": "conn_00000000000000000000000000"],
                registryDigest: OneSayContractProtocol.v6.registryDigest
            )
            XCTFail("Expected non-declaration operation to reject explicit registryDigest")
        } catch let err as OneSayError {
            XCTAssertEqual(err.type, "sdk.invalid_input")
        }

        // Served declaration-accepting operation (createRTCConnection) DOES attach configured served v6 digest.
        _ = try await clientV6.executeRaw(
            operation: .createRTCConnection,
            bodyData: Data("{}".utf8)
        )
        XCTAssertEqual(
            transport.requests.last?.headers[OneSaySpecMetadata.registryDigestHeader],
            OneSayContractProtocol.v6.registryDigest
        )
    }

    // MARK: - URLSessionOneSayTransport Streaming Byte Cap, Content-Length & Redirect Refusal

    func testURLSessionTransportStreamingCapContentLengthAndRedirectRefusal() async throws {
        let config = URLSessionOneSayTransport.makeDefaultConfiguration()
        config.protocolClasses = [StubURLProtocol.self]
        let transport = URLSessionOneSayTransport(configuration: config)
        let targetURL = URL(string: "https://api.example.invalid/v1/test")!

        // 1. Valid response with X-OneSay-Request-ID header.
        StubURLProtocol.configure { req in
            let resp = HTTPURLResponse(
                url: req.url!,
                statusCode: 200,
                httpVersion: "HTTP/1.1",
                headerFields: ["X-OneSay-Request-ID": "req_stub_01", "Content-Length": "11"]
            )
            return (resp, [Data("{\"ok\":true}".utf8)], nil)
        }
        let okResp = try await transport.send(
            OneSayHTTPRequest(method: .GET, url: targetURL, maxResponseBytes: 64)
        )
        XCTAssertEqual(okResp.statusCode, 200)
        XCTAssertEqual(okResp.requestId, "req_stub_01")
        XCTAssertEqual(String(decoding: okResp.body, as: UTF8.self), "{\"ok\":true}")

        // 2. Oversized declared Content-Length fails immediately with sdk.response_too_large.
        StubURLProtocol.configure { req in
            let resp = HTTPURLResponse(
                url: req.url!,
                statusCode: 200,
                httpVersion: "HTTP/1.1",
                headerFields: ["X-OneSay-Request-ID": "req_cl_big", "Content-Length": "1024"]
            )
            return (resp, [Data("small".utf8)], nil)
        }
        do {
            _ = try await transport.send(
                OneSayHTTPRequest(method: .GET, url: targetURL, maxResponseBytes: 64)
            )
            XCTFail("Expected responseTooLarge for oversized Content-Length")
        } catch let err as OneSayError {
            XCTAssertEqual(err.type, "sdk.response_too_large")
            XCTAssertEqual(err.requestId, "req_cl_big")
        }

        // 3. Streamed chunks without Content-Length exceeding maxResponseBytes fail with sdk.response_too_large.
        StubURLProtocol.configure { req in
            let resp = HTTPURLResponse(
                url: req.url!,
                statusCode: 200,
                httpVersion: "HTTP/1.1",
                headerFields: ["X-OneSay-Request-ID": "req_chunk_big"]
            )
            return (resp, [Data(repeating: 0x41, count: 40), Data(repeating: 0x42, count: 40)], nil)
        }
        do {
            _ = try await transport.send(
                OneSayHTTPRequest(method: .GET, url: targetURL, maxResponseBytes: 64)
            )
            XCTFail("Expected responseTooLarge for oversized streamed chunks")
        } catch let err as OneSayError {
            XCTAssertEqual(err.type, "sdk.response_too_large")
            XCTAssertEqual(err.requestId, "req_chunk_big")
        }

        // 4. HTTP 302 redirect is refused and never followed to the Location target.
        StubURLProtocol.configure { req in
            let resp = HTTPURLResponse(
                url: req.url!,
                statusCode: 302,
                httpVersion: "HTTP/1.1",
                headerFields: ["Location": "https://redirect.example.invalid/secret"]
            )
            return (resp, [], nil)
        }
        let redirectResp = try await transport.send(
            OneSayHTTPRequest(method: .GET, url: targetURL, maxResponseBytes: 64)
        )
        XCTAssertEqual(redirectResp.statusCode, 302)
        XCTAssertEqual(StubURLProtocol.observedURLs, [targetURL])
    }

    // MARK: - Hardware Companion Pairing (RFC 8628): Crockford Base32, QR URLs, and Zero-Secret Enforcement

    func testHardwarePairingCrockfordBase32AndQRParsing() throws {
        // Normalization: lowercase, hyphens, spaces, bullets, O->0, I/L->1.
        XCTAssertEqual(try OneSayHardwarePairing.normalizePairingUserCode("ab-o i·l9"), "AB0119")
        XCTAssertEqual(try OneSayHardwarePairing.formatPairingUserCode("ab0119"), "AB0-119")

        // Reject 'U', wrong length, and non-ASCII.
        XCTAssertThrowsError(try OneSayHardwarePairing.normalizePairingUserCode("ABU123"))
        XCTAssertThrowsError(try OneSayHardwarePairing.normalizePairingUserCode("abu123"))
        XCTAssertThrowsError(try OneSayHardwarePairing.normalizePairingUserCode("ABC12"))
        XCTAssertThrowsError(try OneSayHardwarePairing.normalizePairingUserCode("ABC1234"))
        XCTAssertThrowsError(try OneSayHardwarePairing.normalizePairingUserCode("ABC12!"))

        // Valid QR URLs: /pair and /cloud/pair/ on HTTPS and loopback HTTP.
        let qr1 = try OneSayHardwarePairing.parsePairingQRCode("https://portal.example.invalid/pair?code=ab-o1l9")
        XCTAssertEqual(qr1.userCode, "AB0119")
        XCTAssertEqual(qr1.formattedUserCode, "AB0-119")
        XCTAssertEqual(qr1.path, "/pair")

        let qr2 = try OneSayHardwarePairing.parsePairingQRCode("https://portal.example.invalid/cloud/pair/?code=234-567")
        XCTAssertEqual(qr2.userCode, "234567")
        XCTAssertEqual(qr2.path, "/cloud/pair")

        let qrLoopback = try OneSayHardwarePairing.parsePairingQRCode("http://127.0.0.1:4410/cloud/pair/?code=K9M-2P4")
        XCTAssertEqual(qrLoopback.userCode, "K9M2P4")

        // Also supports ?user_code= query parameter.
        let qrUserCode = try OneSayHardwarePairing.parsePairingQRCode("https://portal.example.invalid/pair?user_code=ab-o1l9")
        XCTAssertEqual(qrUserCode.userCode, "AB0119")
        XCTAssertEqual(qrUserCode.formattedUserCode, "AB0-119")

        // ParsedPairingQRCode.init handles short userCode safely without trapping.
        let shortParsed = ParsedPairingQRCode(
            url: URL(string: "https://portal.example.invalid/pair")!,
            host: "portal.example.invalid",
            path: "/pair",
            userCode: "AB"
        )
        XCTAssertEqual(shortParsed.formattedUserCode, "AB")

        // Reject duplicate ?code=, mixed ?code=&user_code= smuggling, non-HTTPS non-loopback, invalid chars (U), wrong path, credentials, disallowed host.
        XCTAssertThrowsError(
            try OneSayHardwarePairing.parsePairingQRCode("https://portal.example.invalid/pair?code=ABC234&code=DEF567")
        )
        XCTAssertThrowsError(
            try OneSayHardwarePairing.parsePairingQRCode("https://portal.example.invalid/pair?code=ABC234&user_code=DEF567")
        )
        XCTAssertThrowsError(
            try OneSayHardwarePairing.parsePairingQRCode("https://portal.example.invalid/pair?user_code=ABC234&user_code=DEF567")
        )
        XCTAssertThrowsError(
            try OneSayHardwarePairing.parsePairingQRCode("http://portal.example.invalid/pair?code=ABC234")
        )
        XCTAssertThrowsError(
            try OneSayHardwarePairing.parsePairingQRCode("https://portal.example.invalid/pair?code=ABU234")
        )
        XCTAssertThrowsError(
            try OneSayHardwarePairing.parsePairingQRCode("https://portal.example.invalid/other?code=ABC234")
        )
        XCTAssertThrowsError(
            try OneSayHardwarePairing.parsePairingQRCode("https://user:pass@portal.example.invalid/pair?code=ABC234")
        )
        XCTAssertThrowsError(
            try OneSayHardwarePairing.parsePairingQRCode("https://portal.example.invalid/pair")
        )
        XCTAssertThrowsError(
            try OneSayHardwarePairing.parsePairingQRCode(
                "https://untrusted.example.invalid/pair?code=ABC234",
                allowedHosts: ["portal.example.invalid"]
            )
        )
    }

    func testHardwarePairingRejectsForbiddenSecretFieldsInWireResponses() async throws {
        // Clean lookup + claim + listMyDevices succeed.
        let cleanTransport = MockHTTPTransport { request in
            if request.url.path.hasSuffix("/device-pairings/lookup") {
                let json = """
                {
                  "data": {
                    "session_id": "dpair_00000000000000000000000000",
                    "status": "pending",
                    "board_family": "esp-mosaico",
                    "hardware_short_id": "A1B2C3",
                    "model": "Mosaico",
                    "ownership_state": "unclaimed",
                    "expires_at": "2026-12-08T14:00:00Z",
                    "workspaces": []
                  }
                }
                """
                return OneSayHTTPResponse(statusCode: 200, headers: ["X-OneSay-Request-ID": "req_pair_1"], body: Data(json.utf8))
            }
            if request.url.path.hasSuffix("/device-pairings/claim") {
                let json = """
                {
                  "data": {
                    "session_id": "dpair_00000000000000000000000000",
                    "status": "claimed",
                    "device": {
                      "id": "dev_00000000000000000000000000",
                      "project_id": "prj_00000000000000000000000000",
                      "environment_id": "penv_00000000000000000000000000",
                      "application_id": "app_00000000000000000000000000",
                      "name": "My Companion",
                      "model": "Mosaico",
                      "status": "active",
                      "firmware_version": "0.1.13",
                      "sdk_version": "0.1.11",
                      "metadata": {},
                      "created_at": "2026-12-08T13:00:00Z",
                      "updated_at": "2026-12-08T13:00:00Z"
                    },
                    "organization_id": "org_00000000000000000000000000",
                    "project_id": "prj_00000000000000000000000000",
                    "environment_id": "penv_00000000000000000000000000",
                    "application_id": "app_00000000000000000000000000",
                    "reused_existing_device": false,
                    "standing_consent_required": false
                  }
                }
                """
                return OneSayHTTPResponse(statusCode: 200, headers: ["X-OneSay-Request-ID": "req_pair_2"], body: Data(json.utf8))
            }
            let listJson = """
            { "data": [] }
            """
            return OneSayHTTPResponse(statusCode: 200, headers: ["X-OneSay-Request-ID": "req_pair_3"], body: Data(listJson.utf8))
        }

        let client = try OneSayControlClient(
            environment: .production,
            bearerToken: "user-bearer-token-123",
            transport: cleanTransport
        )
        let lookup = try await client.lookupDevicePairing(userCode: "ab-o1l9")
        XCTAssertEqual(lookup.value.hardwareShortId, "A1B2C3")
        XCTAssertTrue(cleanTransport.requests[0].url.query?.contains("user_code=AB0119") == true)
        XCTAssertNil(cleanTransport.requests[0].headers[OneSaySpecMetadata.registryDigestHeader])

        let claim = try await client.claimDevicePairing(
            DevicePairingConfirmRequest(userCode: "ab-o1l9", workspaceMode: "personal_default"),
            idempotencyKey: "claim0000001"
        )
        XCTAssertEqual(claim.value.device.id, "dev_00000000000000000000000000")
        XCTAssertNil(cleanTransport.requests[1].headers[OneSaySpecMetadata.registryDigestHeader])

        let devices = try await client.listMyDevices()
        XCTAssertEqual(devices.value.count, 0)
        XCTAssertNil(cleanTransport.requests[2].headers[OneSaySpecMetadata.registryDigestHeader])

        // Response containing forbidden device_secret MUST fail closed.
        let leakyTransport = MockHTTPTransport { _ in
            let leaky = """
            {
              "data": {
                "session_id": "dpair_00000000000000000000000000",
                "status": "pending",
                "board_family": "esp-mosaico",
                "hardware_short_id": "A1B2C3",
                "model": "Mosaico",
                "ownership_state": "unclaimed",
                "expires_at": "2026-12-08T14:00:00Z",
                "device_secret": "should-never-appear",
                "workspaces": []
              }
            }
            """
            return OneSayHTTPResponse(statusCode: 200, body: Data(leaky.utf8))
        }
        let leakyClient = try OneSayControlClient(
            environment: .production,
            bearerToken: "user-bearer-token-123",
            transport: leakyTransport
        )
        do {
            _ = try await leakyClient.lookupDevicePairing(userCode: "ABC234")
            XCTFail("Expected pairing secret violation error")
        } catch let error as OneSayError {
            XCTAssertEqual(error.type, "sdk.pairing_secret_violation")
        }
    }

    // MARK: - All 306 Generated Operation Descriptors

    func testGeneratedOperationRegistryCompleteness() {
        XCTAssertEqual(OneSayOperationId.allCases.count, OneSaySpecMetadata.operationCount)
        XCTAssertEqual(OneSayOperationRegistry.all.count, OneSaySpecMetadata.operationCount)
        XCTAssertEqual(OneSayOperationRegistry.byId.count, OneSaySpecMetadata.operationCount)

        let locations = locateConformanceFixtures()
        if locations.isMonorepo {
            XCTAssertEqual(OneSayOperationId.allCases.count, 306, "Expected all 306 generated OpenAPI operations")
        }

        // Spot-check critical generated descriptors.
        let joinDesc = OneSayOperationRegistry.descriptor(for: .joinAgentCall)
        XCTAssertEqual(joinDesc.method, .POST)
        XCTAssertEqual(joinDesc.path, "/v1/agent-calls/join")
        XCTAssertEqual(joinDesc.auth, .anonymous)
        XCTAssertEqual(joinDesc.idempotency, .required)

        let rtcCreate = OneSayOperationRegistry.descriptor(for: .createRTCConnection)
        XCTAssertEqual(rtcCreate.method, .POST)
        XCTAssertEqual(rtcCreate.path, "/v1/rtc/connections")
        XCTAssertEqual(rtcCreate.auth, .bearer)
        XCTAssertEqual(rtcCreate.idempotency, .required)

        let claimPair = OneSayOperationRegistry.descriptor(for: .claimDevicePairingSession)
        XCTAssertEqual(claimPair.method, .POST)
        XCTAssertEqual(claimPair.path, "/v1/device-pairings/claim")
        XCTAssertEqual(claimPair.contractProtocol, 7)

        let withdrawDesc = OneSayOperationRegistry.descriptor(for: .withdrawVisitorContentConsent)
        XCTAssertEqual(withdrawDesc.method, .POST)
        XCTAssertEqual(withdrawDesc.path, "/v1/agent-calls/visitor-consent/withdraw")
        XCTAssertEqual(withdrawDesc.auth, .anonymous)
        XCTAssertEqual(withdrawDesc.contractProtocol, 6)
    }
}
