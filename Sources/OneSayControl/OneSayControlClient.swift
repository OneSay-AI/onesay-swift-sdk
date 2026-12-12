import Foundation

/// Async provider supplying a short-lived user, app, or device bearer access token.
/// Must NEVER return a server-only `osp_*` API key.
public typealias OneSayTokenProvider = @Sendable () async throws -> String

/// Authentication strategy for `OneSayControlClient`.
public enum OneSayAuthConfiguration: Sendable {
    /// Anonymous mode for unauthenticated guest endpoints (`/v1/agent-calls/*`).
    case anonymous
    /// Dynamic short-lived bearer token provider validated on every call.
    case bearerTokenProvider(OneSayTokenProvider)
    /// Static short-lived bearer token validated immediately at client construction time.
    case staticBearerToken(String)
}

/// Client-side credential safety guard preventing server-only `osp_*` API secrets
/// from ever being embedded in mobile or browser apps.
public enum OneSayCredentialGuard: Sendable {
    public static func isForbiddenServerAPIKey(_ raw: String) -> Bool {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("osp_") {
            return true
        }
        return OneSaySpecMetadata.forbiddenClientCredentialPrefixes.contains { trimmed.hasPrefix($0) }
    }

    public static func validateClientBearerToken(_ raw: String) throws -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw OneSayError(
                code: .authenticationRequired,
                message: "Bearer token provider returned an empty credential.",
                type: "sdk.auth_missing",
                isRetryable: false
            )
        }
        for scalar in trimmed.unicodeScalars where scalar.value < 0x20 || scalar.value == 0x7F {
            throw OneSayError.invalidInput("Bearer token contains invalid control characters.", code: .tokenInvalid)
        }
        if isForbiddenServerAPIKey(trimmed) {
            throw OneSayError.forbiddenServerCredential()
        }
        return trimmed
    }
}

/// Typed wrapper pairing a decoded response payload with HTTP status and `X-OneSay-Request-ID`.
public struct OneSayResponse<Value: Sendable>: Sendable {
    public let value: Value
    public let statusCode: Int
    public let requestId: String?
    public let headers: [String: String]

    public init(value: Value, statusCode: Int, requestId: String?, headers: [String: String]) {
        self.value = value
        self.statusCode = statusCode
        self.requestId = requestId
        self.headers = headers
    }
}

/// Result of `POST /v1/rtc/connections`: either immediate 200/201 admission or 202 room preparation.
public enum OneSayRTCConnectionCreateResult: Sendable, Equatable {
    case admitted(RTCConnectionAdmissionResource)
    case preparing(RTCRoomPreparationAcceptedResource)
}

/// Result of `POST /v1/devices/{device_id}/agent-calls`: either 200/201 active call or 202 room preparation.
public enum OneSayDeviceAgentCallStartResult: Sendable, Equatable {
    case started(DeviceAgentCallResource)
    case preparing(RTCRoomPreparationAcceptedResource)
}

private struct EmptyJSONObject: Encodable, Sendable {}

/// Strict Swift 6 Control API client built directly on generated OpenAPI operation descriptors and models.
public final class OneSayControlClient: Sendable {
    /// Device-principal operations that MUST NEVER send the `OneSay-Registry-Digest` header
    /// (Devices bind their contract protocol via capability report and token exchange, never via header).
    public static let devicePrincipalOperationIds: Set<String> = [
        "startDeviceAgentCall",
        "getDeviceAgentCall",
        "publishDeviceCapabilities",
        "publishDeviceRPCMethods",
        "getOwnDeviceConfiguration",
        "exchangeDeviceAccessToken",
        "exchangeDeviceProvisioningCode",
        "getDeviceAgentAvatar",
    ]

    /// Public operations that admit the `OneSay-Registry-Digest` protocol declaration header
    /// (derived from the canonical protocol declaration operation table; excludes Device-principal ops).
    /// Operations outside this set return HTTP 400 `message_invalid` if `OneSay-Registry-Digest` is sent.
    public static let protocolDeclarationOperationIds: Set<String> = [
        "acceptMerchantOrder",
        "archiveAgentDefinition",
        "cancelMerchantOrder",
        "claimDevicePairingSession",
        "clearAgentDefinitionBrainSecret",
        "completeMerchantOrder",
        "createAgentDefinition",
        "createCallSummary",
        "createCatalog",
        "createConsentRequest",
        "createDelegation",
        "createDevice",
        "createDevicePairingSession",
        "createMerchantOrder",
        "createRTCConnection",
        "createVoiceWidget",
        "createVoiceWidgetCall",
        "createWebhookEndpoint",
        "decideConsentRequest",
        "deleteWebhookEndpoint",
        "disableWebhookEndpoint",
        "enableWebhookEndpoint",
        "getAgentDefinition",
        "getArtifact",
        "getCatalog",
        "getConsentRequest",
        "getDeviceConfigurationOptions",
        "getDeviceConfigurationOverrides",
        "getDeviceFlashConfiguration",
        "getEffectiveDeviceConfiguration",
        "getEnvironmentDeviceConfiguration",
        "getMerchantOrder",
        "getOrganizationDeviceConfiguration",
        "getPayOrder",
        "getProjectDeviceConfiguration",
        "getPublishedCatalog",
        "getRTCMediaKeys",
        "getVoiceWidget",
        "getVoiceWidgetPublicConfig",
        "getWebhookEndpoint",
        "grantAgentCallVisitorContentConsent",
        "grantVisitorContentConsent",
        "joinAgentCall",
        "listAgentDefinitionVersions",
        "listAgentDefinitions",
        "listArtifacts",
        "listCatalogs",
        "listInboxBindings",
        "listMerchantOrders",
        "listMyDevices",
        "listVoiceWidgetUsageEvents",
        "listVoiceWidgets",
        "listWebhookEndpoints",
        "lookupDevicePairingSession",
        "markMerchantOrderReady",
        "openPayOrder",
        "pollDevicePairingSession",
        "publishCatalog",
        "publishVoiceWidget",
        "quoteMerchantOrder",
        "registerAgentCallApplication",
        "replaceCatalogDraft",
        "replaceDeviceConfigurationOverrides",
        "replaceEnvironmentDeviceConfiguration",
        "replaceMerchantOrderLines",
        "replaceOrganizationDeviceConfiguration",
        "replaceProjectDeviceConfiguration",
        "requestMerchantOrderPayment",
        "retainCallContent",
        "revokeAgentCallApplication",
        "revokeVoiceWidget",
        "rotateInboxCredentials",
        "rotateWebhookEndpointSecret",
        "sayAgentExecution",
        "setAgentDefinitionBrainSecret",
        "setCatalogAvailability",
        "startAgentCall",
        "submitMerchantOrder",
        "updateAgentDefinition",
        "updateDevice",
        "updateVoiceWidget",
        "updateWebhookEndpoint",
        "withdrawAgentCallVisitorContentConsent",
        "withdrawCallContent",
        "withdrawVisitorContentConsent",
    ]

    private static let legacyConsentProtocolDigests: Set<String> = Set(
        OneSayContractProtocol.allCases
            .filter { $0.rawValue <= 5 }
            .map(\.registryDigest)
    )

    public let environment: OneSayEnvironment
    public let transport: any OneSayHTTPTransport
    public let defaultTimeoutSeconds: TimeInterval
    public let defaultMaxResponseBytes: Int
    public let contractProtocol: OneSayContractProtocol?
    public let registryDigest: String?
    private let auth: OneSayAuthConfiguration

    /// Creates a `OneSayControlClient`.
    /// Immediately rejects any server-only `osp_*` credential supplied via `.staticBearerToken(...)`,
    /// any insecure non-loopback `http://` custom URL, or unserved/mismatched protocol declarations.
    public init(
        environment: OneSayEnvironment = .production,
        auth: OneSayAuthConfiguration = .anonymous,
        transport: any OneSayHTTPTransport = URLSessionOneSayTransport(),
        contractProtocol: OneSayContractProtocol? = nil,
        registryDigest: String? = nil,
        defaultTimeoutSeconds: TimeInterval = OneSayResponseLimits.defaultHTTPTimeoutSeconds,
        defaultMaxResponseBytes: Int = OneSayResponseLimits.controlDefaultMaxBytes
    ) throws {
        try Self.validateEnvironmentURL(environment.baseURL)
        guard defaultTimeoutSeconds > 0, defaultTimeoutSeconds <= OneSayResponseLimits.maxHTTPTimeoutSeconds else {
            throw OneSayError.invalidInput(
                "defaultTimeoutSeconds must be > 0 and <= \(OneSayResponseLimits.maxHTTPTimeoutSeconds)."
            )
        }
        guard defaultMaxResponseBytes >= 1 else {
            throw OneSayError.invalidInput("defaultMaxResponseBytes must be >= 1.")
        }

        if case .staticBearerToken(let rawToken) = auth {
            _ = try OneSayCredentialGuard.validateClientBearerToken(rawToken)
        }

        let resolvedDigest = try Self.resolveProtocolDigest(
            contractProtocol: contractProtocol,
            registryDigest: registryDigest
        )

        self.environment = environment
        self.auth = auth
        self.transport = transport
        self.contractProtocol = contractProtocol
        self.registryDigest = resolvedDigest
        self.defaultTimeoutSeconds = defaultTimeoutSeconds
        self.defaultMaxResponseBytes = defaultMaxResponseBytes
    }

    /// Convenience initializer using a static short-lived bearer token (rejects `osp_*` at construction time).
    public convenience init(
        environment: OneSayEnvironment = .production,
        bearerToken: String,
        transport: any OneSayHTTPTransport = URLSessionOneSayTransport(),
        contractProtocol: OneSayContractProtocol? = nil,
        registryDigest: String? = nil,
        defaultTimeoutSeconds: TimeInterval = OneSayResponseLimits.defaultHTTPTimeoutSeconds
    ) throws {
        try self.init(
            environment: environment,
            auth: .staticBearerToken(bearerToken),
            transport: transport,
            contractProtocol: contractProtocol,
            registryDigest: registryDigest,
            defaultTimeoutSeconds: defaultTimeoutSeconds
        )
    }

    /// Convenience initializer using an async short-lived bearer token provider (rejects `osp_*` on every fetch).
    public convenience init(
        environment: OneSayEnvironment = .production,
        tokenProvider: @escaping OneSayTokenProvider,
        transport: any OneSayHTTPTransport = URLSessionOneSayTransport(),
        contractProtocol: OneSayContractProtocol? = nil,
        registryDigest: String? = nil,
        defaultTimeoutSeconds: TimeInterval = OneSayResponseLimits.defaultHTTPTimeoutSeconds
    ) throws {
        try self.init(
            environment: environment,
            auth: .bearerTokenProvider(tokenProvider),
            transport: transport,
            contractProtocol: contractProtocol,
            registryDigest: registryDigest,
            defaultTimeoutSeconds: defaultTimeoutSeconds
        )
    }

    // MARK: - Generic Execution Across Generated Operations

    /// Executes any generated `OneSayOperationId` with a JSON request body and decodes the JSON response.
    public func execute<RequestBody: Encodable & Sendable, ResponseBody: Decodable & Sendable>(
        operation: OneSayOperationId,
        pathParams: [String: String] = [:],
        query: [String: String] = [:],
        body: RequestBody,
        idempotencyKey: String? = nil,
        delegationId: String? = nil,
        registryDigest: String? = nil,
        maxResponseBytes: Int? = nil,
        timeoutSeconds: TimeInterval? = nil,
        responseType: ResponseBody.Type = ResponseBody.self
    ) async throws -> OneSayResponse<ResponseBody> {
        let encodedBody = try encodeJSONBody(body)
        let raw = try await executeRaw(
            operation: operation,
            pathParams: pathParams,
            query: query,
            bodyData: encodedBody,
            idempotencyKey: idempotencyKey,
            delegationId: delegationId,
            registryDigest: registryDigest,
            maxResponseBytes: maxResponseBytes,
            timeoutSeconds: timeoutSeconds
        )
        let decoded = try decodeJSONResponse(responseType, from: raw)
        return OneSayResponse(
            value: decoded,
            statusCode: raw.statusCode,
            requestId: raw.requestId,
            headers: raw.headers
        )
    }

    /// Executes any generated `OneSayOperationId` without a request body and decodes the JSON response.
    public func execute<ResponseBody: Decodable & Sendable>(
        operation: OneSayOperationId,
        pathParams: [String: String] = [:],
        query: [String: String] = [:],
        idempotencyKey: String? = nil,
        delegationId: String? = nil,
        registryDigest: String? = nil,
        maxResponseBytes: Int? = nil,
        timeoutSeconds: TimeInterval? = nil,
        responseType: ResponseBody.Type = ResponseBody.self
    ) async throws -> OneSayResponse<ResponseBody> {
        let raw = try await executeRaw(
            operation: operation,
            pathParams: pathParams,
            query: query,
            bodyData: nil,
            idempotencyKey: idempotencyKey,
            delegationId: delegationId,
            registryDigest: registryDigest,
            maxResponseBytes: maxResponseBytes,
            timeoutSeconds: timeoutSeconds
        )
        let decoded = try decodeJSONResponse(responseType, from: raw)
        return OneSayResponse(
            value: decoded,
            statusCode: raw.statusCode,
            requestId: raw.requestId,
            headers: raw.headers
        )
    }

    /// Low-level executor returning raw validated HTTP response bytes (used by 200/202 handlers and secret guards).
    public func executeRaw(
        operation: OneSayOperationId,
        pathParams: [String: String] = [:],
        query: [String: String] = [:],
        bodyData: Data? = nil,
        idempotencyKey: String? = nil,
        delegationId: String? = nil,
        registryDigest: String? = nil,
        maxResponseBytes: Int? = nil,
        timeoutSeconds: TimeInterval? = nil,
        acceptedStatusCodes: Set<Int>? = nil
    ) async throws -> OneSayHTTPResponse {
        let descriptor = operation.descriptor
        let resolvedURL = try buildURL(descriptor: descriptor, pathParams: pathParams, query: query)
        let effectiveMaxBytes = maxResponseBytes ?? defaultMaxResponseBytes
        let effectiveTimeout = timeoutSeconds ?? defaultTimeoutSeconds
        guard effectiveMaxBytes >= 1 else {
            throw OneSayError.invalidInput("maxResponseBytes must be >= 1.")
        }
        guard effectiveTimeout > 0, effectiveTimeout <= OneSayResponseLimits.maxHTTPTimeoutSeconds else {
            throw OneSayError.invalidInput(
                "timeoutSeconds must be > 0 and <= \(OneSayResponseLimits.maxHTTPTimeoutSeconds)."
            )
        }

        var headers: [String: String] = [
            "Accept": "application/json",
        ]

        // Authorization header (strictly omitted for anonymous and provisioning-code endpoints).
        switch descriptor.auth {
        case .anonymous, .provisioningCode:
            break
        case .bearer, .deviceSecret:
            let token = try await resolveBearerToken()
            headers["Authorization"] = "Bearer \(token)"
        }

        // Canonical Idempotency-Key header.
        switch descriptor.idempotency {
        case .required:
            let key = idempotencyKey ?? OneSayIdempotency.generate()
            headers[OneSaySpecMetadata.idempotencyKeyHeader] = try OneSayIdempotency.validate(key)
        case .optional, .none:
            if let key = idempotencyKey {
                headers[OneSaySpecMetadata.idempotencyKeyHeader] = try OneSayIdempotency.validate(key)
            }
        }

        // Canonical OneSay-Delegation-Id header.
        if let delegationId {
            let trimmedDelegation = delegationId.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmedDelegation.isEmpty else {
                throw OneSayError.invalidInput("\(OneSaySpecMetadata.delegationIDHeader) must not be empty.")
            }
            for scalar in trimmedDelegation.unicodeScalars where scalar.value < 0x20 || scalar.value == 0x7F {
                throw OneSayError.invalidInput("\(OneSaySpecMetadata.delegationIDHeader) contains control characters.")
            }
            headers[OneSaySpecMetadata.delegationIDHeader] = trimmedDelegation
        }

        // Canonical OneSay-Registry-Digest header:
        // 1. NEVER sent on Device-principal operations (Devices bind protocol via capability report/token).
        // 2. Sent ONLY on operations that admit protocol declaration (otherwise Control returns 400 message_invalid).
        // 3. NEVER auto-attached for unserved protocols (isServed == false, e.g. Protocol 7 pairing ops would 409).
        if Self.isDevicePrincipalOperation(descriptor) {
            if registryDigest != nil {
                throw OneSayError.invalidInput(
                    "Device-principal operation '\(descriptor.operationId.rawValue)' must not send \(OneSaySpecMetadata.registryDigestHeader)."
                )
            }
        } else {
            let admitsDeclaration = Self.admitsProtocolDeclaration(descriptor.operationId)
            if let overrideDigest = registryDigest {
                guard admitsDeclaration else {
                    throw OneSayError.invalidInput(
                        "Operation '\(descriptor.operationId.rawValue)' does not admit \(OneSaySpecMetadata.registryDigestHeader)."
                    )
                }
                headers[OneSaySpecMetadata.registryDigestHeader] = try Self.validateRegistryDigest(overrideDigest)
            } else if admitsDeclaration {
                let operationProtocolServed = descriptor.contractProtocol <= OneSaySpecMetadata.sdkContractProtocol
                    || (OneSayContractProtocol(rawValue: descriptor.contractProtocol)?.isServed == true)
                if operationProtocolServed {
                    if let configuredDigest = self.registryDigest {
                        headers[OneSaySpecMetadata.registryDigestHeader] = configuredDigest
                    } else if descriptor.contractProtocol > OneSaySpecMetadata.sdkContractProtocol,
                              let proto = OneSayContractProtocol(rawValue: descriptor.contractProtocol),
                              proto.isServed {
                        headers[OneSaySpecMetadata.registryDigestHeader] = proto.registryDigest
                    }
                }
            }
        }

        if bodyData != nil {
            headers["Content-Type"] = "application/json"
        }

        let request = OneSayHTTPRequest(
            method: descriptor.method,
            url: resolvedURL,
            headers: headers,
            body: bodyData,
            timeoutSeconds: effectiveTimeout,
            maxResponseBytes: effectiveMaxBytes
        )

        let response = try await transport.send(request)

        if response.body.count > effectiveMaxBytes {
            throw OneSayError.responseTooLarge(
                limitBytes: effectiveMaxBytes,
                httpStatus: response.statusCode,
                requestId: response.requestId
            )
        }

        let isSuccessStatus: Bool = {
            if let acceptedStatusCodes {
                return acceptedStatusCodes.contains(response.statusCode)
            }
            return (200...299).contains(response.statusCode)
        }()

        guard isSuccessStatus else {
            throw OneSayError.decode(
                data: response.body,
                httpStatus: response.statusCode,
                headerRequestId: response.requestId,
                retryAfterMs: response.retryAfterMs
            )
        }

        return response
    }

    // MARK: - Strongly-Typed RTC Operations

    /// `POST /v1/rtc/connections` — returns either immediate 200/201 admission or 202 room preparation.
    public func createRTCConnection(
        _ request: RTCConnectionCreateRequest,
        idempotencyKey: String? = nil,
        delegationId: String? = nil,
        registryDigest: String? = nil,
        timeoutSeconds: TimeInterval? = nil
    ) async throws -> OneSayResponse<OneSayRTCConnectionCreateResult> {
        let encodedBody = try encodeJSONBody(request)
        let raw = try await executeRaw(
            operation: .createRTCConnection,
            bodyData: encodedBody,
            idempotencyKey: idempotencyKey,
            delegationId: delegationId,
            registryDigest: registryDigest,
            maxResponseBytes: OneSayResponseLimits.rtcAndGuestMaxBytes,
            timeoutSeconds: timeoutSeconds,
            acceptedStatusCodes: [200, 201, 202]
        )
        if raw.statusCode == 202 {
            let prep = try decodeJSONResponse(RTCRoomPreparationAcceptedResponse.self, from: raw)
            return OneSayResponse(
                value: .preparing(prep.data),
                statusCode: raw.statusCode,
                requestId: raw.requestId,
                headers: raw.headers
            )
        }
        let admitted = try decodeJSONResponse(RTCConnectionCreateResponse.self, from: raw)
        return OneSayResponse(
            value: .admitted(admitted.data),
            statusCode: raw.statusCode,
            requestId: raw.requestId,
            headers: raw.headers
        )
    }

    /// `GET /v1/rtc/connections/{connection_id}`
    public func getRTCConnection(
        connectionId: String,
        timeoutSeconds: TimeInterval? = nil
    ) async throws -> OneSayResponse<RTCConnectionResource> {
        let response = try await execute(
            operation: .getRTCConnection,
            pathParams: ["connection_id": connectionId],
            maxResponseBytes: OneSayResponseLimits.rtcAndGuestMaxBytes,
            timeoutSeconds: timeoutSeconds,
            responseType: RTCConnectionResponse.self
        )
        guard response.value.data.connectionId == connectionId else {
            throw OneSayError(
                code: .messageInvalid,
                message: "RTC connection response targeted a different connection identifier.",
                type: "sdk.rtc_connection_mismatch",
                requestId: response.requestId,
                httpStatus: response.statusCode,
                isRetryable: false
            )
        }
        return OneSayResponse(
            value: response.value.data,
            statusCode: response.statusCode,
            requestId: response.requestId,
            headers: response.headers
        )
    }

    /// `POST /v1/rtc/connections/{connection_id}/revoke`
    public func revokeRTCConnection(
        connectionId: String,
        idempotencyKey: String? = nil,
        delegationId: String? = nil,
        timeoutSeconds: TimeInterval? = nil
    ) async throws -> OneSayResponse<RTCConnectionResource> {
        let response = try await execute(
            operation: .revokeRTCConnection,
            pathParams: ["connection_id": connectionId],
            body: EmptyJSONObject(),
            idempotencyKey: idempotencyKey,
            delegationId: delegationId,
            maxResponseBytes: OneSayResponseLimits.rtcAndGuestMaxBytes,
            timeoutSeconds: timeoutSeconds,
            responseType: RTCConnectionResponse.self
        )
        guard response.value.data.connectionId == connectionId else {
            throw OneSayError(
                code: .messageInvalid,
                message: "RTC revoke response targeted a different connection identifier.",
                type: "sdk.rtc_connection_mismatch",
                requestId: response.requestId,
                httpStatus: response.statusCode,
                isRetryable: false
            )
        }
        return OneSayResponse(
            value: response.value.data,
            statusCode: response.statusCode,
            requestId: response.requestId,
            headers: response.headers
        )
    }

    /// `GET /v1/rtc/connections/{connection_id}/media-keys`
    public func getRTCMediaKeys(
        connectionId: String,
        timeoutSeconds: TimeInterval? = nil
    ) async throws -> OneSayResponse<RTCMediaKeysResource> {
        let response = try await execute(
            operation: .getRTCMediaKeys,
            pathParams: ["connection_id": connectionId],
            maxResponseBytes: OneSayResponseLimits.rtcAndGuestMaxBytes,
            timeoutSeconds: timeoutSeconds,
            responseType: RTCMediaKeysResponse.self
        )
        return OneSayResponse(
            value: response.value.data,
            statusCode: response.statusCode,
            requestId: response.requestId,
            headers: response.headers
        )
    }

    /// `POST /v1/devices/{device_id}/agent-calls` (Device principal; NEVER sends `OneSay-Registry-Digest`).
    /// Supports both HTTP 200/201 active call admission and HTTP 202 room preparation responses.
    public func startDeviceAgentCall(
        deviceId: String,
        request: DeviceAgentCallStartRequest,
        idempotencyKey: String? = nil,
        timeoutSeconds: TimeInterval? = nil
    ) async throws -> OneSayResponse<OneSayDeviceAgentCallStartResult> {
        let encodedBody = try encodeJSONBody(request)
        let raw = try await executeRaw(
            operation: .startDeviceAgentCall,
            pathParams: ["device_id": deviceId],
            bodyData: encodedBody,
            idempotencyKey: idempotencyKey,
            maxResponseBytes: OneSayResponseLimits.rtcAndGuestMaxBytes,
            timeoutSeconds: timeoutSeconds,
            acceptedStatusCodes: [200, 201, 202]
        )
        if raw.statusCode == 202 {
            let prep = try decodeJSONResponse(RTCRoomPreparationAcceptedResponse.self, from: raw)
            return OneSayResponse(
                value: .preparing(prep.data),
                statusCode: raw.statusCode,
                requestId: raw.requestId,
                headers: raw.headers
            )
        }
        let started = try decodeJSONResponse(DeviceAgentCallResponse.self, from: raw)
        return OneSayResponse(
            value: .started(started.data),
            statusCode: raw.statusCode,
            requestId: raw.requestId,
            headers: raw.headers
        )
    }

    /// `GET /v1/devices/{device_id}/agent-calls` (Device principal; NEVER sends `OneSay-Registry-Digest`).
    public func getDeviceAgentCall(
        deviceId: String,
        timeoutSeconds: TimeInterval? = nil
    ) async throws -> OneSayResponse<[DeviceAgentCallState]> {
        let response = try await execute(
            operation: .getDeviceAgentCall,
            pathParams: ["device_id": deviceId],
            maxResponseBytes: OneSayResponseLimits.rtcAndGuestMaxBytes,
            timeoutSeconds: timeoutSeconds,
            responseType: DeviceAgentCallListResponse.self
        )
        return OneSayResponse(
            value: response.value.data,
            statusCode: response.statusCode,
            requestId: response.requestId,
            headers: response.headers
        )
    }

    // MARK: - Strongly-Typed Guest Agent Call & Visitor Consent Operations

    /// `POST /v1/agent-calls/join` (anonymous; zero `Authorization` header).
    public func joinAgentCall(
        _ request: AgentCallJoinRequest,
        idempotencyKey: String? = nil,
        protocolDigest: String? = nil,
        timeoutSeconds: TimeInterval? = nil
    ) async throws -> OneSayResponse<AgentCallJoinResource> {
        let effectiveDigest: String?
        if request.visitorContentConsent != nil {
            if let digest = protocolDigest {
                let valid = try Self.validateRegistryDigest(digest)
                if Self.legacyConsentProtocolDigests.contains(valid) {
                    throw OneSayError.invalidInput(
                        "Visitor content consent requires contract protocol 6 or newer."
                    )
                }
                effectiveDigest = valid
            } else {
                effectiveDigest = OneSayContractProtocol.v6.registryDigest
            }
        } else {
            effectiveDigest = protocolDigest
        }

        let response = try await execute(
            operation: .joinAgentCall,
            body: request,
            idempotencyKey: idempotencyKey,
            registryDigest: effectiveDigest,
            maxResponseBytes: OneSayResponseLimits.rtcAndGuestMaxBytes,
            timeoutSeconds: timeoutSeconds,
            responseType: AgentCallJoinResponse.self
        )
        return OneSayResponse(
            value: response.value.data,
            statusCode: response.statusCode,
            requestId: response.requestId,
            headers: response.headers
        )
    }

    /// `POST /v1/agent-calls/visitor-consent/grant` (anonymous; zero `Authorization` header).
    public func grantVisitorContentConsent(
        _ request: VisitorConsentRequest,
        idempotencyKey: String? = nil,
        protocolDigest: String? = nil,
        timeoutSeconds: TimeInterval? = nil
    ) async throws -> OneSayResponse<VisitorContentConsentResource> {
        let effectiveDigest = try resolveVisitorConsentProtocolDigest(protocolDigest)
        let response = try await execute(
            operation: .grantVisitorContentConsent,
            body: request,
            idempotencyKey: idempotencyKey,
            registryDigest: effectiveDigest,
            maxResponseBytes: OneSayResponseLimits.rtcAndGuestMaxBytes,
            timeoutSeconds: timeoutSeconds,
            responseType: VisitorConsentResponse.self
        )
        return OneSayResponse(
            value: response.value.data,
            statusCode: response.statusCode,
            requestId: response.requestId,
            headers: response.headers
        )
    }

    /// `POST /v1/agent-calls/visitor-consent/withdraw` (anonymous; uses `VisitorConsentWithdrawRequest` with zero `notice_version`).
    public func withdrawVisitorContentConsent(
        _ request: VisitorConsentWithdrawRequest,
        idempotencyKey: String? = nil,
        protocolDigest: String? = nil,
        timeoutSeconds: TimeInterval? = nil
    ) async throws -> OneSayResponse<VisitorContentConsentResource> {
        let effectiveDigest = try resolveVisitorConsentProtocolDigest(protocolDigest)
        let response = try await execute(
            operation: .withdrawVisitorContentConsent,
            body: request,
            idempotencyKey: idempotencyKey,
            registryDigest: effectiveDigest,
            maxResponseBytes: OneSayResponseLimits.rtcAndGuestMaxBytes,
            timeoutSeconds: timeoutSeconds,
            responseType: VisitorConsentResponse.self
        )
        return OneSayResponse(
            value: response.value.data,
            statusCode: response.statusCode,
            requestId: response.requestId,
            headers: response.headers
        )
    }

    // MARK: - Strongly-Typed Hardware Companion Pairing (RFC 8628)

    /// Parses and validates a hardware companion QR pairing URL.
    public func parsePairingQRCode(
        _ rawURL: String,
        allowedHosts: Set<String>? = nil
    ) throws -> ParsedPairingQRCode {
        try OneSayHardwarePairing.parsePairingQRCode(rawURL, allowedHosts: allowedHosts)
    }

    /// Normalizes a 6-character Crockford Base32 hardware pairing code.
    public func normalizePairingUserCode(_ rawCode: String) throws -> String {
        try OneSayHardwarePairing.normalizePairingUserCode(rawCode)
    }

    /// `GET /v1/device-pairings/lookup?user_code=...` (verifies zero secret fields in wire payload).
    public func lookupDevicePairing(
        userCode: String,
        timeoutSeconds: TimeInterval? = nil
    ) async throws -> OneSayResponse<DevicePairingLookupResource> {
        let normalized = try OneSayHardwarePairing.normalizePairingUserCode(userCode)
        let raw = try await executeRaw(
            operation: .lookupDevicePairingSession,
            query: ["user_code": normalized],
            timeoutSeconds: timeoutSeconds
        )
        try OneSayHardwarePairing.assertNoForbiddenSecretFields(in: raw.body)
        let envelope = try decodeJSONResponse(DevicePairingLookupResponse.self, from: raw)
        return OneSayResponse(
            value: envelope.data,
            statusCode: raw.statusCode,
            requestId: raw.requestId,
            headers: raw.headers
        )
    }

    /// `POST /v1/device-pairings/claim` (normalizes `user_code`, verifies zero secret fields in wire payload).
    public func claimDevicePairing(
        _ request: DevicePairingConfirmRequest,
        idempotencyKey: String? = nil,
        timeoutSeconds: TimeInterval? = nil
    ) async throws -> OneSayResponse<DevicePairingClaimResource> {
        let normalizedCode = try OneSayHardwarePairing.normalizePairingUserCode(request.userCode)
        let normalizedRequest = DevicePairingConfirmRequest(
            userCode: normalizedCode,
            workspaceMode: request.workspaceMode,
            projectId: request.projectId,
            environmentId: request.environmentId,
            deviceName: request.deviceName,
            transferConfirmed: request.transferConfirmed,
            copyConfiguration: request.copyConfiguration
        )
        let encodedBody = try encodeJSONBody(normalizedRequest)
        let raw = try await executeRaw(
            operation: .claimDevicePairingSession,
            bodyData: encodedBody,
            idempotencyKey: idempotencyKey,
            timeoutSeconds: timeoutSeconds
        )
        try OneSayHardwarePairing.assertNoForbiddenSecretFields(in: raw.body)
        let envelope = try decodeJSONResponse(DevicePairingConfirmResponse.self, from: raw)
        return OneSayResponse(
            value: envelope.data,
            statusCode: raw.statusCode,
            requestId: raw.requestId,
            headers: raw.headers
        )
    }

    /// `GET /v1/me/devices` (verifies zero secret fields in wire payload).
    public func listMyDevices(
        includeRevoked: Bool = false,
        timeoutSeconds: TimeInterval? = nil
    ) async throws -> OneSayResponse<[MyDeviceSummary]> {
        let query: [String: String] = includeRevoked ? ["include_revoked": "true"] : [:]
        let raw = try await executeRaw(
            operation: .listMyDevices,
            query: query,
            timeoutSeconds: timeoutSeconds
        )
        try OneSayHardwarePairing.assertNoForbiddenSecretFields(in: raw.body)
        let envelope = try decodeJSONResponse(MyDeviceListResponse.self, from: raw)
        return OneSayResponse(
            value: envelope.data,
            statusCode: raw.statusCode,
            requestId: raw.requestId,
            headers: raw.headers
        )
    }

    // MARK: - Internal Helpers

    private static func isDevicePrincipalOperation(_ descriptor: OneSayOperationDescriptor) -> Bool {
        if devicePrincipalOperationIds.contains(descriptor.operationId.rawValue) {
            return true
        }
        return descriptor.auth == .deviceSecret || descriptor.auth == .provisioningCode
    }

    private static func admitsProtocolDeclaration(_ operationId: OneSayOperationId) -> Bool {
        protocolDeclarationOperationIds.contains(operationId.rawValue)
    }

    private func resolveBearerToken() async throws -> String {
        switch auth {
        case .anonymous:
            throw OneSayError(
                code: .authenticationRequired,
                message: "This operation requires a short-lived bearer token; client was initialized in anonymous mode.",
                type: "sdk.auth_required",
                isRetryable: false
            )
        case .staticBearerToken(let token):
            return try OneSayCredentialGuard.validateClientBearerToken(token)
        case .bearerTokenProvider(let provider):
            let rawToken = try await provider()
            return try OneSayCredentialGuard.validateClientBearerToken(rawToken)
        }
    }

    private func resolveVisitorConsentProtocolDigest(_ explicitDigest: String?) throws -> String {
        if let explicitDigest {
            let valid = try Self.validateRegistryDigest(explicitDigest)
            if Self.legacyConsentProtocolDigests.contains(valid) {
                throw OneSayError.invalidInput(
                    "Visitor content consent requires contract protocol 6 or newer."
                )
            }
            return valid
        }
        return OneSayContractProtocol.v6.registryDigest
    }

    private func buildURL(
        descriptor: OneSayOperationDescriptor,
        pathParams: [String: String],
        query: [String: String]
    ) throws -> URL {
        var resolvedPath = descriptor.path
        for name in descriptor.pathParams {
            guard let rawValue = pathParams[name], !rawValue.isEmpty else {
                throw OneSayError.invalidInput("Missing required path parameter '\(name)' for \(descriptor.operationId.rawValue).")
            }
            guard let encoded = rawValue.addingPercentEncoding(withAllowedCharacters: Self.rfc3986Unreserved) else {
                throw OneSayError.invalidInput("Unable to percent-encode path parameter '\(name)'.")
            }
            resolvedPath = resolvedPath.replacingOccurrences(of: "{\(name)}", with: encoded)
        }
        guard !resolvedPath.contains("{") else {
            throw OneSayError.invalidInput("Unresolved path template parameter in '\(resolvedPath)'.")
        }

        let base = environment.resolveURL(path: resolvedPath)
        guard var components = URLComponents(url: base, resolvingAgainstBaseURL: false) else {
            throw OneSayError.invalidInput("Unable to construct URL for operation \(descriptor.operationId.rawValue).")
        }
        if !query.isEmpty {
            components.queryItems = query.keys.sorted().map { key in
                URLQueryItem(name: key, value: query[key])
            }
        }
        guard let finalURL = components.url else {
            throw OneSayError.invalidInput("Invalid query parameters for operation \(descriptor.operationId.rawValue).")
        }
        return finalURL
    }

    private func encodeJSONBody<T: Encodable>(_ body: T) throws -> Data {
        do {
            return try JSONEncoder().encode(body)
        } catch {
            throw OneSayError.invalidInput("Unable to encode request body as JSON: \(error.localizedDescription)")
        }
    }

    private func decodeJSONResponse<T: Decodable>(
        _ type: T.Type,
        from response: OneSayHTTPResponse
    ) throws -> T {
        do {
            return try JSONDecoder().decode(type, from: response.body)
        } catch {
            throw OneSayError.responseInvalid(
                "OneSay API response failed schema decoding: \(error.localizedDescription)",
                httpStatus: response.statusCode,
                requestId: response.requestId
            )
        }
    }

    private static let rfc3986Unreserved = CharacterSet(
        charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~"
    )

    private static func validateEnvironmentURL(_ url: URL) throws {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let scheme = components.scheme?.lowercased(),
              let host = components.host?.lowercased(),
              !host.isEmpty else {
            throw OneSayError.invalidInput("OneSay environment base URL is invalid.")
        }
        guard components.user == nil, components.password == nil,
              components.query == nil, components.fragment == nil else {
            throw OneSayError.invalidInput(
                "OneSay environment base URL must not contain credentials, query parameters, or fragments."
            )
        }
        let isLoopback = host == "localhost" || host == "127.0.0.1" || host == "::1" || host == "[::1]"
        guard scheme == "https" || (scheme == "http" && isLoopback) else {
            throw OneSayError.invalidInput(
                "OneSay environment base URL must use HTTPS (or loopback HTTP for local development)."
            )
        }
    }

    private static func validateRegistryDigest(_ raw: String) throws -> String {
        guard raw.utf8.count == 64 else {
            throw OneSayError.invalidInput("OneSay-Registry-Digest must be a 64-character lowercase hex SHA-256 digest.")
        }
        for byte in raw.utf8 {
            let isDigit = byte >= 0x30 && byte <= 0x39
            let isLowerHex = byte >= 0x61 && byte <= 0x66
            if !(isDigit || isLowerHex) {
                throw OneSayError.invalidInput("OneSay-Registry-Digest must be a 64-character lowercase hex SHA-256 digest.")
            }
        }
        return raw
    }

    private static func resolveProtocolDigest(
        contractProtocol: OneSayContractProtocol?,
        registryDigest: String?
    ) throws -> String? {
        if let contractProtocol, !contractProtocol.isServed {
            throw OneSayError.invalidInput(
                "Contract protocol v\(contractProtocol.rawValue) is not currently served; choose a served protocol."
            )
        }
        if let registryDigest {
            let valid = try validateRegistryDigest(registryDigest)
            if let matched = OneSayContractProtocol.allCases.first(where: { $0.registryDigest == valid }),
               !matched.isServed {
                throw OneSayError.invalidInput(
                    "Contract protocol v\(matched.rawValue) registry digest is not currently served."
                )
            }
            if let contractProtocol, contractProtocol.registryDigest != valid {
                throw OneSayError.invalidInput(
                    "Configured contractProtocol and registryDigest refer to different contract protocols."
                )
            }
            return valid
        }
        return contractProtocol?.registryDigest
    }
}
