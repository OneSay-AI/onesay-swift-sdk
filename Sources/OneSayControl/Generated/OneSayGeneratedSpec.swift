// Generated from OneSay canonical specs (SHA-256: 57138b3a1336bbc4923ae70efc426ac44cb43eb7efde3582257954776ff03efa). DO NOT EDIT.
import Foundation

public enum OneSaySpecMetadata: Sendable {
    public static let specSha256: String = "57138b3a1336bbc4923ae70efc426ac44cb43eb7efde3582257954776ff03efa"
    public static let currentContractProtocol: Int = 8
    public static let sdkContractProtocol: Int = 5
    public static let servedContractProtocols: [Int] = [5, 6, 7, 8]
    public static let operationCount: Int = 193
    public static let errorCodeCount: Int = 104
    public static let registryDigestHeader: String = "OneSay-Registry-Digest"
    public static let idempotencyKeyHeader: String = "Idempotency-Key"
    public static let delegationIDHeader: String = "OneSay-Delegation-Id"
    public static let requestIDHeader: String = "X-OneSay-Request-ID"
    public static let forbiddenClientCredentialPrefixes: [String] = ["osp_"]
}

public enum OneSayEnvironment: Sendable, Equatable, Hashable {
    case production
    case custom(URL)

    public static let defaultEnvironment: OneSayEnvironment = .production

    public var baseURL: URL {
        switch self {
        case .production:
            return URL(string: "https://api.onesay.com")!
        case .custom(let url):
            let trimmed = url.absoluteString.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            if trimmed.hasSuffix("/v1"), let rootURL = URL(string: String(trimmed.dropLast(3))) {
                return rootURL
            }
            return URL(string: trimmed) ?? url
        }
    }

    public var apiBaseURL: URL {
        baseURL.appendingPathComponent("v1")
    }

    public func resolveURL(path: String) -> URL {
        let cleanPath = path.hasPrefix("/") ? path : "/" + path
        let root = baseURL.absoluteString.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        return URL(string: root + cleanPath) ?? baseURL
    }
}

public enum OneSayContractProtocol: Int, Codable, Sendable, CaseIterable, Equatable, Hashable {
    case v1 = 1
    case v2 = 2
    case v3 = 3
    case v4 = 4
    case v5 = 5
    case v6 = 6
    case v7 = 7
    case v8 = 8

    public static let current: OneSayContractProtocol = .v8
    public static let sdkDefault: OneSayContractProtocol = .v5

    public var registryDigest: String {
        switch self {
        case .v1: return "9b51fe333df7b3136d2eb20bc0725b810663a40bf66dc62ae234d1f593d850bf"
        case .v2: return "c372c6fc5dab8ed24436d6fcb6585f4d12ff4dd9ba5a94e9e7f466847194c959"
        case .v3: return "c9b916e050fc3a91e086ee2b8ea6dc49d5ca6fe5dc70eb66422df07750f17cbe"
        case .v4: return "7b6208391d017afd946df1f141590365c6c8f66d178eefdda04bf5f0ea257f72"
        case .v5: return "b442540b23c2af9877d21bd0a993e9be041fc7970c6f92ea9703a0402a15fbd7"
        case .v6: return "a4c96fea09f5a2f0b9dd7587208f2d85a7c51db65a6b53a283a3960d8460c24b"
        case .v7: return "24a36dbdc049996010ac0bfe5a209967d9f23dc7f7915a7f979363eb9f1fedd5"
        case .v8: return "4f49b0e27f0fd7c3e158ea8b64a6b3225de862aed4745483342ffbc789b60227"
        }
    }

    public var isServed: Bool {
        switch self {
        case .v1: return false
        case .v2: return false
        case .v3: return false
        case .v4: return false
        case .v5: return true
        case .v6: return true
        case .v7: return true
        case .v8: return true
        }
    }
}

public enum OneSayErrorCode: String, Codable, Sendable, CaseIterable, Equatable, Hashable {
    case agentBusy = "agent_busy"
    case agentControlTimeout = "agent_control_timeout"
    case agentControlUnsupported = "agent_control_unsupported"
    case agentExecutionNotActive = "agent_execution_not_active"
    case agentOutputDisabled = "agent_output_disabled"
    case agentProfileBindingRequiresRepublish = "agent_profile_binding_requires_republish"
    case agentProfileInvalid = "agent_profile_invalid"
    case agentProfileVersionStale = "agent_profile_version_stale"
    case agentVerbatimSpeechUnsupported = "agent_verbatim_speech_unsupported"
    case appSessionClosed = "app_session_closed"
    case appSessionExpired = "app_session_expired"
    case appSessionRevoked = "app_session_revoked"
    case applicationIncompatible = "application_incompatible"
    case applicationRequirementsMissing = "application_requirements_missing"
    case artifactNotFound = "artifact_not_found"
    case artifactUnavailable = "artifact_unavailable"
    case audioFormatUnsupported = "audio_format_unsupported"
    case authenticationRequired = "authentication_required"
    case authorityRevisionExhausted = "authority_revision_exhausted"
    case billingProductUnavailable = "billing_product_unavailable"
    case billingProviderUnavailable = "billing_provider_unavailable"
    case billingRefundExceedsRemaining = "billing_refund_exceeds_remaining"
    case boardNotEnabled = "board_not_enabled"
    case budgetExceeded = "budget_exceeded"
    case capabilityAuthorityUnavailable = "capability_authority_unavailable"
    case capabilityEvidenceInvalid = "capability_evidence_invalid"
    case capabilityNotEnabled = "capability_not_enabled"
    case capabilityRegistryMismatch = "capability_registry_mismatch"
    case capabilityRevisionConflict = "capability_revision_conflict"
    case capacityBusy = "capacity_busy"
    case catalogDraftStale = "catalog_draft_stale"
    case clientAudioCaptureFailed = "client_audio_capture_failed"
    case clientBufferOverflow = "client_buffer_overflow"
    case clientDeviceNotFound = "client_device_not_found"
    case clientNetworkUnavailable = "client_network_unavailable"
    case clientNoMemory = "client_no_memory"
    case clientPermissionDenied = "client_permission_denied"
    case consentDenied = "consent_denied"
    case consentRequestMismatch = "consent_request_mismatch"
    case consentRequired = "consent_required"
    case contentBlocked = "content_blocked"
    case credentialExpired = "credential_expired"
    case credentialRevoked = "credential_revoked"
    case delegationExpired = "delegation_expired"
    case delegationRequired = "delegation_required"
    case delegationRevoked = "delegation_revoked"
    case delegationScopeExceeded = "delegation_scope_exceeded"
    case deviceAlreadyClaimed = "device_already_claimed"
    case deviceCapabilityReportMissing = "device_capability_report_missing"
    case deviceCapabilityReportStale = "device_capability_report_stale"
    case deviceCapabilityUnavailable = "device_capability_unavailable"
    case deviceConfigurationInvalid = "device_configuration_invalid"
    case deviceConfigurationVersionStale = "device_configuration_version_stale"
    case deviceRevoked = "device_revoked"
    case frameInvalid = "frame_invalid"
    case frameTooLarge = "frame_too_large"
    case grantMissing = "grant_missing"
    case heartbeatTimeout = "heartbeat_timeout"
    case idempotencyConflict = "idempotency_conflict"
    case messageIdConflict = "message_id_conflict"
    case messageInvalid = "message_invalid"
    case noSpeech = "no_speech"
    case oauthClientNotAllowed = "oauth_client_not_allowed"
    case oauthResourceInvalid = "oauth_resource_invalid"
    case orderQuoteStale = "order_quote_stale"
    case orderRevisionStale = "order_revision_stale"
    case pairingCodeInvalid = "pairing_code_invalid"
    case pairingSessionExpired = "pairing_session_expired"
    case participantLimitReached = "participant_limit_reached"
    case principalSuspended = "principal_suspended"
    case projectEnvironmentMismatch = "project_environment_mismatch"
    case protocolSequenceConflict = "protocol_sequence_conflict"
    case protocolVersionUnsupported = "protocol_version_unsupported"
    case providerAuthenticationFailed = "provider_authentication_failed"
    case providerInvalidResponse = "provider_invalid_response"
    case providerRateLimited = "provider_rate_limited"
    case providerTimeout = "provider_timeout"
    case providerUnavailable = "provider_unavailable"
    case quotaExceeded = "quota_exceeded"
    case rateLimited = "rate_limited"
    case reservationFailed = "reservation_failed"
    case resourceBusy = "resource_busy"
    case resourceNotFound = "resource_not_found"
    case resourceOwnerMismatch = "resource_owner_mismatch"
    case resourceStateInvalid = "resource_state_invalid"
    case resumeStateExpired = "resume_state_expired"
    case roomClosed = "room_closed"
    case sequenceGap = "sequence_gap"
    case serviceUnavailable = "service_unavailable"
    case signalNotFound = "signal_not_found"
    case sourceNotFound = "source_not_found"
    case taskCancelled = "task_cancelled"
    case taskInputInvalid = "task_input_invalid"
    case taskNotFound = "task_not_found"
    case taskProfileInputUnsupported = "task_profile_input_unsupported"
    case taskTimeout = "task_timeout"
    case ticketConsumed = "ticket_consumed"
    case ticketExpired = "ticket_expired"
    case ticketInvalid = "ticket_invalid"
    case tokenAudienceInvalid = "token_audience_invalid"
    case tokenExpired = "token_expired"
    case tokenInvalid = "token_invalid"
    case usagePipelineUnavailable = "usage_pipeline_unavailable"
    case visitorBusy = "visitor_busy"

    /// Canonical HTTP status code (0 for client-local non-HTTP errors).
    public var httpStatus: Int {
        switch self {
        case .agentBusy: return 409
        case .agentControlTimeout: return 504
        case .agentControlUnsupported: return 409
        case .agentExecutionNotActive: return 409
        case .agentOutputDisabled: return 409
        case .agentProfileBindingRequiresRepublish: return 409
        case .agentProfileInvalid: return 422
        case .agentProfileVersionStale: return 409
        case .agentVerbatimSpeechUnsupported: return 409
        case .appSessionClosed: return 409
        case .appSessionExpired: return 410
        case .appSessionRevoked: return 403
        case .applicationIncompatible: return 409
        case .applicationRequirementsMissing: return 409
        case .artifactNotFound: return 404
        case .artifactUnavailable: return 409
        case .audioFormatUnsupported: return 415
        case .authenticationRequired: return 401
        case .authorityRevisionExhausted: return 409
        case .billingProductUnavailable: return 404
        case .billingProviderUnavailable: return 503
        case .billingRefundExceedsRemaining: return 409
        case .boardNotEnabled: return 403
        case .budgetExceeded: return 429
        case .capabilityAuthorityUnavailable: return 503
        case .capabilityEvidenceInvalid: return 409
        case .capabilityNotEnabled: return 403
        case .capabilityRegistryMismatch: return 409
        case .capabilityRevisionConflict: return 409
        case .capacityBusy: return 429
        case .catalogDraftStale: return 409
        case .clientAudioCaptureFailed: return 0
        case .clientBufferOverflow: return 0
        case .clientDeviceNotFound: return 0
        case .clientNetworkUnavailable: return 0
        case .clientNoMemory: return 0
        case .clientPermissionDenied: return 0
        case .consentDenied: return 403
        case .consentRequestMismatch: return 409
        case .consentRequired: return 409
        case .contentBlocked: return 422
        case .credentialExpired: return 401
        case .credentialRevoked: return 401
        case .delegationExpired: return 410
        case .delegationRequired: return 403
        case .delegationRevoked: return 403
        case .delegationScopeExceeded: return 403
        case .deviceAlreadyClaimed: return 409
        case .deviceCapabilityReportMissing: return 409
        case .deviceCapabilityReportStale: return 409
        case .deviceCapabilityUnavailable: return 409
        case .deviceConfigurationInvalid: return 422
        case .deviceConfigurationVersionStale: return 409
        case .deviceRevoked: return 403
        case .frameInvalid: return 400
        case .frameTooLarge: return 413
        case .grantMissing: return 403
        case .heartbeatTimeout: return 408
        case .idempotencyConflict: return 409
        case .messageIdConflict: return 409
        case .messageInvalid: return 400
        case .noSpeech: return 422
        case .oauthClientNotAllowed: return 403
        case .oauthResourceInvalid: return 401
        case .orderQuoteStale: return 409
        case .orderRevisionStale: return 409
        case .pairingCodeInvalid: return 400
        case .pairingSessionExpired: return 410
        case .participantLimitReached: return 409
        case .principalSuspended: return 403
        case .projectEnvironmentMismatch: return 403
        case .protocolSequenceConflict: return 409
        case .protocolVersionUnsupported: return 400
        case .providerAuthenticationFailed: return 502
        case .providerInvalidResponse: return 502
        case .providerRateLimited: return 503
        case .providerTimeout: return 504
        case .providerUnavailable: return 503
        case .quotaExceeded: return 429
        case .rateLimited: return 429
        case .reservationFailed: return 409
        case .resourceBusy: return 0
        case .resourceNotFound: return 404
        case .resourceOwnerMismatch: return 403
        case .resourceStateInvalid: return 409
        case .resumeStateExpired: return 410
        case .roomClosed: return 409
        case .sequenceGap: return 409
        case .serviceUnavailable: return 503
        case .signalNotFound: return 404
        case .sourceNotFound: return 404
        case .taskCancelled: return 409
        case .taskInputInvalid: return 422
        case .taskNotFound: return 404
        case .taskProfileInputUnsupported: return 422
        case .taskTimeout: return 504
        case .ticketConsumed: return 409
        case .ticketExpired: return 401
        case .ticketInvalid: return 401
        case .tokenAudienceInvalid: return 401
        case .tokenExpired: return 401
        case .tokenInvalid: return 401
        case .usagePipelineUnavailable: return 503
        case .visitorBusy: return 429
        }
    }

    public var isRetryable: Bool {
        switch self {
        case .agentBusy: return true
        case .agentControlTimeout: return true
        case .agentControlUnsupported: return false
        case .agentExecutionNotActive: return false
        case .agentOutputDisabled: return false
        case .agentProfileBindingRequiresRepublish: return false
        case .agentProfileInvalid: return false
        case .agentProfileVersionStale: return false
        case .agentVerbatimSpeechUnsupported: return false
        case .appSessionClosed: return false
        case .appSessionExpired: return false
        case .appSessionRevoked: return false
        case .applicationIncompatible: return false
        case .applicationRequirementsMissing: return false
        case .artifactNotFound: return false
        case .artifactUnavailable: return false
        case .audioFormatUnsupported: return false
        case .authenticationRequired: return false
        case .authorityRevisionExhausted: return false
        case .billingProductUnavailable: return false
        case .billingProviderUnavailable: return true
        case .billingRefundExceedsRemaining: return false
        case .boardNotEnabled: return false
        case .budgetExceeded: return false
        case .capabilityAuthorityUnavailable: return true
        case .capabilityEvidenceInvalid: return false
        case .capabilityNotEnabled: return false
        case .capabilityRegistryMismatch: return false
        case .capabilityRevisionConflict: return false
        case .capacityBusy: return true
        case .catalogDraftStale: return false
        case .clientAudioCaptureFailed: return true
        case .clientBufferOverflow: return false
        case .clientDeviceNotFound: return false
        case .clientNetworkUnavailable: return true
        case .clientNoMemory: return false
        case .clientPermissionDenied: return false
        case .consentDenied: return false
        case .consentRequestMismatch: return false
        case .consentRequired: return false
        case .contentBlocked: return false
        case .credentialExpired: return false
        case .credentialRevoked: return false
        case .delegationExpired: return false
        case .delegationRequired: return false
        case .delegationRevoked: return false
        case .delegationScopeExceeded: return false
        case .deviceAlreadyClaimed: return false
        case .deviceCapabilityReportMissing: return false
        case .deviceCapabilityReportStale: return false
        case .deviceCapabilityUnavailable: return false
        case .deviceConfigurationInvalid: return false
        case .deviceConfigurationVersionStale: return false
        case .deviceRevoked: return false
        case .frameInvalid: return false
        case .frameTooLarge: return false
        case .grantMissing: return false
        case .heartbeatTimeout: return true
        case .idempotencyConflict: return false
        case .messageIdConflict: return false
        case .messageInvalid: return false
        case .noSpeech: return false
        case .oauthClientNotAllowed: return false
        case .oauthResourceInvalid: return false
        case .orderQuoteStale: return false
        case .orderRevisionStale: return false
        case .pairingCodeInvalid: return false
        case .pairingSessionExpired: return false
        case .participantLimitReached: return false
        case .principalSuspended: return false
        case .projectEnvironmentMismatch: return false
        case .protocolSequenceConflict: return false
        case .protocolVersionUnsupported: return false
        case .providerAuthenticationFailed: return false
        case .providerInvalidResponse: return true
        case .providerRateLimited: return true
        case .providerTimeout: return true
        case .providerUnavailable: return true
        case .quotaExceeded: return false
        case .rateLimited: return true
        case .reservationFailed: return true
        case .resourceBusy: return true
        case .resourceNotFound: return false
        case .resourceOwnerMismatch: return false
        case .resourceStateInvalid: return false
        case .resumeStateExpired: return false
        case .roomClosed: return false
        case .sequenceGap: return true
        case .serviceUnavailable: return true
        case .signalNotFound: return false
        case .sourceNotFound: return false
        case .taskCancelled: return false
        case .taskInputInvalid: return false
        case .taskNotFound: return false
        case .taskProfileInputUnsupported: return false
        case .taskTimeout: return true
        case .ticketConsumed: return false
        case .ticketExpired: return false
        case .ticketInvalid: return false
        case .tokenAudienceInvalid: return false
        case .tokenExpired: return false
        case .tokenInvalid: return false
        case .usagePipelineUnavailable: return true
        case .visitorBusy: return false
        }
    }

    public var category: String {
        switch self {
        case .agentBusy: return "resource"
        case .agentControlTimeout: return "task_provider"
        case .agentControlUnsupported: return "resource"
        case .agentExecutionNotActive: return "resource"
        case .agentOutputDisabled: return "resource"
        case .agentProfileBindingRequiresRepublish: return "resource"
        case .agentProfileInvalid: return "validation"
        case .agentProfileVersionStale: return "resource"
        case .agentVerbatimSpeechUnsupported: return "resource"
        case .appSessionClosed: return "resource"
        case .appSessionExpired: return "resource"
        case .appSessionRevoked: return "authorization"
        case .applicationIncompatible: return "resource"
        case .applicationRequirementsMissing: return "resource"
        case .artifactNotFound: return "resource"
        case .artifactUnavailable: return "resource"
        case .audioFormatUnsupported: return "protocol"
        case .authenticationRequired: return "authentication"
        case .authorityRevisionExhausted: return "resource"
        case .billingProductUnavailable: return "resource"
        case .billingProviderUnavailable: return "task_provider"
        case .billingRefundExceedsRemaining: return "resource"
        case .boardNotEnabled: return "authorization"
        case .budgetExceeded: return "quota_rate"
        case .capabilityAuthorityUnavailable: return "resource"
        case .capabilityEvidenceInvalid: return "resource"
        case .capabilityNotEnabled: return "resource"
        case .capabilityRegistryMismatch: return "protocol"
        case .capabilityRevisionConflict: return "resource"
        case .capacityBusy: return "quota_rate"
        case .catalogDraftStale: return "resource"
        case .clientAudioCaptureFailed: return "client_esp32"
        case .clientBufferOverflow: return "client_esp32"
        case .clientDeviceNotFound: return "client_esp32"
        case .clientNetworkUnavailable: return "client_esp32"
        case .clientNoMemory: return "client_esp32"
        case .clientPermissionDenied: return "client_esp32"
        case .consentDenied: return "agent"
        case .consentRequestMismatch: return "agent"
        case .consentRequired: return "agent"
        case .contentBlocked: return "task_provider"
        case .credentialExpired: return "authentication"
        case .credentialRevoked: return "authentication"
        case .delegationExpired: return "agent"
        case .delegationRequired: return "agent"
        case .delegationRevoked: return "agent"
        case .delegationScopeExceeded: return "agent"
        case .deviceAlreadyClaimed: return "resource"
        case .deviceCapabilityReportMissing: return "resource"
        case .deviceCapabilityReportStale: return "resource"
        case .deviceCapabilityUnavailable: return "resource"
        case .deviceConfigurationInvalid: return "validation"
        case .deviceConfigurationVersionStale: return "resource"
        case .deviceRevoked: return "authorization"
        case .frameInvalid: return "protocol"
        case .frameTooLarge: return "protocol"
        case .grantMissing: return "authorization"
        case .heartbeatTimeout: return "protocol"
        case .idempotencyConflict: return "request"
        case .messageIdConflict: return "protocol"
        case .messageInvalid: return "protocol"
        case .noSpeech: return "task_provider"
        case .oauthClientNotAllowed: return "agent"
        case .oauthResourceInvalid: return "agent"
        case .orderQuoteStale: return "resource"
        case .orderRevisionStale: return "resource"
        case .pairingCodeInvalid: return "validation"
        case .pairingSessionExpired: return "resource"
        case .participantLimitReached: return "resource"
        case .principalSuspended: return "authorization"
        case .projectEnvironmentMismatch: return "authorization"
        case .protocolSequenceConflict: return "protocol"
        case .protocolVersionUnsupported: return "protocol"
        case .providerAuthenticationFailed: return "task_provider"
        case .providerInvalidResponse: return "task_provider"
        case .providerRateLimited: return "task_provider"
        case .providerTimeout: return "task_provider"
        case .providerUnavailable: return "task_provider"
        case .quotaExceeded: return "quota_rate"
        case .rateLimited: return "quota_rate"
        case .reservationFailed: return "quota_rate"
        case .resourceBusy: return "client_esp32"
        case .resourceNotFound: return "resource"
        case .resourceOwnerMismatch: return "authorization"
        case .resourceStateInvalid: return "resource"
        case .resumeStateExpired: return "protocol"
        case .roomClosed: return "resource"
        case .sequenceGap: return "protocol"
        case .serviceUnavailable: return "resource"
        case .signalNotFound: return "resource"
        case .sourceNotFound: return "resource"
        case .taskCancelled: return "task_provider"
        case .taskInputInvalid: return "validation"
        case .taskNotFound: return "resource"
        case .taskProfileInputUnsupported: return "validation"
        case .taskTimeout: return "task_provider"
        case .ticketConsumed: return "authentication"
        case .ticketExpired: return "authentication"
        case .ticketInvalid: return "authentication"
        case .tokenAudienceInvalid: return "authentication"
        case .tokenExpired: return "authentication"
        case .tokenInvalid: return "authentication"
        case .usagePipelineUnavailable: return "quota_rate"
        case .visitorBusy: return "quota_rate"
        }
    }
}

public enum OneSayHTTPMethod: String, Codable, Sendable, Equatable, Hashable {
    case GET
    case POST
    case PUT
    case PATCH
    case DELETE
    case HEAD
    case OPTIONS
    case TRACE
}

public enum OneSayAuthMode: String, Codable, Sendable, Equatable, Hashable {
    case bearer = "bearer"
    case anonymous = "anonymous"
    case deviceSecret = "device_secret"
    case provisioningCode = "provisioning_code"
}

public enum OneSayIdempotencyMode: String, Codable, Sendable, Equatable, Hashable {
    case required = "required"
    case optional = "optional"
    case none = "none"
}

public struct OneSayOperationDescriptor: Sendable, Equatable, Hashable {
    public let operationId: OneSayOperationId
    public let method: OneSayHTTPMethod
    public let path: String
    public let contractProtocol: Int
    public let auth: OneSayAuthMode
    public let idempotency: OneSayIdempotencyMode
    public let hasRequestBody: Bool
    public let pathParams: [String]
    public let queryParams: [String]
    public let summary: String

    public init(
        operationId: OneSayOperationId,
        method: OneSayHTTPMethod,
        path: String,
        contractProtocol: Int,
        auth: OneSayAuthMode,
        idempotency: OneSayIdempotencyMode,
        hasRequestBody: Bool,
        pathParams: [String],
        queryParams: [String],
        summary: String
    ) {
        self.operationId = operationId
        self.method = method
        self.path = path
        self.contractProtocol = contractProtocol
        self.auth = auth
        self.idempotency = idempotency
        self.hasRequestBody = hasRequestBody
        self.pathParams = pathParams
        self.queryParams = queryParams
        self.summary = summary
    }
}

public enum OneSayOperationId: String, Codable, Sendable, CaseIterable, Equatable, Hashable {
    case acceptMerchantOrder = "acceptMerchantOrder"
    case acceptOrganizationInvitation = "acceptOrganizationInvitation"
    case approveAgentSandboxAction = "approveAgentSandboxAction"
    case archiveAgentDefinition = "archiveAgentDefinition"
    case archiveProject = "archiveProject"
    case authorizeIntegrationConnection = "authorizeIntegrationConnection"
    case cancelMerchantOrder = "cancelMerchantOrder"
    case cancelTask = "cancelTask"
    case claimDevicePairingSession = "claimDevicePairingSession"
    case clearAgentDefinitionBrainSecret = "clearAgentDefinitionBrainSecret"
    case closeAppSession = "closeAppSession"
    case closeRoom = "closeRoom"
    case completeMerchantOrder = "completeMerchantOrder"
    case createAgentDefinition = "createAgentDefinition"
    case createAgentExecution = "createAgentExecution"
    case createAgentSandboxSession = "createAgentSandboxSession"
    case createAppSession = "createAppSession"
    case createApplication = "createApplication"
    case createCallSummary = "createCallSummary"
    case createCatalog = "createCatalog"
    case createConsentRequest = "createConsentRequest"
    case createContextSnapshot = "createContextSnapshot"
    case createCredential = "createCredential"
    case createDelegation = "createDelegation"
    case createDevice = "createDevice"
    case createDevicePairingSession = "createDevicePairingSession"
    case createDeviceProvisioningSession = "createDeviceProvisioningSession"
    case createIntegrationConnection = "createIntegrationConnection"
    case createMerchantOrder = "createMerchantOrder"
    case createOrganization = "createOrganization"
    case createOrganizationInvitation = "createOrganizationInvitation"
    case createOrganizationMembership = "createOrganizationMembership"
    case createProject = "createProject"
    case createRTCConnection = "createRTCConnection"
    case createRealtimeConnection = "createRealtimeConnection"
    case createRoom = "createRoom"
    case createRoomInvitation = "createRoomInvitation"
    case createRoomInvitationConnection = "createRoomInvitationConnection"
    case createSource = "createSource"
    case createStandingDelegation = "createStandingDelegation"
    case createTask = "createTask"
    case createVoiceWidget = "createVoiceWidget"
    case createVoiceWidgetCall = "createVoiceWidgetCall"
    case createWebhookEndpoint = "createWebhookEndpoint"
    case decideConsentRequest = "decideConsentRequest"
    case deleteWebhookEndpoint = "deleteWebhookEndpoint"
    case disableInbox = "disableInbox"
    case disableWebhookEndpoint = "disableWebhookEndpoint"
    case enableInbox = "enableInbox"
    case enableWebhookEndpoint = "enableWebhookEndpoint"
    case endRTCPublication = "endRTCPublication"
    case evaluateApplicationCompatibility = "evaluateApplicationCompatibility"
    case exchangeDeviceAccessToken = "exchangeDeviceAccessToken"
    case exchangeDeviceProvisioningCode = "exchangeDeviceProvisioningCode"
    case getAction = "getAction"
    case getAgentDefinition = "getAgentDefinition"
    case getAgentExecution = "getAgentExecution"
    case getAgentSandboxSession = "getAgentSandboxSession"
    case getAppSession = "getAppSession"
    case getAppSessionCapabilities = "getAppSessionCapabilities"
    case getApplication = "getApplication"
    case getApplicationRequirements = "getApplicationRequirements"
    case getArtifact = "getArtifact"
    case getBillingBalance = "getBillingBalance"
    case getBillingOrder = "getBillingOrder"
    case getCapability = "getCapability"
    case getCatalog = "getCatalog"
    case getConsentRequest = "getConsentRequest"
    case getContextSnapshot = "getContextSnapshot"
    case getCredential = "getCredential"
    case getCurrentCredential = "getCurrentCredential"
    case getCurrentUser = "getCurrentUser"
    case getDelegation = "getDelegation"
    case getDeveloperLogTimeline = "getDeveloperLogTimeline"
    case getDevice = "getDevice"
    case getDeviceAgentCall = "getDeviceAgentCall"
    case getDeviceConfigurationOptions = "getDeviceConfigurationOptions"
    case getDeviceConfigurationOverrides = "getDeviceConfigurationOverrides"
    case getDeviceFlashConfiguration = "getDeviceFlashConfiguration"
    case getEffectiveDeviceConfiguration = "getEffectiveDeviceConfiguration"
    case getEnvironmentDeviceConfiguration = "getEnvironmentDeviceConfiguration"
    case getIntegrationConnection = "getIntegrationConnection"
    case getMerchantOrder = "getMerchantOrder"
    case getOrganization = "getOrganization"
    case getOrganizationDeviceConfiguration = "getOrganizationDeviceConfiguration"
    case getOwnDeviceConfiguration = "getOwnDeviceConfiguration"
    case getPayOrder = "getPayOrder"
    case getProject = "getProject"
    case getProjectDeviceConfiguration = "getProjectDeviceConfiguration"
    case getPublishedCatalog = "getPublishedCatalog"
    case getRTCConnection = "getRTCConnection"
    case getRTCConnectionPresence = "getRTCConnectionPresence"
    case getRTCMediaKeys = "getRTCMediaKeys"
    case getRealtimeCapabilities = "getRealtimeCapabilities"
    case getRoom = "getRoom"
    case getSource = "getSource"
    case getTask = "getTask"
    case getUsageSummary = "getUsageSummary"
    case getVoiceWidget = "getVoiceWidget"
    case getVoiceWidgetPublicConfig = "getVoiceWidgetPublicConfig"
    case getWebhookEndpoint = "getWebhookEndpoint"
    case grantAgentCallVisitorContentConsent = "grantAgentCallVisitorContentConsent"
    case grantVisitorContentConsent = "grantVisitorContentConsent"
    case joinAgentCall = "joinAgentCall"
    case listActions = "listActions"
    case listAgentDefinitionVersions = "listAgentDefinitionVersions"
    case listAgentDefinitions = "listAgentDefinitions"
    case listApplications = "listApplications"
    case listArtifacts = "listArtifacts"
    case listBillingDocuments = "listBillingDocuments"
    case listBillingOrders = "listBillingOrders"
    case listBillingProducts = "listBillingProducts"
    case listCapabilities = "listCapabilities"
    case listCatalogs = "listCatalogs"
    case listCredentials = "listCredentials"
    case listDelegations = "listDelegations"
    case listDeveloperLogs = "listDeveloperLogs"
    case listDevices = "listDevices"
    case listInboxBindings = "listInboxBindings"
    case listIntegrationConnections = "listIntegrationConnections"
    case listMerchantOrders = "listMerchantOrders"
    case listMyDevices = "listMyDevices"
    case listOrganizationInvitations = "listOrganizationInvitations"
    case listOrganizationMemberships = "listOrganizationMemberships"
    case listOrganizations = "listOrganizations"
    case listProjectEnvironments = "listProjectEnvironments"
    case listProjects = "listProjects"
    case listRoomParticipants = "listRoomParticipants"
    case listRoomSignals = "listRoomSignals"
    case listRooms = "listRooms"
    case listSources = "listSources"
    case listStandingDelegations = "listStandingDelegations"
    case listTasks = "listTasks"
    case listUsageEvents = "listUsageEvents"
    case listVoiceWidgetUsageEvents = "listVoiceWidgetUsageEvents"
    case listVoiceWidgets = "listVoiceWidgets"
    case listWebhookEndpoints = "listWebhookEndpoints"
    case lookupDevicePairingSession = "lookupDevicePairingSession"
    case markMerchantOrderReady = "markMerchantOrderReady"
    case openPayOrder = "openPayOrder"
    case pollDevicePairingSession = "pollDevicePairingSession"
    case publishCatalog = "publishCatalog"
    case publishDeviceCapabilities = "publishDeviceCapabilities"
    case publishDeviceRPCMethods = "publishDeviceRPCMethods"
    case publishVoiceWidget = "publishVoiceWidget"
    case quoteMerchantOrder = "quoteMerchantOrder"
    case registerAgentCallApplication = "registerAgentCallApplication"
    case replaceApplicationRequirements = "replaceApplicationRequirements"
    case replaceCatalogDraft = "replaceCatalogDraft"
    case replaceDeviceConfigurationOverrides = "replaceDeviceConfigurationOverrides"
    case replaceEnvironmentDeviceConfiguration = "replaceEnvironmentDeviceConfiguration"
    case replaceMerchantOrderLines = "replaceMerchantOrderLines"
    case replaceOrganizationDeviceConfiguration = "replaceOrganizationDeviceConfiguration"
    case replaceProjectDeviceConfiguration = "replaceProjectDeviceConfiguration"
    case requestMerchantOrderPayment = "requestMerchantOrderPayment"
    case resumeRealtimeConnection = "resumeRealtimeConnection"
    case retainCallContent = "retainCallContent"
    case revokeAgentCallApplication = "revokeAgentCallApplication"
    case revokeAppSession = "revokeAppSession"
    case revokeApplication = "revokeApplication"
    case revokeCredential = "revokeCredential"
    case revokeDelegation = "revokeDelegation"
    case revokeDevice = "revokeDevice"
    case revokeIntegrationConnection = "revokeIntegrationConnection"
    case revokeOrganizationInvitation = "revokeOrganizationInvitation"
    case revokeRTCConnection = "revokeRTCConnection"
    case revokeRoomInvitation = "revokeRoomInvitation"
    case revokeStandingDelegation = "revokeStandingDelegation"
    case revokeVoiceWidget = "revokeVoiceWidget"
    case rotateCredential = "rotateCredential"
    case rotateDeviceCredential = "rotateDeviceCredential"
    case rotateInboxCredentials = "rotateInboxCredentials"
    case rotateWebhookEndpointSecret = "rotateWebhookEndpointSecret"
    case sayAgentExecution = "sayAgentExecution"
    case setAgentDefinitionBrainSecret = "setAgentDefinitionBrainSecret"
    case setCatalogAvailability = "setCatalogAvailability"
    case startAgentCall = "startAgentCall"
    case startDeviceAgentCall = "startDeviceAgentCall"
    case stopAgentExecution = "stopAgentExecution"
    case stopAgentSandboxSession = "stopAgentSandboxSession"
    case submitMerchantOrder = "submitMerchantOrder"
    case updateAgentDefinition = "updateAgentDefinition"
    case updateApplication = "updateApplication"
    case updateCurrentUser = "updateCurrentUser"
    case updateDevice = "updateDevice"
    case updateOrganization = "updateOrganization"
    case updateProject = "updateProject"
    case updateVoiceWidget = "updateVoiceWidget"
    case updateWebhookEndpoint = "updateWebhookEndpoint"
    case upgradeOrganizationToEnterprise = "upgradeOrganizationToEnterprise"
    case withdrawAgentCallVisitorContentConsent = "withdrawAgentCallVisitorContentConsent"
    case withdrawCallContent = "withdrawCallContent"
    case withdrawVisitorContentConsent = "withdrawVisitorContentConsent"

    public var descriptor: OneSayOperationDescriptor {
        switch self {
        case .acceptMerchantOrder: return OneSayOperationDescriptor(operationId: .acceptMerchantOrder, method: .POST, path: "/v1/merchant-orders/{merchant_order_id}/accept", contractProtocol: 3, auth: .bearer, idempotency: .required, hasRequestBody: false, pathParams: ["merchant_order_id"], queryParams: [], summary: "Accept a Merchant Order")
        case .acceptOrganizationInvitation: return OneSayOperationDescriptor(operationId: .acceptOrganizationInvitation, method: .POST, path: "/v1/organization-invitations/accept", contractProtocol: 1, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: [], queryParams: [], summary: "Accept a member invitation as the signed-in user")
        case .approveAgentSandboxAction: return OneSayOperationDescriptor(operationId: .approveAgentSandboxAction, method: .POST, path: "/v1/rooms/{room_id}/agent-sandbox-sessions/{agent_sandbox_session_id}/actions", contractProtocol: 2, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: ["room_id", "agent_sandbox_session_id"], queryParams: [], summary: "Approve Agent sandbox action")
        case .archiveAgentDefinition: return OneSayOperationDescriptor(operationId: .archiveAgentDefinition, method: .POST, path: "/v1/agent-definitions/{agent_definition_id}/archive", contractProtocol: 6, auth: .bearer, idempotency: .required, hasRequestBody: false, pathParams: ["agent_definition_id"], queryParams: [], summary: "Archive an Agent Definition")
        case .archiveProject: return OneSayOperationDescriptor(operationId: .archiveProject, method: .POST, path: "/v1/projects/{project_id}/archive", contractProtocol: 1, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: ["project_id"], queryParams: [], summary: "Draft archiveProject")
        case .authorizeIntegrationConnection: return OneSayOperationDescriptor(operationId: .authorizeIntegrationConnection, method: .POST, path: "/v1/integration-connections/{integration_connection_id}/authorize", contractProtocol: 1, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: ["integration_connection_id"], queryParams: [], summary: "Complete a pending integration connection with the provider's authorization code")
        case .cancelMerchantOrder: return OneSayOperationDescriptor(operationId: .cancelMerchantOrder, method: .POST, path: "/v1/merchant-orders/{merchant_order_id}/cancel", contractProtocol: 3, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: ["merchant_order_id"], queryParams: [], summary: "Cancel a Merchant Order")
        case .cancelTask: return OneSayOperationDescriptor(operationId: .cancelTask, method: .POST, path: "/v1/tasks/{task_id}/cancel", contractProtocol: 1, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: ["task_id"], queryParams: [], summary: "Cancel one non-terminal Task")
        case .claimDevicePairingSession: return OneSayOperationDescriptor(operationId: .claimDevicePairingSession, method: .POST, path: "/v1/device-pairings/claim", contractProtocol: 7, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: [], queryParams: [], summary: "Claim a pending hardware device pairing session")
        case .clearAgentDefinitionBrainSecret: return OneSayOperationDescriptor(operationId: .clearAgentDefinitionBrainSecret, method: .DELETE, path: "/v1/agent-definitions/{agent_definition_id}/brain-secret", contractProtocol: 6, auth: .bearer, idempotency: .required, hasRequestBody: false, pathParams: ["agent_definition_id"], queryParams: [], summary: "Clear Agent Definition brain secret")
        case .closeAppSession: return OneSayOperationDescriptor(operationId: .closeAppSession, method: .POST, path: "/v1/app-sessions/{app_session_id}/close", contractProtocol: 1, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: ["app_session_id"], queryParams: [], summary: "closeAppSession")
        case .closeRoom: return OneSayOperationDescriptor(operationId: .closeRoom, method: .POST, path: "/v1/rooms/{room_id}/close", contractProtocol: 1, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: ["room_id"], queryParams: [], summary: "Close a Room and terminalize its realtime children")
        case .completeMerchantOrder: return OneSayOperationDescriptor(operationId: .completeMerchantOrder, method: .POST, path: "/v1/merchant-orders/{merchant_order_id}/complete", contractProtocol: 3, auth: .bearer, idempotency: .required, hasRequestBody: false, pathParams: ["merchant_order_id"], queryParams: [], summary: "Complete a Merchant Order")
        case .createAgentDefinition: return OneSayOperationDescriptor(operationId: .createAgentDefinition, method: .POST, path: "/v1/agent-definitions", contractProtocol: 6, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: [], queryParams: [], summary: "Create an Agent Definition")
        case .createAgentExecution: return OneSayOperationDescriptor(operationId: .createAgentExecution, method: .POST, path: "/v1/rooms/{room_id}/agent-executions", contractProtocol: 1, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: ["room_id"], queryParams: [], summary: "Create explicit Agent execution")
        case .createAgentSandboxSession: return OneSayOperationDescriptor(operationId: .createAgentSandboxSession, method: .POST, path: "/v1/rooms/{room_id}/agent-sandbox-sessions", contractProtocol: 2, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: ["room_id"], queryParams: [], summary: "Start Agent sandbox session")
        case .createAppSession: return OneSayOperationDescriptor(operationId: .createAppSession, method: .POST, path: "/v1/app-sessions", contractProtocol: 1, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: [], queryParams: [], summary: "createAppSession")
        case .createApplication: return OneSayOperationDescriptor(operationId: .createApplication, method: .POST, path: "/v1/applications", contractProtocol: 1, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: [], queryParams: [], summary: "Create a Project-owned Application")
        case .createCallSummary: return OneSayOperationDescriptor(operationId: .createCallSummary, method: .POST, path: "/v1/rooms/{room_id}/agent-executions/{agent_execution_id}/summary", contractProtocol: 2, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: ["room_id", "agent_execution_id"], queryParams: [], summary: "Create call summary")
        case .createCatalog: return OneSayOperationDescriptor(operationId: .createCatalog, method: .POST, path: "/v1/catalogs", contractProtocol: 3, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: [], queryParams: [], summary: "Create a Catalog")
        case .createConsentRequest: return OneSayOperationDescriptor(operationId: .createConsentRequest, method: .POST, path: "/v1/consent-requests", contractProtocol: 1, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: [], queryParams: [], summary: "createConsentRequest")
        case .createContextSnapshot: return OneSayOperationDescriptor(operationId: .createContextSnapshot, method: .POST, path: "/v1/context-snapshots", contractProtocol: 1, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: [], queryParams: [], summary: "Create bounded immutable private context in one Project Environment")
        case .createCredential: return OneSayOperationDescriptor(operationId: .createCredential, method: .POST, path: "/v1/credentials", contractProtocol: 1, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: [], queryParams: [], summary: "Create a Service Principal credential")
        case .createDelegation: return OneSayOperationDescriptor(operationId: .createDelegation, method: .POST, path: "/v1/delegations", contractProtocol: 1, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: [], queryParams: [], summary: "createDelegation")
        case .createDevice: return OneSayOperationDescriptor(operationId: .createDevice, method: .POST, path: "/v1/devices", contractProtocol: 1, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: [], queryParams: [], summary: "Draft createDevice")
        case .createDevicePairingSession: return OneSayOperationDescriptor(operationId: .createDevicePairingSession, method: .POST, path: "/v1/device-pairings", contractProtocol: 7, auth: .anonymous, idempotency: .required, hasRequestBody: true, pathParams: [], queryParams: [], summary: "Start a hardware device pairing session")
        case .createDeviceProvisioningSession: return OneSayOperationDescriptor(operationId: .createDeviceProvisioningSession, method: .POST, path: "/v1/devices/{device_id}/provisioning-sessions", contractProtocol: 1, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: ["device_id"], queryParams: [], summary: "Draft createDeviceProvisioningSession")
        case .createIntegrationConnection: return OneSayOperationDescriptor(operationId: .createIntegrationConnection, method: .POST, path: "/v1/integration-connections", contractProtocol: 1, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: [], queryParams: [], summary: "Start an integration connection to a provider")
        case .createMerchantOrder: return OneSayOperationDescriptor(operationId: .createMerchantOrder, method: .POST, path: "/v1/merchant-orders", contractProtocol: 3, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: [], queryParams: [], summary: "Create a Merchant Order")
        case .createOrganization: return OneSayOperationDescriptor(operationId: .createOrganization, method: .POST, path: "/v1/organizations", contractProtocol: 1, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: [], queryParams: [], summary: "Draft createOrganization")
        case .createOrganizationInvitation: return OneSayOperationDescriptor(operationId: .createOrganizationInvitation, method: .POST, path: "/v1/organizations/{organization_id}/invitations", contractProtocol: 1, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: ["organization_id"], queryParams: [], summary: "Invite a member to an enterprise Organization")
        case .createOrganizationMembership: return OneSayOperationDescriptor(operationId: .createOrganizationMembership, method: .POST, path: "/v1/organizations/{organization_id}/memberships", contractProtocol: 1, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: ["organization_id"], queryParams: [], summary: "Draft createOrganizationMembership")
        case .createProject: return OneSayOperationDescriptor(operationId: .createProject, method: .POST, path: "/v1/projects", contractProtocol: 1, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: [], queryParams: [], summary: "Draft createProject")
        case .createRTCConnection: return OneSayOperationDescriptor(operationId: .createRTCConnection, method: .POST, path: "/v1/rtc/connections", contractProtocol: 1, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: [], queryParams: [], summary: "create RTC connection")
        case .createRealtimeConnection: return OneSayOperationDescriptor(operationId: .createRealtimeConnection, method: .POST, path: "/v1/realtime/connections", contractProtocol: 1, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: [], queryParams: [], summary: "Create a short-lived single-use Realtime connection ticket")
        case .createRoom: return OneSayOperationDescriptor(operationId: .createRoom, method: .POST, path: "/v1/rooms", contractProtocol: 1, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: [], queryParams: [], summary: "Create a Room")
        case .createRoomInvitation: return OneSayOperationDescriptor(operationId: .createRoomInvitation, method: .POST, path: "/v1/rooms/{room_id}/invitations", contractProtocol: 1, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: ["room_id"], queryParams: [], summary: "Invite guests to a Room by a revocable join link")
        case .createRoomInvitationConnection: return OneSayOperationDescriptor(operationId: .createRoomInvitationConnection, method: .POST, path: "/v1/room-invitations/connections", contractProtocol: 1, auth: .anonymous, idempotency: .required, hasRequestBody: true, pathParams: [], queryParams: [], summary: "Join a Room as a guest by an invitation")
        case .createSource: return OneSayOperationDescriptor(operationId: .createSource, method: .POST, path: "/v1/sources", contractProtocol: 1, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: [], queryParams: [], summary: "Register a semantic signal origin in one Project Environment")
        case .createStandingDelegation: return OneSayOperationDescriptor(operationId: .createStandingDelegation, method: .POST, path: "/v1/devices/{device_id}/standing-delegations", contractProtocol: 1, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: ["device_id"], queryParams: [], summary: "createStandingDelegation")
        case .createTask: return OneSayOperationDescriptor(operationId: .createTask, method: .POST, path: "/v1/tasks", contractProtocol: 1, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: [], queryParams: [], summary: "Create a bounded dictation Task from typed inputs")
        case .createVoiceWidget: return OneSayOperationDescriptor(operationId: .createVoiceWidget, method: .POST, path: "/v1/voice-widgets", contractProtocol: 3, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: [], queryParams: [], summary: "Create a Voice Widget")
        case .createVoiceWidgetCall: return OneSayOperationDescriptor(operationId: .createVoiceWidgetCall, method: .POST, path: "/v1/voice-widgets/{voice_widget_id}/calls", contractProtocol: 3, auth: .anonymous, idempotency: .required, hasRequestBody: true, pathParams: ["voice_widget_id"], queryParams: [], summary: "Start a call from a Voice Widget")
        case .createWebhookEndpoint: return OneSayOperationDescriptor(operationId: .createWebhookEndpoint, method: .POST, path: "/v1/webhook-endpoints", contractProtocol: 6, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: [], queryParams: [], summary: "Create a webhook endpoint")
        case .decideConsentRequest: return OneSayOperationDescriptor(operationId: .decideConsentRequest, method: .POST, path: "/v1/consent-requests/{consent_request_id}/decision", contractProtocol: 1, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: ["consent_request_id"], queryParams: [], summary: "decideConsentRequest")
        case .deleteWebhookEndpoint: return OneSayOperationDescriptor(operationId: .deleteWebhookEndpoint, method: .DELETE, path: "/v1/webhook-endpoints/{webhook_endpoint_id}", contractProtocol: 6, auth: .bearer, idempotency: .required, hasRequestBody: false, pathParams: ["webhook_endpoint_id"], queryParams: [], summary: "Delete a webhook endpoint")
        case .disableInbox: return OneSayOperationDescriptor(operationId: .disableInbox, method: .POST, path: "/v1/inbox/disable", contractProtocol: 2, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: [], queryParams: [], summary: "Disable Inbox")
        case .disableWebhookEndpoint: return OneSayOperationDescriptor(operationId: .disableWebhookEndpoint, method: .POST, path: "/v1/webhook-endpoints/{webhook_endpoint_id}/disable", contractProtocol: 6, auth: .bearer, idempotency: .required, hasRequestBody: false, pathParams: ["webhook_endpoint_id"], queryParams: [], summary: "Disable a webhook endpoint")
        case .enableInbox: return OneSayOperationDescriptor(operationId: .enableInbox, method: .POST, path: "/v1/inbox/enable", contractProtocol: 2, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: [], queryParams: [], summary: "Enable Inbox")
        case .enableWebhookEndpoint: return OneSayOperationDescriptor(operationId: .enableWebhookEndpoint, method: .POST, path: "/v1/webhook-endpoints/{webhook_endpoint_id}/enable", contractProtocol: 6, auth: .bearer, idempotency: .required, hasRequestBody: false, pathParams: ["webhook_endpoint_id"], queryParams: [], summary: "Enable a webhook endpoint")
        case .endRTCPublication: return OneSayOperationDescriptor(operationId: .endRTCPublication, method: .POST, path: "/v1/rooms/{room_id}/rtc/publications/{publication_id}/end", contractProtocol: 1, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: ["room_id", "publication_id"], queryParams: [], summary: "request RTC publication end")
        case .evaluateApplicationCompatibility: return OneSayOperationDescriptor(operationId: .evaluateApplicationCompatibility, method: .GET, path: "/v1/applications/{application_id}/compatibility", contractProtocol: 1, auth: .bearer, idempotency: .none, hasRequestBody: false, pathParams: ["application_id"], queryParams: ["device_id", "environment_id", "expected_requirement_revision"], summary: "evaluateApplicationCompatibility")
        case .exchangeDeviceAccessToken: return OneSayOperationDescriptor(operationId: .exchangeDeviceAccessToken, method: .POST, path: "/v1/device-access-tokens", contractProtocol: 1, auth: .deviceSecret, idempotency: .required, hasRequestBody: true, pathParams: [], queryParams: [], summary: "Exchange a Device secret for a short-lived Control API access token")
        case .exchangeDeviceProvisioningCode: return OneSayOperationDescriptor(operationId: .exchangeDeviceProvisioningCode, method: .POST, path: "/v1/device-provisioning/exchange", contractProtocol: 1, auth: .provisioningCode, idempotency: .required, hasRequestBody: true, pathParams: [], queryParams: [], summary: "Draft exchangeDeviceProvisioningCode")
        case .getAction: return OneSayOperationDescriptor(operationId: .getAction, method: .GET, path: "/v1/actions/{action_id}", contractProtocol: 1, auth: .bearer, idempotency: .none, hasRequestBody: false, pathParams: ["action_id"], queryParams: [], summary: "Get a canonical action available to the principal")
        case .getAgentDefinition: return OneSayOperationDescriptor(operationId: .getAgentDefinition, method: .GET, path: "/v1/agent-definitions/{agent_definition_id}", contractProtocol: 6, auth: .bearer, idempotency: .none, hasRequestBody: false, pathParams: ["agent_definition_id"], queryParams: [], summary: "Get an Agent Definition")
        case .getAgentExecution: return OneSayOperationDescriptor(operationId: .getAgentExecution, method: .GET, path: "/v1/rooms/{room_id}/agent-executions/{agent_execution_id}", contractProtocol: 1, auth: .bearer, idempotency: .none, hasRequestBody: false, pathParams: ["room_id", "agent_execution_id"], queryParams: [], summary: "Read Agent execution")
        case .getAgentSandboxSession: return OneSayOperationDescriptor(operationId: .getAgentSandboxSession, method: .GET, path: "/v1/rooms/{room_id}/agent-sandbox-sessions/{agent_sandbox_session_id}", contractProtocol: 1, auth: .bearer, idempotency: .none, hasRequestBody: false, pathParams: ["room_id", "agent_sandbox_session_id"], queryParams: [], summary: "Read Agent sandbox session")
        case .getAppSession: return OneSayOperationDescriptor(operationId: .getAppSession, method: .GET, path: "/v1/app-sessions/{app_session_id}", contractProtocol: 1, auth: .bearer, idempotency: .none, hasRequestBody: false, pathParams: ["app_session_id"], queryParams: [], summary: "getAppSession")
        case .getAppSessionCapabilities: return OneSayOperationDescriptor(operationId: .getAppSessionCapabilities, method: .GET, path: "/v1/app-sessions/{app_session_id}/capabilities", contractProtocol: 1, auth: .bearer, idempotency: .none, hasRequestBody: false, pathParams: ["app_session_id"], queryParams: [], summary: "getAppSessionCapabilities")
        case .getApplication: return OneSayOperationDescriptor(operationId: .getApplication, method: .GET, path: "/v1/applications/{application_id}", contractProtocol: 1, auth: .bearer, idempotency: .none, hasRequestBody: false, pathParams: ["application_id"], queryParams: [], summary: "Get an Application")
        case .getApplicationRequirements: return OneSayOperationDescriptor(operationId: .getApplicationRequirements, method: .GET, path: "/v1/applications/{application_id}/requirements", contractProtocol: 1, auth: .bearer, idempotency: .none, hasRequestBody: false, pathParams: ["application_id"], queryParams: [], summary: "getApplicationRequirements")
        case .getArtifact: return OneSayOperationDescriptor(operationId: .getArtifact, method: .GET, path: "/v1/artifacts/{artifact_id}", contractProtocol: 2, auth: .bearer, idempotency: .none, hasRequestBody: false, pathParams: ["artifact_id"], queryParams: [], summary: "Read call artifact")
        case .getBillingBalance: return OneSayOperationDescriptor(operationId: .getBillingBalance, method: .GET, path: "/v1/organizations/{organization_id}/billing/balance", contractProtocol: 1, auth: .bearer, idempotency: .none, hasRequestBody: false, pathParams: ["organization_id"], queryParams: [], summary: "Get the Organization's billing balance")
        case .getBillingOrder: return OneSayOperationDescriptor(operationId: .getBillingOrder, method: .GET, path: "/v1/organizations/{organization_id}/billing/orders/{order_id}", contractProtocol: 1, auth: .bearer, idempotency: .none, hasRequestBody: false, pathParams: ["organization_id", "order_id"], queryParams: [], summary: "Get one of the Organization's billing orders")
        case .getCapability: return OneSayOperationDescriptor(operationId: .getCapability, method: .GET, path: "/v1/capabilities/{capability_id}", contractProtocol: 1, auth: .bearer, idempotency: .none, hasRequestBody: false, pathParams: ["capability_id"], queryParams: [], summary: "Get a canonical capability")
        case .getCatalog: return OneSayOperationDescriptor(operationId: .getCatalog, method: .GET, path: "/v1/catalogs/{catalog_id}", contractProtocol: 3, auth: .bearer, idempotency: .none, hasRequestBody: false, pathParams: ["catalog_id"], queryParams: [], summary: "Get a Catalog")
        case .getConsentRequest: return OneSayOperationDescriptor(operationId: .getConsentRequest, method: .GET, path: "/v1/consent-requests/{consent_request_id}", contractProtocol: 1, auth: .bearer, idempotency: .none, hasRequestBody: false, pathParams: ["consent_request_id"], queryParams: [], summary: "getConsentRequest")
        case .getContextSnapshot: return OneSayOperationDescriptor(operationId: .getContextSnapshot, method: .GET, path: "/v1/context-snapshots/{context_snapshot_id}", contractProtocol: 1, auth: .bearer, idempotency: .none, hasRequestBody: false, pathParams: ["context_snapshot_id"], queryParams: [], summary: "Read independently authorized immutable context")
        case .getCredential: return OneSayOperationDescriptor(operationId: .getCredential, method: .GET, path: "/v1/credentials/{credential_id}", contractProtocol: 1, auth: .bearer, idempotency: .none, hasRequestBody: false, pathParams: ["credential_id"], queryParams: [], summary: "Get Service Principal credential metadata")
        case .getCurrentCredential: return OneSayOperationDescriptor(operationId: .getCurrentCredential, method: .GET, path: "/v1/me/credential", contractProtocol: 1, auth: .bearer, idempotency: .none, hasRequestBody: false, pathParams: [], queryParams: [], summary: "Get the presenting API key's own credential")
        case .getCurrentUser: return OneSayOperationDescriptor(operationId: .getCurrentUser, method: .GET, path: "/v1/me", contractProtocol: 1, auth: .bearer, idempotency: .none, hasRequestBody: false, pathParams: [], queryParams: [], summary: "Get the signed-in user")
        case .getDelegation: return OneSayOperationDescriptor(operationId: .getDelegation, method: .GET, path: "/v1/delegations/{delegation_id}", contractProtocol: 1, auth: .bearer, idempotency: .none, hasRequestBody: false, pathParams: ["delegation_id"], queryParams: [], summary: "getDelegation")
        case .getDeveloperLogTimeline: return OneSayOperationDescriptor(operationId: .getDeveloperLogTimeline, method: .GET, path: "/v1/logs/{request_id}", contractProtocol: 1, auth: .bearer, idempotency: .none, hasRequestBody: false, pathParams: ["request_id"], queryParams: [], summary: "Get the safe Developer Log timeline for one request")
        case .getDevice: return OneSayOperationDescriptor(operationId: .getDevice, method: .GET, path: "/v1/devices/{device_id}", contractProtocol: 1, auth: .bearer, idempotency: .none, hasRequestBody: false, pathParams: ["device_id"], queryParams: [], summary: "Draft getDevice")
        case .getDeviceAgentCall: return OneSayOperationDescriptor(operationId: .getDeviceAgentCall, method: .GET, path: "/v1/devices/{device_id}/agent-calls", contractProtocol: 1, auth: .bearer, idempotency: .none, hasRequestBody: false, pathParams: ["device_id"], queryParams: [], summary: "Read a Device's Agent call")
        case .getDeviceConfigurationOptions: return OneSayOperationDescriptor(operationId: .getDeviceConfigurationOptions, method: .GET, path: "/v1/device-configuration/options", contractProtocol: 3, auth: .bearer, idempotency: .none, hasRequestBody: false, pathParams: [], queryParams: ["environment_id", "project_id"], summary: "Get the Device Configuration Options")
        case .getDeviceConfigurationOverrides: return OneSayOperationDescriptor(operationId: .getDeviceConfigurationOverrides, method: .GET, path: "/v1/devices/{device_id}/device-configuration", contractProtocol: 3, auth: .bearer, idempotency: .none, hasRequestBody: false, pathParams: ["device_id"], queryParams: [], summary: "Get a Device's Configuration Overrides")
        case .getDeviceFlashConfiguration: return OneSayOperationDescriptor(operationId: .getDeviceFlashConfiguration, method: .GET, path: "/v1/devices/{device_id}/flash-configuration", contractProtocol: 3, auth: .bearer, idempotency: .none, hasRequestBody: false, pathParams: ["device_id"], queryParams: ["board", "nvs_layout"], summary: "Get a Device's Flash Configuration")
        case .getEffectiveDeviceConfiguration: return OneSayOperationDescriptor(operationId: .getEffectiveDeviceConfiguration, method: .GET, path: "/v1/devices/{device_id}/device-configuration/effective", contractProtocol: 3, auth: .bearer, idempotency: .none, hasRequestBody: false, pathParams: ["device_id"], queryParams: [], summary: "Get the Effective Device Configuration")
        case .getEnvironmentDeviceConfiguration: return OneSayOperationDescriptor(operationId: .getEnvironmentDeviceConfiguration, method: .GET, path: "/v1/device-configuration", contractProtocol: 3, auth: .bearer, idempotency: .none, hasRequestBody: false, pathParams: [], queryParams: ["environment_id", "project_id"], summary: "Get an Environment's Device Configuration")
        case .getIntegrationConnection: return OneSayOperationDescriptor(operationId: .getIntegrationConnection, method: .GET, path: "/v1/integration-connections/{integration_connection_id}", contractProtocol: 1, auth: .bearer, idempotency: .none, hasRequestBody: false, pathParams: ["integration_connection_id"], queryParams: [], summary: "Get an integration connection")
        case .getMerchantOrder: return OneSayOperationDescriptor(operationId: .getMerchantOrder, method: .GET, path: "/v1/merchant-orders/{merchant_order_id}", contractProtocol: 3, auth: .bearer, idempotency: .none, hasRequestBody: false, pathParams: ["merchant_order_id"], queryParams: [], summary: "Get a Merchant Order")
        case .getOrganization: return OneSayOperationDescriptor(operationId: .getOrganization, method: .GET, path: "/v1/organizations/{organization_id}", contractProtocol: 1, auth: .bearer, idempotency: .none, hasRequestBody: false, pathParams: ["organization_id"], queryParams: [], summary: "Draft getOrganization")
        case .getOrganizationDeviceConfiguration: return OneSayOperationDescriptor(operationId: .getOrganizationDeviceConfiguration, method: .GET, path: "/v1/organizations/{organization_id}/device-configuration", contractProtocol: 3, auth: .bearer, idempotency: .none, hasRequestBody: false, pathParams: ["organization_id"], queryParams: [], summary: "Get an Organization's Device Configuration")
        case .getOwnDeviceConfiguration: return OneSayOperationDescriptor(operationId: .getOwnDeviceConfiguration, method: .GET, path: "/v1/devices/{device_id}/device-configuration/self", contractProtocol: 3, auth: .bearer, idempotency: .none, hasRequestBody: false, pathParams: ["device_id"], queryParams: [], summary: "Get a Device's Own Effective Configuration")
        case .getPayOrder: return OneSayOperationDescriptor(operationId: .getPayOrder, method: .GET, path: "/v1/pay-orders/{pay_order_id}", contractProtocol: 3, auth: .bearer, idempotency: .none, hasRequestBody: false, pathParams: ["pay_order_id"], queryParams: [], summary: "Get a Pay Order")
        case .getProject: return OneSayOperationDescriptor(operationId: .getProject, method: .GET, path: "/v1/projects/{project_id}", contractProtocol: 1, auth: .bearer, idempotency: .none, hasRequestBody: false, pathParams: ["project_id"], queryParams: [], summary: "Draft getProject")
        case .getProjectDeviceConfiguration: return OneSayOperationDescriptor(operationId: .getProjectDeviceConfiguration, method: .GET, path: "/v1/projects/{project_id}/device-configuration", contractProtocol: 3, auth: .bearer, idempotency: .none, hasRequestBody: false, pathParams: ["project_id"], queryParams: [], summary: "Get a Project's Device Configuration")
        case .getPublishedCatalog: return OneSayOperationDescriptor(operationId: .getPublishedCatalog, method: .GET, path: "/v1/catalogs/{catalog_id}/published", contractProtocol: 3, auth: .bearer, idempotency: .none, hasRequestBody: false, pathParams: ["catalog_id"], queryParams: ["version"], summary: "Get a Published Catalog")
        case .getRTCConnection: return OneSayOperationDescriptor(operationId: .getRTCConnection, method: .GET, path: "/v1/rtc/connections/{connection_id}", contractProtocol: 1, auth: .bearer, idempotency: .none, hasRequestBody: false, pathParams: ["connection_id"], queryParams: [], summary: "read RTC connection")
        case .getRTCConnectionPresence: return OneSayOperationDescriptor(operationId: .getRTCConnectionPresence, method: .GET, path: "/v1/rtc/connections/{connection_id}/presence", contractProtocol: 1, auth: .bearer, idempotency: .none, hasRequestBody: false, pathParams: ["connection_id"], queryParams: [], summary: "read RTC connection presence")
        case .getRTCMediaKeys: return OneSayOperationDescriptor(operationId: .getRTCMediaKeys, method: .GET, path: "/v1/rtc/connections/{connection_id}/media-keys", contractProtocol: 1, auth: .bearer, idempotency: .none, hasRequestBody: false, pathParams: ["connection_id"], queryParams: [], summary: "read RTC media keys")
        case .getRealtimeCapabilities: return OneSayOperationDescriptor(operationId: .getRealtimeCapabilities, method: .GET, path: "/v1/realtime/capabilities", contractProtocol: 1, auth: .bearer, idempotency: .none, hasRequestBody: false, pathParams: [], queryParams: [], summary: "Read the canonical Realtime transport capabilities")
        case .getRoom: return OneSayOperationDescriptor(operationId: .getRoom, method: .GET, path: "/v1/rooms/{room_id}", contractProtocol: 1, auth: .bearer, idempotency: .none, hasRequestBody: false, pathParams: ["room_id"], queryParams: [], summary: "Get a Room")
        case .getSource: return OneSayOperationDescriptor(operationId: .getSource, method: .GET, path: "/v1/sources/{source_id}", contractProtocol: 1, auth: .bearer, idempotency: .none, hasRequestBody: false, pathParams: ["source_id"], queryParams: [], summary: "Get an authorized Source")
        case .getTask: return OneSayOperationDescriptor(operationId: .getTask, method: .GET, path: "/v1/tasks/{task_id}", contractProtocol: 1, auth: .bearer, idempotency: .none, hasRequestBody: false, pathParams: ["task_id"], queryParams: [], summary: "Get one Task")
        case .getUsageSummary: return OneSayOperationDescriptor(operationId: .getUsageSummary, method: .GET, path: "/v1/usage/summary", contractProtocol: 1, auth: .bearer, idempotency: .none, hasRequestBody: false, pathParams: [], queryParams: ["environment_id", "project_id"], summary: "Get the canonical Usage summary for one Project Environment")
        case .getVoiceWidget: return OneSayOperationDescriptor(operationId: .getVoiceWidget, method: .GET, path: "/v1/voice-widgets/{voice_widget_id}", contractProtocol: 3, auth: .bearer, idempotency: .none, hasRequestBody: false, pathParams: ["voice_widget_id"], queryParams: [], summary: "Get a Voice Widget")
        case .getVoiceWidgetPublicConfig: return OneSayOperationDescriptor(operationId: .getVoiceWidgetPublicConfig, method: .GET, path: "/v1/voice-widgets/{voice_widget_id}/public-config", contractProtocol: 3, auth: .anonymous, idempotency: .none, hasRequestBody: false, pathParams: ["voice_widget_id"], queryParams: [], summary: "Get a Voice Widget's public settings")
        case .getWebhookEndpoint: return OneSayOperationDescriptor(operationId: .getWebhookEndpoint, method: .GET, path: "/v1/webhook-endpoints/{webhook_endpoint_id}", contractProtocol: 6, auth: .bearer, idempotency: .none, hasRequestBody: false, pathParams: ["webhook_endpoint_id"], queryParams: [], summary: "Get a webhook endpoint")
        case .grantAgentCallVisitorContentConsent: return OneSayOperationDescriptor(operationId: .grantAgentCallVisitorContentConsent, method: .POST, path: "/v1/agent-calls/{agent_call_link_id}/visitor-consent/grant", contractProtocol: 6, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: ["agent_call_link_id"], queryParams: [], summary: "Relay visitor content delivery consent grant for an Agent call")
        case .grantVisitorContentConsent: return OneSayOperationDescriptor(operationId: .grantVisitorContentConsent, method: .POST, path: "/v1/agent-calls/visitor-consent/grant", contractProtocol: 6, auth: .anonymous, idempotency: .required, hasRequestBody: true, pathParams: [], queryParams: [], summary: "Record visitor content delivery consent with seat secrets")
        case .joinAgentCall: return OneSayOperationDescriptor(operationId: .joinAgentCall, method: .POST, path: "/v1/agent-calls/join", contractProtocol: 3, auth: .anonymous, idempotency: .required, hasRequestBody: true, pathParams: [], queryParams: [], summary: "Join an Agent call by its link")
        case .listActions: return OneSayOperationDescriptor(operationId: .listActions, method: .GET, path: "/v1/actions", contractProtocol: 1, auth: .bearer, idempotency: .none, hasRequestBody: false, pathParams: [], queryParams: ["cursor", "limit"], summary: "List canonical actions available to the principal")
        case .listAgentDefinitionVersions: return OneSayOperationDescriptor(operationId: .listAgentDefinitionVersions, method: .GET, path: "/v1/agent-definitions/{agent_definition_id}/versions", contractProtocol: 6, auth: .bearer, idempotency: .none, hasRequestBody: false, pathParams: ["agent_definition_id"], queryParams: ["cursor", "limit"], summary: "List Agent Definition versions")
        case .listAgentDefinitions: return OneSayOperationDescriptor(operationId: .listAgentDefinitions, method: .GET, path: "/v1/agent-definitions", contractProtocol: 6, auth: .bearer, idempotency: .none, hasRequestBody: false, pathParams: [], queryParams: ["cursor", "environment_id", "limit", "project_id"], summary: "List Agent Definitions")
        case .listApplications: return OneSayOperationDescriptor(operationId: .listApplications, method: .GET, path: "/v1/applications", contractProtocol: 1, auth: .bearer, idempotency: .none, hasRequestBody: false, pathParams: [], queryParams: ["cursor", "limit", "project_id"], summary: "List Applications in one Project")
        case .listArtifacts: return OneSayOperationDescriptor(operationId: .listArtifacts, method: .GET, path: "/v1/artifacts", contractProtocol: 2, auth: .bearer, idempotency: .none, hasRequestBody: false, pathParams: [], queryParams: ["agent_execution_id", "cursor", "environment_id", "kind", "limit", "room_id"], summary: "List call artifacts")
        case .listBillingDocuments: return OneSayOperationDescriptor(operationId: .listBillingDocuments, method: .GET, path: "/v1/organizations/{organization_id}/billing/documents", contractProtocol: 1, auth: .bearer, idempotency: .none, hasRequestBody: false, pathParams: ["organization_id"], queryParams: ["cursor", "limit"], summary: "List the Organization's billing documents, newest first")
        case .listBillingOrders: return OneSayOperationDescriptor(operationId: .listBillingOrders, method: .GET, path: "/v1/organizations/{organization_id}/billing/orders", contractProtocol: 1, auth: .bearer, idempotency: .none, hasRequestBody: false, pathParams: ["organization_id"], queryParams: ["cursor", "limit"], summary: "List the Organization's billing orders, newest first")
        case .listBillingProducts: return OneSayOperationDescriptor(operationId: .listBillingProducts, method: .GET, path: "/v1/organizations/{organization_id}/billing/products", contractProtocol: 1, auth: .bearer, idempotency: .none, hasRequestBody: false, pathParams: ["organization_id"], queryParams: [], summary: "List the top-up products of the serving region")
        case .listCapabilities: return OneSayOperationDescriptor(operationId: .listCapabilities, method: .GET, path: "/v1/capabilities", contractProtocol: 1, auth: .bearer, idempotency: .none, hasRequestBody: false, pathParams: [], queryParams: ["cursor", "limit"], summary: "List canonical capabilities")
        case .listCatalogs: return OneSayOperationDescriptor(operationId: .listCatalogs, method: .GET, path: "/v1/catalogs", contractProtocol: 3, auth: .bearer, idempotency: .none, hasRequestBody: false, pathParams: [], queryParams: ["cursor", "environment_id", "limit", "project_id"], summary: "List Catalogs")
        case .listCredentials: return OneSayOperationDescriptor(operationId: .listCredentials, method: .GET, path: "/v1/credentials", contractProtocol: 1, auth: .bearer, idempotency: .none, hasRequestBody: false, pathParams: [], queryParams: ["cursor", "environment_id", "limit", "project_id"], summary: "List Service Principal credentials")
        case .listDelegations: return OneSayOperationDescriptor(operationId: .listDelegations, method: .GET, path: "/v1/delegations", contractProtocol: 1, auth: .bearer, idempotency: .none, hasRequestBody: false, pathParams: [], queryParams: ["cursor", "environment_id", "limit", "project_id"], summary: "listDelegations")
        case .listDeveloperLogs: return OneSayOperationDescriptor(operationId: .listDeveloperLogs, method: .GET, path: "/v1/logs", contractProtocol: 1, auth: .bearer, idempotency: .none, hasRequestBody: false, pathParams: [], queryParams: ["cursor", "environment_id", "limit", "project_id"], summary: "List safe Developer Logs in one Project Environment")
        case .listDevices: return OneSayOperationDescriptor(operationId: .listDevices, method: .GET, path: "/v1/devices", contractProtocol: 1, auth: .bearer, idempotency: .none, hasRequestBody: false, pathParams: [], queryParams: ["cursor", "environment_id", "limit", "project_id"], summary: "Draft listDevices")
        case .listInboxBindings: return OneSayOperationDescriptor(operationId: .listInboxBindings, method: .GET, path: "/v1/inbox", contractProtocol: 3, auth: .bearer, idempotency: .none, hasRequestBody: false, pathParams: [], queryParams: ["environment_id", "project_id"], summary: "List Inbox Bindings")
        case .listIntegrationConnections: return OneSayOperationDescriptor(operationId: .listIntegrationConnections, method: .GET, path: "/v1/integration-connections", contractProtocol: 1, auth: .bearer, idempotency: .none, hasRequestBody: false, pathParams: [], queryParams: ["cursor", "environment_id", "limit", "project_id"], summary: "List the caller's integration connections")
        case .listMerchantOrders: return OneSayOperationDescriptor(operationId: .listMerchantOrders, method: .GET, path: "/v1/merchant-orders", contractProtocol: 3, auth: .bearer, idempotency: .none, hasRequestBody: false, pathParams: [], queryParams: ["cursor", "environment_id", "limit", "project_id", "state"], summary: "List Merchant Orders")
        case .listMyDevices: return OneSayOperationDescriptor(operationId: .listMyDevices, method: .GET, path: "/v1/me/devices", contractProtocol: 7, auth: .bearer, idempotency: .none, hasRequestBody: false, pathParams: [], queryParams: ["include_revoked"], summary: "List canonical devices across the signed-in user's workspaces")
        case .listOrganizationInvitations: return OneSayOperationDescriptor(operationId: .listOrganizationInvitations, method: .GET, path: "/v1/organizations/{organization_id}/invitations", contractProtocol: 1, auth: .bearer, idempotency: .none, hasRequestBody: false, pathParams: ["organization_id"], queryParams: ["cursor", "limit"], summary: "List an Organization's member invitations")
        case .listOrganizationMemberships: return OneSayOperationDescriptor(operationId: .listOrganizationMemberships, method: .GET, path: "/v1/organizations/{organization_id}/memberships", contractProtocol: 1, auth: .bearer, idempotency: .none, hasRequestBody: false, pathParams: ["organization_id"], queryParams: ["cursor", "limit"], summary: "Draft listOrganizationMemberships")
        case .listOrganizations: return OneSayOperationDescriptor(operationId: .listOrganizations, method: .GET, path: "/v1/organizations", contractProtocol: 1, auth: .bearer, idempotency: .none, hasRequestBody: false, pathParams: [], queryParams: ["cursor", "limit"], summary: "Draft listOrganizations")
        case .listProjectEnvironments: return OneSayOperationDescriptor(operationId: .listProjectEnvironments, method: .GET, path: "/v1/projects/{project_id}/environments", contractProtocol: 1, auth: .bearer, idempotency: .none, hasRequestBody: false, pathParams: ["project_id"], queryParams: ["cursor", "limit"], summary: "List the Environments of one Project")
        case .listProjects: return OneSayOperationDescriptor(operationId: .listProjects, method: .GET, path: "/v1/projects", contractProtocol: 1, auth: .bearer, idempotency: .none, hasRequestBody: false, pathParams: [], queryParams: ["cursor", "limit"], summary: "List the Projects the caller can access")
        case .listRoomParticipants: return OneSayOperationDescriptor(operationId: .listRoomParticipants, method: .GET, path: "/v1/rooms/{room_id}/participants", contractProtocol: 1, auth: .bearer, idempotency: .none, hasRequestBody: false, pathParams: ["room_id"], queryParams: ["cursor", "limit"], summary: "List canonical Participants in a Room")
        case .listRoomSignals: return OneSayOperationDescriptor(operationId: .listRoomSignals, method: .GET, path: "/v1/rooms/{room_id}/signals", contractProtocol: 1, auth: .bearer, idempotency: .none, hasRequestBody: false, pathParams: ["room_id"], queryParams: ["cursor", "limit"], summary: "List canonical SignalStreams in a Room")
        case .listRooms: return OneSayOperationDescriptor(operationId: .listRooms, method: .GET, path: "/v1/rooms", contractProtocol: 1, auth: .bearer, idempotency: .none, hasRequestBody: false, pathParams: [], queryParams: ["cursor", "environment_id", "limit", "project_id"], summary: "List Rooms in one Project Environment")
        case .listSources: return OneSayOperationDescriptor(operationId: .listSources, method: .GET, path: "/v1/sources", contractProtocol: 1, auth: .bearer, idempotency: .none, hasRequestBody: false, pathParams: [], queryParams: ["cursor", "environment_id", "limit", "project_id"], summary: "List authorized Sources in one Project Environment")
        case .listStandingDelegations: return OneSayOperationDescriptor(operationId: .listStandingDelegations, method: .GET, path: "/v1/devices/{device_id}/standing-delegations", contractProtocol: 1, auth: .bearer, idempotency: .none, hasRequestBody: false, pathParams: ["device_id"], queryParams: [], summary: "listStandingDelegations")
        case .listTasks: return OneSayOperationDescriptor(operationId: .listTasks, method: .GET, path: "/v1/tasks", contractProtocol: 1, auth: .bearer, idempotency: .none, hasRequestBody: false, pathParams: [], queryParams: ["cursor", "environment_id", "limit", "project_id"], summary: "List Tasks in one Project Environment")
        case .listUsageEvents: return OneSayOperationDescriptor(operationId: .listUsageEvents, method: .GET, path: "/v1/usage/events", contractProtocol: 1, auth: .bearer, idempotency: .none, hasRequestBody: false, pathParams: [], queryParams: ["cursor", "environment_id", "limit", "project_id"], summary: "List immutable UsageEvents in one Project Environment")
        case .listVoiceWidgetUsageEvents: return OneSayOperationDescriptor(operationId: .listVoiceWidgetUsageEvents, method: .GET, path: "/v1/voice-widgets/{voice_widget_id}/usage-events", contractProtocol: 4, auth: .bearer, idempotency: .none, hasRequestBody: false, pathParams: ["voice_widget_id"], queryParams: ["cursor", "limit"], summary: "List one Voice Widget's UsageEvents")
        case .listVoiceWidgets: return OneSayOperationDescriptor(operationId: .listVoiceWidgets, method: .GET, path: "/v1/voice-widgets", contractProtocol: 3, auth: .bearer, idempotency: .none, hasRequestBody: false, pathParams: [], queryParams: ["cursor", "environment_id", "limit", "project_id"], summary: "List Voice Widgets")
        case .listWebhookEndpoints: return OneSayOperationDescriptor(operationId: .listWebhookEndpoints, method: .GET, path: "/v1/webhook-endpoints", contractProtocol: 6, auth: .bearer, idempotency: .none, hasRequestBody: false, pathParams: [], queryParams: ["cursor", "environment_id", "limit", "project_id"], summary: "List webhook endpoints")
        case .lookupDevicePairingSession: return OneSayOperationDescriptor(operationId: .lookupDevicePairingSession, method: .GET, path: "/v1/device-pairings/lookup", contractProtocol: 7, auth: .bearer, idempotency: .none, hasRequestBody: false, pathParams: [], queryParams: ["user_code"], summary: "Look up a pending device pairing session by short user code")
        case .markMerchantOrderReady: return OneSayOperationDescriptor(operationId: .markMerchantOrderReady, method: .POST, path: "/v1/merchant-orders/{merchant_order_id}/ready", contractProtocol: 3, auth: .bearer, idempotency: .required, hasRequestBody: false, pathParams: ["merchant_order_id"], queryParams: [], summary: "Mark a Merchant Order Ready")
        case .openPayOrder: return OneSayOperationDescriptor(operationId: .openPayOrder, method: .POST, path: "/v1/pay-orders", contractProtocol: 3, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: [], queryParams: [], summary: "Open a Pay Order")
        case .pollDevicePairingSession: return OneSayOperationDescriptor(operationId: .pollDevicePairingSession, method: .POST, path: "/v1/device-pairings/poll", contractProtocol: 7, auth: .anonymous, idempotency: .required, hasRequestBody: true, pathParams: [], queryParams: [], summary: "Poll a hardware device pairing session for one-shot credentials")
        case .publishCatalog: return OneSayOperationDescriptor(operationId: .publishCatalog, method: .POST, path: "/v1/catalogs/{catalog_id}/publish", contractProtocol: 3, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: ["catalog_id"], queryParams: [], summary: "Publish a Catalog")
        case .publishDeviceCapabilities: return OneSayOperationDescriptor(operationId: .publishDeviceCapabilities, method: .PUT, path: "/v1/devices/{device_id}/capabilities", contractProtocol: 1, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: ["device_id"], queryParams: [], summary: "Replace the authenticated Device's semantic capability report")
        case .publishDeviceRPCMethods: return OneSayOperationDescriptor(operationId: .publishDeviceRPCMethods, method: .PUT, path: "/v1/devices/{device_id}/rpc-methods", contractProtocol: 3, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: ["device_id"], queryParams: [], summary: "Replace the authenticated Device's declared RPC methods")
        case .publishVoiceWidget: return OneSayOperationDescriptor(operationId: .publishVoiceWidget, method: .POST, path: "/v1/voice-widget-publications", contractProtocol: 3, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: [], queryParams: [], summary: "Publish a Voice Widget")
        case .quoteMerchantOrder: return OneSayOperationDescriptor(operationId: .quoteMerchantOrder, method: .GET, path: "/v1/merchant-orders/{merchant_order_id}/quote", contractProtocol: 3, auth: .bearer, idempotency: .none, hasRequestBody: false, pathParams: ["merchant_order_id"], queryParams: [], summary: "Quote a Merchant Order")
        case .registerAgentCallApplication: return OneSayOperationDescriptor(operationId: .registerAgentCallApplication, method: .POST, path: "/v1/environments/{environment_id}/agent-call-applications", contractProtocol: 6, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: ["environment_id"], queryParams: [], summary: "Register an Application for Agent calls")
        case .replaceApplicationRequirements: return OneSayOperationDescriptor(operationId: .replaceApplicationRequirements, method: .PUT, path: "/v1/applications/{application_id}/requirements", contractProtocol: 1, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: ["application_id"], queryParams: [], summary: "replaceApplicationRequirements")
        case .replaceCatalogDraft: return OneSayOperationDescriptor(operationId: .replaceCatalogDraft, method: .PUT, path: "/v1/catalogs/{catalog_id}/draft", contractProtocol: 3, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: ["catalog_id"], queryParams: [], summary: "Replace a Catalog Draft")
        case .replaceDeviceConfigurationOverrides: return OneSayOperationDescriptor(operationId: .replaceDeviceConfigurationOverrides, method: .PUT, path: "/v1/devices/{device_id}/device-configuration", contractProtocol: 3, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: ["device_id"], queryParams: [], summary: "Replace a Device's Configuration Overrides")
        case .replaceEnvironmentDeviceConfiguration: return OneSayOperationDescriptor(operationId: .replaceEnvironmentDeviceConfiguration, method: .PUT, path: "/v1/device-configuration", contractProtocol: 3, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: [], queryParams: ["environment_id", "project_id"], summary: "Replace an Environment's Device Configuration")
        case .replaceMerchantOrderLines: return OneSayOperationDescriptor(operationId: .replaceMerchantOrderLines, method: .POST, path: "/v1/merchant-orders/{merchant_order_id}/lines", contractProtocol: 3, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: ["merchant_order_id"], queryParams: [], summary: "Replace Merchant Order Lines")
        case .replaceOrganizationDeviceConfiguration: return OneSayOperationDescriptor(operationId: .replaceOrganizationDeviceConfiguration, method: .PUT, path: "/v1/organizations/{organization_id}/device-configuration", contractProtocol: 3, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: ["organization_id"], queryParams: [], summary: "Replace an Organization's Device Configuration")
        case .replaceProjectDeviceConfiguration: return OneSayOperationDescriptor(operationId: .replaceProjectDeviceConfiguration, method: .PUT, path: "/v1/projects/{project_id}/device-configuration", contractProtocol: 3, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: ["project_id"], queryParams: [], summary: "Replace a Project's Device Configuration")
        case .requestMerchantOrderPayment: return OneSayOperationDescriptor(operationId: .requestMerchantOrderPayment, method: .POST, path: "/v1/merchant-orders/{merchant_order_id}/payment", contractProtocol: 3, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: ["merchant_order_id"], queryParams: [], summary: "Request Merchant Order Payment")
        case .resumeRealtimeConnection: return OneSayOperationDescriptor(operationId: .resumeRealtimeConnection, method: .POST, path: "/v1/realtime/connections/resume", contractProtocol: 1, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: [], queryParams: [], summary: "Exchange one resume token for a new single-use Realtime ticket")
        case .retainCallContent: return OneSayOperationDescriptor(operationId: .retainCallContent, method: .POST, path: "/v1/rooms/{room_id}/call-content-retention", contractProtocol: 2, auth: .bearer, idempotency: .required, hasRequestBody: false, pathParams: ["room_id"], queryParams: [], summary: "Keep call content")
        case .revokeAgentCallApplication: return OneSayOperationDescriptor(operationId: .revokeAgentCallApplication, method: .DELETE, path: "/v1/environments/{environment_id}/agent-call-applications/{application_id}", contractProtocol: 6, auth: .bearer, idempotency: .required, hasRequestBody: false, pathParams: ["environment_id", "application_id"], queryParams: [], summary: "Revoke an Agent call Application registration")
        case .revokeAppSession: return OneSayOperationDescriptor(operationId: .revokeAppSession, method: .POST, path: "/v1/app-sessions/{app_session_id}/revoke", contractProtocol: 1, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: ["app_session_id"], queryParams: [], summary: "revokeAppSession")
        case .revokeApplication: return OneSayOperationDescriptor(operationId: .revokeApplication, method: .POST, path: "/v1/applications/{application_id}/revoke", contractProtocol: 1, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: ["application_id"], queryParams: [], summary: "Revoke an active Application")
        case .revokeCredential: return OneSayOperationDescriptor(operationId: .revokeCredential, method: .POST, path: "/v1/credentials/{credential_id}/revoke", contractProtocol: 1, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: ["credential_id"], queryParams: [], summary: "Revoke a Service Principal credential")
        case .revokeDelegation: return OneSayOperationDescriptor(operationId: .revokeDelegation, method: .POST, path: "/v1/delegations/{delegation_id}/revoke", contractProtocol: 1, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: ["delegation_id"], queryParams: [], summary: "revokeDelegation")
        case .revokeDevice: return OneSayOperationDescriptor(operationId: .revokeDevice, method: .POST, path: "/v1/devices/{device_id}/revoke", contractProtocol: 1, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: ["device_id"], queryParams: [], summary: "Draft revokeDevice")
        case .revokeIntegrationConnection: return OneSayOperationDescriptor(operationId: .revokeIntegrationConnection, method: .POST, path: "/v1/integration-connections/{integration_connection_id}/revoke", contractProtocol: 1, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: ["integration_connection_id"], queryParams: [], summary: "Revoke an integration connection")
        case .revokeOrganizationInvitation: return OneSayOperationDescriptor(operationId: .revokeOrganizationInvitation, method: .POST, path: "/v1/organizations/{organization_id}/invitations/{invitation_id}/revoke", contractProtocol: 1, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: ["organization_id", "invitation_id"], queryParams: [], summary: "Revoke a pending member invitation")
        case .revokeRTCConnection: return OneSayOperationDescriptor(operationId: .revokeRTCConnection, method: .POST, path: "/v1/rtc/connections/{connection_id}/revoke", contractProtocol: 1, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: ["connection_id"], queryParams: [], summary: "revoke RTC connection")
        case .revokeRoomInvitation: return OneSayOperationDescriptor(operationId: .revokeRoomInvitation, method: .POST, path: "/v1/rooms/{room_id}/invitations/{invitation_id}/revoke", contractProtocol: 1, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: ["room_id", "invitation_id"], queryParams: [], summary: "Revoke a Room invitation and remove its guests")
        case .revokeStandingDelegation: return OneSayOperationDescriptor(operationId: .revokeStandingDelegation, method: .POST, path: "/v1/devices/{device_id}/standing-delegations/{delegation_id}/revoke", contractProtocol: 1, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: ["device_id", "delegation_id"], queryParams: [], summary: "revokeStandingDelegation")
        case .revokeVoiceWidget: return OneSayOperationDescriptor(operationId: .revokeVoiceWidget, method: .POST, path: "/v1/voice-widgets/{voice_widget_id}/revoke", contractProtocol: 3, auth: .bearer, idempotency: .required, hasRequestBody: false, pathParams: ["voice_widget_id"], queryParams: [], summary: "Revoke a Voice Widget")
        case .rotateCredential: return OneSayOperationDescriptor(operationId: .rotateCredential, method: .POST, path: "/v1/credentials/{credential_id}/rotate", contractProtocol: 1, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: ["credential_id"], queryParams: [], summary: "Rotate a Service Principal credential")
        case .rotateDeviceCredential: return OneSayOperationDescriptor(operationId: .rotateDeviceCredential, method: .POST, path: "/v1/devices/{device_id}/credentials/rotate", contractProtocol: 1, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: ["device_id"], queryParams: [], summary: "Draft rotateDeviceCredential")
        case .rotateInboxCredentials: return OneSayOperationDescriptor(operationId: .rotateInboxCredentials, method: .POST, path: "/v1/inbox/credentials/rotate", contractProtocol: 3, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: [], queryParams: [], summary: "Rotate Inbox Credentials")
        case .rotateWebhookEndpointSecret: return OneSayOperationDescriptor(operationId: .rotateWebhookEndpointSecret, method: .POST, path: "/v1/webhook-endpoints/{webhook_endpoint_id}/rotate-secret", contractProtocol: 6, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: ["webhook_endpoint_id"], queryParams: [], summary: "Rotate a webhook endpoint signing secret")
        case .sayAgentExecution: return OneSayOperationDescriptor(operationId: .sayAgentExecution, method: .POST, path: "/v1/rooms/{room_id}/agent-executions/{agent_execution_id}/say", contractProtocol: 6, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: ["room_id", "agent_execution_id"], queryParams: [], summary: "Speak verbatim text in an active Agent Execution")
        case .setAgentDefinitionBrainSecret: return OneSayOperationDescriptor(operationId: .setAgentDefinitionBrainSecret, method: .PUT, path: "/v1/agent-definitions/{agent_definition_id}/brain-secret", contractProtocol: 6, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: ["agent_definition_id"], queryParams: [], summary: "Set Agent Definition brain secret")
        case .setCatalogAvailability: return OneSayOperationDescriptor(operationId: .setCatalogAvailability, method: .POST, path: "/v1/catalogs/{catalog_id}/availability", contractProtocol: 3, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: ["catalog_id"], queryParams: [], summary: "Set Catalog Availability")
        case .startAgentCall: return OneSayOperationDescriptor(operationId: .startAgentCall, method: .POST, path: "/v1/agent-calls", contractProtocol: 2, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: [], queryParams: [], summary: "Start an Agent call with a join link")
        case .startDeviceAgentCall: return OneSayOperationDescriptor(operationId: .startDeviceAgentCall, method: .POST, path: "/v1/devices/{device_id}/agent-calls", contractProtocol: 1, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: ["device_id"], queryParams: [], summary: "Start an Agent call from a Device")
        case .stopAgentExecution: return OneSayOperationDescriptor(operationId: .stopAgentExecution, method: .POST, path: "/v1/rooms/{room_id}/agent-executions/{agent_execution_id}/stop", contractProtocol: 1, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: ["room_id", "agent_execution_id"], queryParams: [], summary: "Request Agent execution stop")
        case .stopAgentSandboxSession: return OneSayOperationDescriptor(operationId: .stopAgentSandboxSession, method: .POST, path: "/v1/rooms/{room_id}/agent-sandbox-sessions/{agent_sandbox_session_id}/stop", contractProtocol: 2, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: ["room_id", "agent_sandbox_session_id"], queryParams: [], summary: "Stop Agent sandbox session")
        case .submitMerchantOrder: return OneSayOperationDescriptor(operationId: .submitMerchantOrder, method: .POST, path: "/v1/merchant-orders/{merchant_order_id}/submit", contractProtocol: 3, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: ["merchant_order_id"], queryParams: [], summary: "Submit a Merchant Order")
        case .updateAgentDefinition: return OneSayOperationDescriptor(operationId: .updateAgentDefinition, method: .PUT, path: "/v1/agent-definitions/{agent_definition_id}", contractProtocol: 6, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: ["agent_definition_id"], queryParams: [], summary: "Update an Agent Definition")
        case .updateApplication: return OneSayOperationDescriptor(operationId: .updateApplication, method: .PATCH, path: "/v1/applications/{application_id}", contractProtocol: 1, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: ["application_id"], queryParams: [], summary: "Update an active Application")
        case .updateCurrentUser: return OneSayOperationDescriptor(operationId: .updateCurrentUser, method: .PATCH, path: "/v1/me", contractProtocol: 1, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: [], queryParams: [], summary: "Set or clear the signed-in user's own display name")
        case .updateDevice: return OneSayOperationDescriptor(operationId: .updateDevice, method: .PATCH, path: "/v1/devices/{device_id}", contractProtocol: 1, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: ["device_id"], queryParams: [], summary: "Draft updateDevice")
        case .updateOrganization: return OneSayOperationDescriptor(operationId: .updateOrganization, method: .PATCH, path: "/v1/organizations/{organization_id}", contractProtocol: 1, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: ["organization_id"], queryParams: [], summary: "Draft updateOrganization")
        case .updateProject: return OneSayOperationDescriptor(operationId: .updateProject, method: .PATCH, path: "/v1/projects/{project_id}", contractProtocol: 1, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: ["project_id"], queryParams: [], summary: "Draft updateProject")
        case .updateVoiceWidget: return OneSayOperationDescriptor(operationId: .updateVoiceWidget, method: .PATCH, path: "/v1/voice-widgets/{voice_widget_id}", contractProtocol: 3, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: ["voice_widget_id"], queryParams: [], summary: "Update a Voice Widget")
        case .updateWebhookEndpoint: return OneSayOperationDescriptor(operationId: .updateWebhookEndpoint, method: .PATCH, path: "/v1/webhook-endpoints/{webhook_endpoint_id}", contractProtocol: 6, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: ["webhook_endpoint_id"], queryParams: [], summary: "Update a webhook endpoint")
        case .upgradeOrganizationToEnterprise: return OneSayOperationDescriptor(operationId: .upgradeOrganizationToEnterprise, method: .POST, path: "/v1/organizations/{organization_id}/upgrade", contractProtocol: 1, auth: .bearer, idempotency: .required, hasRequestBody: true, pathParams: ["organization_id"], queryParams: [], summary: "Upgrade an individual Organization to an enterprise Organization")
        case .withdrawAgentCallVisitorContentConsent: return OneSayOperationDescriptor(operationId: .withdrawAgentCallVisitorContentConsent, method: .POST, path: "/v1/agent-calls/{agent_call_link_id}/visitor-consent/withdraw", contractProtocol: 6, auth: .bearer, idempotency: .required, hasRequestBody: false, pathParams: ["agent_call_link_id"], queryParams: [], summary: "Relay visitor content delivery consent withdrawal for an Agent call")
        case .withdrawCallContent: return OneSayOperationDescriptor(operationId: .withdrawCallContent, method: .POST, path: "/v1/rooms/{room_id}/call-content-retention/withdraw", contractProtocol: 3, auth: .bearer, idempotency: .required, hasRequestBody: false, pathParams: ["room_id"], queryParams: [], summary: "Stop keeping call content")
        case .withdrawVisitorContentConsent: return OneSayOperationDescriptor(operationId: .withdrawVisitorContentConsent, method: .POST, path: "/v1/agent-calls/visitor-consent/withdraw", contractProtocol: 6, auth: .anonymous, idempotency: .required, hasRequestBody: true, pathParams: [], queryParams: [], summary: "Withdraw visitor content delivery consent with seat secrets")
        }
    }
}

public enum OneSayOperationRegistry: Sendable {
    public static let all: [OneSayOperationDescriptor] = OneSayOperationId.allCases.map(\.descriptor)
    public static let byId: [OneSayOperationId: OneSayOperationDescriptor] = Dictionary(
        uniqueKeysWithValues: OneSayOperationId.allCases.map { ($0, $0.descriptor) }
    )

    public static func descriptor(for operationId: OneSayOperationId) -> OneSayOperationDescriptor {
        operationId.descriptor
    }

    public static func descriptor(rawOperationId: String) -> OneSayOperationDescriptor? {
        OneSayOperationId(rawValue: rawOperationId)?.descriptor
    }
}
