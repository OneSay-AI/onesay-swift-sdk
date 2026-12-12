import Foundation
import OneSayControl

/// Platform-independent RTC token response mapped directly to upstream `LiveKit.TokenSourceResponse`.
public struct OneSayTokenResponse: Sendable, Equatable {
    public let serverUrl: String
    public let participantToken: String
    public let participantName: String?
    public let roomName: String?

    public init(
        serverUrl: String,
        participantToken: String,
        participantName: String? = nil,
        roomName: String? = nil
    ) {
        self.serverUrl = serverUrl
        self.participantToken = participantToken
        self.participantName = participantName
        self.roomName = roomName
    }

    public var serverURL: URL? {
        URL(string: serverUrl)
    }
}

/// Non-secret metadata captured from the latest successful pre-join admission.
/// Intentionally omits raw bearer credentials, access tokens, and rejoin secrets.
public struct OneSayAdmissionSnapshot: Sendable, Equatable {
    public let roomId: String?
    public let connectionId: String?
    public let participantId: String?
    public let agentCallLinkId: String?
    public let connectionGeneration: Int64?
    public let consent: OneSayVisitorConsentSnapshot?
    public let capabilities: RTCConnectionCapabilities?
    public let microphonePublicationId: String?

    public init(
        roomId: String?,
        connectionId: String?,
        participantId: String?,
        agentCallLinkId: String? = nil,
        connectionGeneration: Int64? = nil,
        consent: OneSayVisitorConsentSnapshot? = nil,
        capabilities: RTCConnectionCapabilities? = nil,
        microphonePublicationId: String? = nil
    ) {
        self.roomId = roomId
        self.connectionId = connectionId
        self.participantId = participantId
        self.agentCallLinkId = agentCallLinkId
        self.connectionGeneration = connectionGeneration
        self.consent = consent
        self.capabilities = capabilities
        self.microphonePublicationId = microphonePublicationId
    }
}

/// Supported pre-join admission modes for `OneSayTokenSourceCore`.
public enum OneSayTokenSourceMode: Sendable {
    /// Mode A: Anonymous shareable Agent Call Link (`POST /v1/agent-calls/join`).
    case guest(
        environment: OneSayEnvironment = .production,
        joinSecret: String,
        displayName: String,
        rejoinSecret: String? = nil,
        visitorContentConsent: VisitorContentConsentDecisionInput? = nil,
        protocolDigest: String? = nil,
        idempotencyKey: String? = nil
    )

    /// Mode B: Authenticated Room admission (`POST /v1/rtc/connections`) with HTTP 202 room-preparation polling.
    case authenticated(
        control: OneSayControlClient,
        roomId: String,
        appSessionId: String,
        delegationId: String? = nil,
        mediaEncryption: String? = nil,
        microphoneSourceId: String? = nil,
        agent: RTCConnectionAgentOptions? = nil,
        idempotencyKey: String? = nil
    )

    /// Mode C: Device-initiated Agent Call (`POST /v1/devices/{deviceId}/agent-calls`; ZERO `OneSay-Registry-Digest`).
    case device(
        environment: OneSayEnvironment = .production,
        deviceId: String,
        agentProfile: String = OneSayTokenSourceCore.defaultDeviceAgentProfile,
        sourceId: String? = nil,
        deviceAccessTokenProvider: OneSayTokenProvider,
        idempotencyKey: String? = nil
    )
}

/// Platform-independent pre-join token source actor powering `OneSayTokenSource`.
///
/// Architectural guarantees:
/// - Zero local wall-clock JWT expiry validation (the realtime server validates token expiry authoritatively).
/// - Zero post-join Control mutation calls and zero client-side call-expiry timers.
/// - Rejoin secrets live strictly in memory and are zeroized immediately on `clearSecrets()`,
///   cancelling all in-flight admission/retry work and re-checking `cleared` after every `await`.
public actor OneSayTokenSourceCore {
    public static let maxRoomPreparationAttempts: Int = 20
    public static let maxRoomPreparationRetryDelayMs: Int = 5_000
    /// The default agent profile for Mode C device-initiated calls: `call`, the Environment's realtime Agent, the one
    /// profile OneSay offers. The service refuses any other profile with `resource_not_found`.
    public static let defaultDeviceAgentProfile: String = "call"
    private static let guestSecretLength: Int = 43

    private enum StoredMode: Sendable {
        case guest(
            environment: OneSayEnvironment,
            displayName: String,
            visitorContentConsent: VisitorContentConsentDecisionInput?,
            protocolDigest: String?,
            initialIdempotencyKey: String?
        )
        case authenticated(
            control: OneSayControlClient,
            roomId: String,
            appSessionId: String,
            delegationId: String?,
            mediaEncryption: String?,
            microphoneSourceId: String?,
            agent: RTCConnectionAgentOptions?,
            initialIdempotencyKey: String?
        )
        case device(
            environment: OneSayEnvironment,
            deviceId: String,
            agentProfile: String,
            sourceId: String?,
            deviceAccessTokenProvider: OneSayTokenProvider,
            initialIdempotencyKey: String?
        )
    }

    private let storedMode: StoredMode
    private let transport: any OneSayHTTPTransport
    private let sleepNanoseconds: @Sendable (UInt64) async throws -> Void
    private let idempotencyKeyGenerator: @Sendable () -> String

    private var cleared: Bool = false
    private var usedInitialKey: Bool = false
    private var joinSecretBytes: [UInt8]
    private var rejoinSecretBytes: [UInt8]
    private var activeCancellables: [UUID: @Sendable () -> Void] = [:]

    /// Latest non-secret admission metadata from a successful `fetch()`.
    public private(set) var lastAdmission: OneSayAdmissionSnapshot?

    public init(
        mode: OneSayTokenSourceMode,
        transport: any OneSayHTTPTransport = URLSessionOneSayTransport(),
        sleepNanoseconds: @escaping @Sendable (UInt64) async throws -> Void = { try await Task.sleep(nanoseconds: $0) },
        idempotencyKeyGenerator: @escaping @Sendable () -> String = { OneSayIdempotency.generate() }
    ) {
        self.transport = transport
        self.sleepNanoseconds = sleepNanoseconds
        self.idempotencyKeyGenerator = idempotencyKeyGenerator

        switch mode {
        case let .guest(environment, joinSecret, displayName, rejoinSecret, visitorContentConsent, protocolDigest, idempotencyKey):
            self.storedMode = .guest(
                environment: environment,
                displayName: displayName,
                visitorContentConsent: visitorContentConsent,
                protocolDigest: protocolDigest,
                initialIdempotencyKey: idempotencyKey
            )
            self.joinSecretBytes = Array(joinSecret.utf8)
            self.rejoinSecretBytes = rejoinSecret.map { Array($0.utf8) } ?? []
        case let .authenticated(control, roomId, appSessionId, delegationId, mediaEncryption, microphoneSourceId, agent, idempotencyKey):
            self.storedMode = .authenticated(
                control: control,
                roomId: roomId,
                appSessionId: appSessionId,
                delegationId: delegationId,
                mediaEncryption: mediaEncryption,
                microphoneSourceId: microphoneSourceId,
                agent: agent,
                initialIdempotencyKey: idempotencyKey
            )
            self.joinSecretBytes = []
            self.rejoinSecretBytes = []
        case let .device(environment, deviceId, agentProfile, sourceId, deviceAccessTokenProvider, idempotencyKey):
            self.storedMode = .device(
                environment: environment,
                deviceId: deviceId,
                agentProfile: agentProfile,
                sourceId: sourceId,
                deviceAccessTokenProvider: deviceAccessTokenProvider,
                initialIdempotencyKey: idempotencyKey
            )
            self.joinSecretBytes = []
            self.rejoinSecretBytes = []
        }
    }

    /// Whether `clearSecrets()` has been invoked on this token source.
    public var isCleared: Bool {
        cleared
    }

    /// Whether an in-memory guest `rejoin_secret` is currently cached (never exposes the raw secret).
    public var hasCachedRejoinSecret: Bool {
        !cleared && !rejoinSecretBytes.isEmpty
    }

    /// Immediately cancels every in-flight admission HTTP task and preparation sleep,
    /// zeroizes all in-memory secrets (`join_secret`, `rejoin_secret`), and prevents any
    /// racing fetch from persisting secrets or returning credentials.
    public func clearSecrets() {
        cleared = true
        let cancellations = Array(activeCancellables.values)
        activeCancellables.removeAll()
        for cancel in cancellations {
            cancel()
        }
        Self.zeroize(&joinSecretBytes)
        Self.zeroize(&rejoinSecretBytes)
        lastAdmission = nil
    }

    /// Fetches fresh pre-join RTC credentials for stock LiveKit `Session` / `Room`.
    public func fetch(participantNameOverride: String? = nil) async throws -> OneSayTokenResponse {
        try assertNotCleared()
        switch storedMode {
        case let .guest(environment, displayName, visitorContentConsent, protocolDigest, initialKey):
            return try await fetchGuest(
                environment: environment,
                displayName: participantNameOverride ?? displayName,
                visitorContentConsent: visitorContentConsent,
                protocolDigest: protocolDigest,
                initialIdempotencyKey: initialKey
            )
        case let .authenticated(control, roomId, appSessionId, delegationId, mediaEncryption, microphoneSourceId, agent, initialKey):
            return try await fetchAuthenticated(
                control: control,
                roomId: roomId,
                appSessionId: appSessionId,
                delegationId: delegationId,
                mediaEncryption: mediaEncryption,
                microphoneSourceId: microphoneSourceId,
                agent: agent,
                participantNameOverride: participantNameOverride,
                initialIdempotencyKey: initialKey
            )
        case let .device(environment, deviceId, agentProfile, sourceId, deviceAccessTokenProvider, initialKey):
            return try await fetchDevice(
                environment: environment,
                deviceId: deviceId,
                agentProfile: agentProfile,
                sourceId: sourceId,
                deviceAccessTokenProvider: deviceAccessTokenProvider,
                participantNameOverride: participantNameOverride,
                initialIdempotencyKey: initialKey
            )
        }
    }

    /// Grants visitor conversation content delivery consent using the guest token source's
    /// in-memory `join_secret` and cached `rejoin_secret` without exposing secrets to UI state.
    public func grantVisitorContentConsent(
        noticeVersion: String? = nil,
        idempotencyKey: String? = nil
    ) async throws -> VisitorContentConsentResource {
        try assertNotCleared()
        guard case let .guest(environment, _, _, protocolDigest, _) = storedMode else {
            throw OneSayError.invalidInput("grantVisitorContentConsent is only available in guest mode.")
        }
        guard !joinSecretBytes.isEmpty, !rejoinSecretBytes.isEmpty else {
            throw OneSayError(
                code: .resourceStateInvalid,
                message: "Guest seat secrets are unavailable; join the call before mutating visitor consent.",
                type: "sdk.guest_secrets_unavailable",
                isRetryable: false
            )
        }
        let joinSecret = String(decoding: joinSecretBytes, as: UTF8.self)
        let rejoinSecret = String(decoding: rejoinSecretBytes, as: UTF8.self)
        let client = try OneSayControlClient(environment: environment, auth: .anonymous, transport: transport)
        let key = try resolveRequestKey(explicit: idempotencyKey)
        let req = VisitorConsentRequest(
            joinSecret: joinSecret,
            rejoinSecret: rejoinSecret,
            noticeVersion: noticeVersion
        )
        let response = try await runTracked {
            try await client.grantVisitorContentConsent(req, idempotencyKey: key, protocolDigest: protocolDigest)
        }
        try assertNotCleared()
        updateAdmissionConsent(from: response.value)
        return response.value
    }

    /// Immediately withdraws visitor conversation content delivery consent using the guest
    /// token source's in-memory `join_secret` and cached `rejoin_secret` (zero `notice_version`).
    public func withdrawVisitorContentConsent(
        idempotencyKey: String? = nil
    ) async throws -> VisitorContentConsentResource {
        try assertNotCleared()
        guard case let .guest(environment, _, _, protocolDigest, _) = storedMode else {
            throw OneSayError.invalidInput("withdrawVisitorContentConsent is only available in guest mode.")
        }
        guard !joinSecretBytes.isEmpty, !rejoinSecretBytes.isEmpty else {
            throw OneSayError(
                code: .resourceStateInvalid,
                message: "Guest seat secrets are unavailable; join the call before withdrawing visitor consent.",
                type: "sdk.guest_secrets_unavailable",
                isRetryable: false
            )
        }
        let joinSecret = String(decoding: joinSecretBytes, as: UTF8.self)
        let rejoinSecret = String(decoding: rejoinSecretBytes, as: UTF8.self)
        let client = try OneSayControlClient(environment: environment, auth: .anonymous, transport: transport)
        let key = try resolveRequestKey(explicit: idempotencyKey)
        let req = VisitorConsentWithdrawRequest(
            joinSecret: joinSecret,
            rejoinSecret: rejoinSecret
        )
        let response = try await runTracked {
            try await client.withdrawVisitorContentConsent(req, idempotencyKey: key, protocolDigest: protocolDigest)
        }
        try assertNotCleared()
        updateAdmissionConsent(from: response.value)
        return response.value
    }

    /// Post-disconnect helper for device-initiated calls: reads the latest call state and `end_reason`
    /// (`budget_exceeded`, `consent_revoked`, `delegation_revoked`, etc.) AFTER stock `Room` disconnects.
    public func fetchPostDisconnectDeviceCallState(roomId: String? = nil) async throws -> DeviceAgentCallState? {
        guard case let .device(environment, deviceId, _, _, tokenProvider, _) = storedMode else {
            throw OneSayError.invalidInput("fetchPostDisconnectDeviceCallState is only available in device mode.")
        }
        let client = try OneSayControlClient(
            environment: environment,
            auth: .bearerTokenProvider(tokenProvider),
            transport: transport
        )
        let targetRoomId = roomId ?? lastAdmission?.roomId
        let response = try await client.getDeviceAgentCall(deviceId: deviceId)
        if let targetRoomId {
            return response.value.first { $0.roomId == targetRoomId } ?? response.value.first
        }
        return response.value.first
    }

    // MARK: - Private Mode Implementations

    private func fetchGuest(
        environment: OneSayEnvironment,
        displayName: String,
        visitorContentConsent: VisitorContentConsentDecisionInput?,
        protocolDigest: String?,
        initialIdempotencyKey: String?
    ) async throws -> OneSayTokenResponse {
        try assertNotCleared()
        try Self.validateDisplayName(displayName)

        let joinSecret = String(decoding: joinSecretBytes, as: UTF8.self)
        guard Self.isValidGuestSecret(joinSecret) else {
            throw OneSayError.invalidInput(
                "joinSecret must be a 43-character URL-safe token ([A-Za-z0-9_-])."
            )
        }
        let currentRejoinSecret: String?
        if rejoinSecretBytes.isEmpty {
            currentRejoinSecret = nil
        } else {
            let value = String(decoding: rejoinSecretBytes, as: UTF8.self)
            guard Self.isValidGuestSecret(value) else {
                throw OneSayError.invalidInput(
                    "rejoinSecret must be a 43-character URL-safe token ([A-Za-z0-9_-])."
                )
            }
            currentRejoinSecret = value
        }

        // Only omit initial visitor_content_consent once a rejoin_secret is present,
        // so retrying after a transient first-join failure still submits initial consent.
        let isReconnect = currentRejoinSecret != nil
        let requestKey = try nextIdempotencyKey(initialKey: initialIdempotencyKey, isDelegated: false)
        let joinRequest = AgentCallJoinRequest(
            joinSecret: joinSecret,
            displayName: displayName,
            rejoinSecret: currentRejoinSecret,
            visitorContentConsent: isReconnect ? nil : visitorContentConsent
        )

        let client = try OneSayControlClient(environment: environment, auth: .anonymous, transport: transport)
        let response = try await runTracked {
            try await client.joinAgentCall(
                joinRequest,
                idempotencyKey: requestKey,
                protocolDigest: protocolDigest
            )
        }

        // Re-check `cleared` immediately after awaiting network I/O BEFORE storing any secret or returning token.
        try assertNotCleared()

        let resource = response.value
        guard !resource.roomId.isEmpty else {
            throw OneSayError.responseInvalid(
                "Guest admission response is missing room_id.",
                httpStatus: response.statusCode,
                requestId: response.requestId
            )
        }
        guard Self.isAdmittedConnectionState(resource.state), resource.revokedAt == nil else {
            throw OneSayError.responseInvalid(
                "Guest admission returned non-connectable connection state '\(resource.state)'.",
                httpStatus: response.statusCode,
                requestId: response.requestId
            )
        }
        let (serverUrl, participantToken) = try validateConnectionMaterial(
            resource.connectionMaterial,
            httpStatus: response.statusCode,
            requestId: response.requestId
        )

        if let nextRejoin = resource.rejoinSecret {
            guard Self.isValidGuestSecret(nextRejoin) else {
                throw OneSayError.responseInvalid(
                    "Guest admission returned a malformed rejoin_secret.",
                    httpStatus: response.statusCode,
                    requestId: response.requestId
                )
            }
            try assertNotCleared()
            Self.zeroize(&rejoinSecretBytes)
            rejoinSecretBytes = Array(nextRejoin.utf8)
        }

        let consentSnapshot = OneSayVisitorConsentSnapshot.parse(
            state: resource.contentConsentState,
            epoch: resource.contentConsentEpoch
        ) ?? OneSayVisitorConsentSnapshot.parseFromJWTClaims(participantToken)

        try assertNotCleared()
        lastAdmission = OneSayAdmissionSnapshot(
            roomId: resource.roomId,
            connectionId: resource.connectionId,
            participantId: resource.participantId,
            agentCallLinkId: resource.agentCallLinkId,
            connectionGeneration: resource.connectionGeneration,
            consent: consentSnapshot,
            capabilities: resource.capabilities,
            microphonePublicationId: resource.microphonePublication.publicationId
        )

        return OneSayTokenResponse(
            serverUrl: serverUrl,
            participantToken: participantToken,
            participantName: displayName,
            roomName: resource.roomId
        )
    }

    private func fetchAuthenticated(
        control: OneSayControlClient,
        roomId: String,
        appSessionId: String,
        delegationId: String?,
        mediaEncryption: String?,
        microphoneSourceId: String?,
        agent: RTCConnectionAgentOptions?,
        participantNameOverride: String?,
        initialIdempotencyKey: String?
    ) async throws -> OneSayTokenResponse {
        try assertNotCleared()
        guard !roomId.isEmpty, !appSessionId.isEmpty else {
            throw OneSayError.invalidInput("roomId and appSessionId must not be empty.")
        }

        let isDelegated = delegationId != nil
        if isDelegated, initialIdempotencyKey == nil {
            throw OneSayError.invalidInput(
                "Delegated RTC connections require an explicit Consent-bound idempotencyKey."
            )
        }

        let baseKey = try nextIdempotencyKey(initialKey: initialIdempotencyKey, isDelegated: isDelegated)
        let payload = RTCConnectionCreateRequest(
            roomId: roomId,
            appSessionId: appSessionId,
            mediaEncryption: mediaEncryption,
            microphoneSourceId: microphoneSourceId,
            agent: agent
        )

        var currentAttemptKey = baseKey
        for attempt in 0...Self.maxRoomPreparationAttempts {
            try assertNotCleared()
            let requestAttemptKey = currentAttemptKey
            let response = try await runTracked {
                try await control.createRTCConnection(
                    payload,
                    idempotencyKey: requestAttemptKey,
                    delegationId: delegationId
                )
            }

            // Re-check `cleared` immediately after awaiting HTTP response.
            try assertNotCleared()

            switch response.value {
            case .admitted(let resource):
                guard resource.roomId == roomId else {
                    throw OneSayError.responseInvalid(
                        "RTC connection admission targeted a different room.",
                        httpStatus: response.statusCode,
                        requestId: response.requestId
                    )
                }
                guard resource.appSessionId == appSessionId else {
                    throw OneSayError.responseInvalid(
                        "RTC connection admission targeted a different application session.",
                        httpStatus: response.statusCode,
                        requestId: response.requestId
                    )
                }
                guard Self.isAdmittedConnectionState(resource.state), resource.revokedAt == nil else {
                    throw OneSayError.responseInvalid(
                        "RTC connection admission returned non-connectable state '\(resource.state)'.",
                        httpStatus: response.statusCode,
                        requestId: response.requestId
                    )
                }
                let (serverUrl, participantToken) = try validateConnectionMaterial(
                    resource.connectionMaterial,
                    httpStatus: response.statusCode,
                    requestId: response.requestId
                )
                try assertNotCleared()
                lastAdmission = OneSayAdmissionSnapshot(
                    roomId: resource.roomId,
                    connectionId: resource.connectionId,
                    participantId: resource.participantId,
                    connectionGeneration: resource.connectionGeneration,
                    consent: OneSayVisitorConsentSnapshot.parseFromJWTClaims(participantToken),
                    capabilities: resource.capabilities,
                    microphonePublicationId: resource.microphonePublication?.publicationId
                )
                return OneSayTokenResponse(
                    serverUrl: serverUrl,
                    participantToken: participantToken,
                    participantName: participantNameOverride,
                    roomName: resource.roomId
                )

            case .preparing(let prep):
                guard prep.roomId == roomId else {
                    throw OneSayError.responseInvalid(
                        "RTC room preparation response targeted a different room.",
                        httpStatus: response.statusCode,
                        requestId: response.requestId
                    )
                }
                guard prep.state == "preparing", prep.retryAfterMs >= 1 else {
                    throw OneSayError.responseInvalid(
                        "RTC room preparation response has invalid state or retry_after_ms.",
                        httpStatus: response.statusCode,
                        requestId: response.requestId
                    )
                }
                let clampedMs = min(prep.retryAfterMs, Self.maxRoomPreparationRetryDelayMs)
                if isDelegated || attempt >= Self.maxRoomPreparationAttempts {
                    throw OneSayError(
                        code: .serviceUnavailable,
                        message: isDelegated
                            ? "Room is preparing; delegated connection requires a fresh Consent-bound retry."
                            : "Room preparation did not complete within maximum retry attempts.",
                        type: "sdk.rtc_room_preparing",
                        requestId: response.requestId,
                        httpStatus: response.statusCode,
                        retryAfterMs: clampedMs,
                        isRetryable: true
                    )
                }
                // Derive the next retry key BEFORE sleeping so 255-byte overflow surfaces immediately as retryable preparing.
                let nextKey: String
                do {
                    nextKey = try OneSayIdempotency.deriveRoomPreparationKey(baseKey: baseKey, attempt: attempt + 1)
                } catch {
                    throw OneSayError(
                        code: .serviceUnavailable,
                        message: "Room is preparing; retry with a shorter idempotency key.",
                        type: "sdk.rtc_room_preparing",
                        requestId: response.requestId,
                        httpStatus: response.statusCode,
                        retryAfterMs: clampedMs,
                        isRetryable: true
                    )
                }
                currentAttemptKey = nextKey
                let delayNanoseconds = UInt64(clampedMs) * 1_000_000
                let sleepFn = self.sleepNanoseconds
                try await runTracked {
                    try await sleepFn(delayNanoseconds)
                }
                // Re-check `cleared` immediately after waking from preparation sleep.
                try assertNotCleared()
            }
        }

        throw OneSayError(
            code: .serviceUnavailable,
            message: "Room preparation did not complete.",
            type: "sdk.rtc_room_preparing",
            isRetryable: true
        )
    }

    private func fetchDevice(
        environment: OneSayEnvironment,
        deviceId: String,
        agentProfile: String,
        sourceId: String?,
        deviceAccessTokenProvider: @escaping OneSayTokenProvider,
        participantNameOverride: String?,
        initialIdempotencyKey: String?
    ) async throws -> OneSayTokenResponse {
        try assertNotCleared()
        guard !deviceId.isEmpty else {
            throw OneSayError.invalidInput("deviceId must not be empty.")
        }
        guard !agentProfile.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw OneSayError.invalidInput("agentProfile must not be empty.")
        }
        let baseKey = try nextIdempotencyKey(initialKey: initialIdempotencyKey, isDelegated: false)
        // Device client intentionally has NO contractProtocol or registryDigest configured,
        // and OneSayControlClient enforces ZERO OneSay-Registry-Digest on device principal operations.
        let client = try OneSayControlClient(
            environment: environment,
            auth: .bearerTokenProvider(deviceAccessTokenProvider),
            transport: transport
        )
        let req = DeviceAgentCallStartRequest(agentProfile: agentProfile, sourceId: sourceId)

        var currentAttemptKey = baseKey
        var preparingRoomId: String?
        for attempt in 0...Self.maxRoomPreparationAttempts {
            try assertNotCleared()
            let requestAttemptKey = currentAttemptKey
            let response = try await runTracked {
                try await client.startDeviceAgentCall(
                    deviceId: deviceId,
                    request: req,
                    idempotencyKey: requestAttemptKey
                )
            }

            try assertNotCleared()

            switch response.value {
            case .started(let resource):
                guard !resource.roomId.isEmpty else {
                    throw OneSayError.responseInvalid(
                        "Device agent call response is missing room_id.",
                        httpStatus: response.statusCode,
                        requestId: response.requestId
                    )
                }
                guard resource.connection.roomId == resource.roomId else {
                    throw OneSayError.responseInvalid(
                        "Device agent call connection.room_id does not match room_id.",
                        httpStatus: response.statusCode,
                        requestId: response.requestId
                    )
                }
                if let expectedRoomId = preparingRoomId, resource.roomId != expectedRoomId {
                    throw OneSayError.responseInvalid(
                        "Device agent call admission targeted a different room than preparation.",
                        httpStatus: response.statusCode,
                        requestId: response.requestId
                    )
                }
                guard Self.isAdmittedConnectionState(resource.connection.state),
                      resource.connection.revokedAt == nil else {
                    throw OneSayError.responseInvalid(
                        "Device agent call returned non-connectable state '\(resource.connection.state)'.",
                        httpStatus: response.statusCode,
                        requestId: response.requestId
                    )
                }
                let (serverUrl, participantToken) = try validateConnectionMaterial(
                    resource.connection.connectionMaterial,
                    httpStatus: response.statusCode,
                    requestId: response.requestId
                )

                try assertNotCleared()
                lastAdmission = OneSayAdmissionSnapshot(
                    roomId: resource.roomId,
                    connectionId: resource.connection.connectionId,
                    participantId: resource.connection.participantId,
                    connectionGeneration: resource.connection.connectionGeneration,
                    consent: OneSayVisitorConsentSnapshot.parseFromJWTClaims(participantToken),
                    capabilities: resource.connection.capabilities,
                    microphonePublicationId: resource.publication.publicationId
                )

                return OneSayTokenResponse(
                    serverUrl: serverUrl,
                    participantToken: participantToken,
                    participantName: participantNameOverride,
                    roomName: resource.roomId
                )

            case .preparing(let prep):
                guard !prep.roomId.isEmpty else {
                    throw OneSayError.responseInvalid(
                        "Device room preparation response is missing room_id.",
                        httpStatus: response.statusCode,
                        requestId: response.requestId
                    )
                }
                if let expectedRoomId = preparingRoomId, prep.roomId != expectedRoomId {
                    throw OneSayError.responseInvalid(
                        "Device room preparation response changed room_id across retries.",
                        httpStatus: response.statusCode,
                        requestId: response.requestId
                    )
                }
                guard prep.state == "preparing", prep.retryAfterMs >= 1 else {
                    throw OneSayError.responseInvalid(
                        "Device room preparation response has invalid state or retry_after_ms.",
                        httpStatus: response.statusCode,
                        requestId: response.requestId
                    )
                }
                preparingRoomId = prep.roomId
                let clampedMs = min(prep.retryAfterMs, Self.maxRoomPreparationRetryDelayMs)
                if attempt >= Self.maxRoomPreparationAttempts {
                    throw OneSayError(
                        code: .serviceUnavailable,
                        message: "Device room preparation did not complete within maximum retry attempts.",
                        type: "sdk.rtc_room_preparing",
                        requestId: response.requestId,
                        httpStatus: response.statusCode,
                        retryAfterMs: clampedMs,
                        isRetryable: true
                    )
                }
                let nextKey: String
                do {
                    nextKey = try OneSayIdempotency.deriveRoomPreparationKey(baseKey: baseKey, attempt: attempt + 1)
                } catch {
                    throw OneSayError(
                        code: .serviceUnavailable,
                        message: "Device room is preparing; retry with a shorter idempotency key.",
                        type: "sdk.rtc_room_preparing",
                        requestId: response.requestId,
                        httpStatus: response.statusCode,
                        retryAfterMs: clampedMs,
                        isRetryable: true
                    )
                }
                currentAttemptKey = nextKey
                let delayNanoseconds = UInt64(clampedMs) * 1_000_000
                let sleepFn = self.sleepNanoseconds
                try await runTracked {
                    try await sleepFn(delayNanoseconds)
                }
                try assertNotCleared()
            }
        }

        throw OneSayError(
            code: .serviceUnavailable,
            message: "Device room preparation did not complete.",
            type: "sdk.rtc_room_preparing",
            isRetryable: true
        )
    }

    // MARK: - Helpers

    private func assertNotCleared() throws {
        if cleared || Task.isCancelled {
            throw OneSayError.cancelled()
        }
    }

    private func nextIdempotencyKey(initialKey: String?, isDelegated: Bool) throws -> String {
        if !usedInitialKey {
            let validated: String
            if let initialKey {
                validated = try OneSayIdempotency.validate(initialKey)
            } else {
                validated = try OneSayIdempotency.validate(idempotencyKeyGenerator())
            }
            usedInitialKey = true
            return validated
        }
        if isDelegated, let initialKey {
            return try OneSayIdempotency.validate(initialKey)
        }
        return try OneSayIdempotency.validate(idempotencyKeyGenerator())
    }

    private func resolveRequestKey(explicit: String?) throws -> String {
        if let explicit {
            return try OneSayIdempotency.validate(explicit)
        }
        return try OneSayIdempotency.validate(idempotencyKeyGenerator())
    }

    private func runTracked<T: Sendable>(
        _ operation: @escaping @Sendable () async throws -> T
    ) async throws -> T {
        try assertNotCleared()
        let id = UUID()
        let task = Task<T, Error> {
            try await operation()
        }
        activeCancellables[id] = { task.cancel() }
        defer {
            activeCancellables.removeValue(forKey: id)
        }
        do {
            return try await withTaskCancellationHandler {
                try await task.value
            } onCancel: {
                task.cancel()
            }
        } catch is CancellationError {
            throw OneSayError.cancelled()
        }
    }

    private func validateConnectionMaterial(
        _ material: RTCConnectionMaterial,
        httpStatus: Int?,
        requestId: String?
    ) throws -> (String, String) {
        guard material.type == "livekit.v1" else {
            throw OneSayError.responseInvalid(
                "Unsupported RTC connection material type '\(material.type)'.",
                httpStatus: httpStatus,
                requestId: requestId
            )
        }
        let trimmedURL = material.serverUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedURL.isEmpty, trimmedURL.count <= 2048,
              let components = URLComponents(string: trimmedURL),
              let scheme = components.scheme?.lowercased(),
              let host = components.host?.lowercased(),
              !host.isEmpty,
              components.user == nil, components.password == nil,
              components.query == nil, components.fragment == nil else {
            throw OneSayError.responseInvalid(
                "RTC connection material server_url is invalid.",
                httpStatus: httpStatus,
                requestId: requestId
            )
        }
        let isLoopback = host == "localhost" || host == "127.0.0.1" || host == "::1" || host == "[::1]"
        guard scheme == "wss" || (scheme == "ws" && isLoopback) else {
            throw OneSayError.responseInvalid(
                "RTC connection material server_url must use wss:// (or loopback ws://).",
                httpStatus: httpStatus,
                requestId: requestId
            )
        }

        // Deliberately NEVER inspects or rejects JWT expiry against local device wall clock:
        // the realtime server validates token expiry authoritatively.
        let token = material.accessToken.trimmingCharacters(in: .whitespacesAndNewlines)
        guard Self.isValidThreeSegmentJWT(token) else {
            throw OneSayError.responseInvalid(
                "RTC connection material access_token is not a valid 3-segment JWT.",
                httpStatus: httpStatus,
                requestId: requestId
            )
        }
        return (trimmedURL, token)
    }

    private static func validateDisplayName(_ displayName: String) throws {
        let trimmed = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, displayName.count <= 64 else {
            throw OneSayError.invalidInput("displayName must be 1 to 64 printable characters.")
        }
        for scalar in displayName.unicodeScalars where scalar.value < 0x20 || scalar.value == 0x7F {
            throw OneSayError.invalidInput("displayName must not contain control characters.")
        }
    }

    private static func isValidGuestSecret(_ value: String) -> Bool {
        let bytes = Array(value.utf8)
        guard bytes.count == guestSecretLength else {
            return false
        }
        for byte in bytes {
            let isUpper = byte >= 0x41 && byte <= 0x5A
            let isLower = byte >= 0x61 && byte <= 0x7A
            let isDigit = byte >= 0x30 && byte <= 0x39
            let isAllowedPunct = byte == 0x2D || byte == 0x5F
            if !(isUpper || isLower || isDigit || isAllowedPunct) {
                return false
            }
        }
        return true
    }

    private static func isAdmittedConnectionState(_ state: String) -> Bool {
        state == "prepared" || state == "active"
    }

    private static func isValidThreeSegmentJWT(_ token: String) -> Bool {
        guard !token.isEmpty, token.utf8.count <= 8192 else {
            return false
        }
        let segments = token.split(separator: ".", omittingEmptySubsequences: false)
        guard segments.count == 3 else {
            return false
        }
        for segment in segments {
            guard !segment.isEmpty else { return false }
            for byte in segment.utf8 {
                let isUpper = byte >= 0x41 && byte <= 0x5A
                let isLower = byte >= 0x61 && byte <= 0x7A
                let isDigit = byte >= 0x30 && byte <= 0x39
                let isUrlSafe = byte == 0x2D || byte == 0x5F
                if !(isUpper || isLower || isDigit || isUrlSafe) {
                    return false
                }
            }
        }
        return true
    }

    private func updateAdmissionConsent(from resource: VisitorContentConsentResource) {
        guard let nextConsent = OneSayVisitorConsentSnapshot.parse(
            state: resource.state,
            epoch: resource.consentEpoch
        ) else {
            return
        }
        guard let existing = lastAdmission else { return }
        var reducer = OneSayConsentReducer(initial: existing.consent)
        if reducer.apply(nextConsent) {
            lastAdmission = OneSayAdmissionSnapshot(
                roomId: existing.roomId,
                connectionId: existing.connectionId,
                participantId: existing.participantId,
                agentCallLinkId: existing.agentCallLinkId,
                connectionGeneration: existing.connectionGeneration,
                consent: reducer.current,
                capabilities: existing.capabilities,
                microphonePublicationId: existing.microphonePublicationId
            )
        }
    }

    private static func zeroize(_ buffer: inout [UInt8]) {
        for index in buffer.indices {
            buffer[index] = 0
        }
        buffer.removeAll(keepingCapacity: false)
    }
}
