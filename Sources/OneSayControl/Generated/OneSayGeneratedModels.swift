// Generated from OneSay canonical specs (SHA-256: 420a29b11204e51c46186cd6f814146ba35c8abce5808ab228c44376cb5c8ca9). DO NOT EDIT.
import Foundation

public enum OneSayJSONValue: Codable, Sendable, Equatable, Hashable {
    case string(String)
    case integer(Int64)
    case number(Double)
    case bool(Bool)
    case array([OneSayJSONValue])
    case object([String: OneSayJSONValue])
    case null

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let value = try? container.decode(Bool.self) {
            self = .bool(value)
        } else if let value = try? container.decode(Int64.self) {
            self = .integer(value)
        } else if let value = try? container.decode(Double.self) {
            self = .number(value)
        } else if let value = try? container.decode(String.self) {
            self = .string(value)
        } else if let value = try? container.decode([OneSayJSONValue].self) {
            self = .array(value)
        } else if let value = try? container.decode([String: OneSayJSONValue].self) {
            self = .object(value)
        } else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Unsupported JSON value")
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .string(let value): try container.encode(value)
        case .integer(let value): try container.encode(value)
        case .number(let value): try container.encode(value)
        case .bool(let value): try container.encode(value)
        case .array(let value): try container.encode(value)
        case .object(let value): try container.encode(value)
        case .null: try container.encodeNil()
        }
    }
}

/// Source schema: VisitorContentConsentResource.properties.state
public enum VisitorContentConsentState: String, Codable, Sendable, CaseIterable, Equatable, Hashable {
    case granted = "granted"
    case denied = "denied"
    case withdrawn = "withdrawn"
}

/// Source schema: ErrorEnvelope.properties.error
public struct OneSayErrorDetail: Codable, Sendable, Equatable {
    public let code: String
    public let message: String
    public let type: String
    public let requestId: String
    public let retryable: Bool
    public let details: [String: OneSayJSONValue]?

    public init(
        code: String,
        message: String,
        type: String,
        requestId: String,
        retryable: Bool,
        details: [String: OneSayJSONValue]? = nil
    ) {
        self.code = code
        self.message = message
        self.type = type
        self.requestId = requestId
        self.retryable = retryable
        self.details = details
    }

    public enum CodingKeys: String, CodingKey, Sendable {
        case code
        case message
        case type
        case requestId = "request_id"
        case retryable
        case details
    }
}

/// Source schema: ErrorEnvelope
public struct OneSayErrorEnvelope: Codable, Sendable, Equatable {
    public let error: OneSayErrorDetail

    public init(
        error: OneSayErrorDetail
    ) {
        self.error = error
    }

    public enum CodingKeys: String, CodingKey, Sendable {
        case error
    }
}

/// Source schema: VisitorContentConsentDecisionInput
public struct VisitorContentConsentDecisionInput: Codable, Sendable, Equatable {
    public let decision: String
    public let noticeVersion: String?

    public init(
        decision: String,
        noticeVersion: String? = nil
    ) {
        self.decision = decision
        self.noticeVersion = noticeVersion
    }

    public enum CodingKeys: String, CodingKey, Sendable {
        case decision
        case noticeVersion = "notice_version"
    }
}

/// Source schema: JoinAgentCallRequest
public struct AgentCallJoinRequest: Codable, Sendable, Equatable {
    public let joinSecret: String
    public let displayName: String
    public let rejoinSecret: String?
    public let visitorContentConsent: VisitorContentConsentDecisionInput?

    public init(
        joinSecret: String,
        displayName: String,
        rejoinSecret: String? = nil,
        visitorContentConsent: VisitorContentConsentDecisionInput? = nil
    ) {
        self.joinSecret = joinSecret
        self.displayName = displayName
        self.rejoinSecret = rejoinSecret
        self.visitorContentConsent = visitorContentConsent
    }

    public enum CodingKeys: String, CodingKey, Sendable {
        case joinSecret = "join_secret"
        case displayName = "display_name"
        case rejoinSecret = "rejoin_secret"
        case visitorContentConsent = "visitor_content_consent"
    }
}

/// Source schema: RTCConnectionMaterial
public struct RTCConnectionMaterial: Codable, Sendable, Equatable {
    public let type: String
    public let serverUrl: String
    public let accessToken: String
    public let expiresAt: String

    public init(
        type: String,
        serverUrl: String,
        accessToken: String,
        expiresAt: String
    ) {
        self.type = type
        self.serverUrl = serverUrl
        self.accessToken = accessToken
        self.expiresAt = expiresAt
    }

    public enum CodingKeys: String, CodingKey, Sendable {
        case type
        case serverUrl = "server_url"
        case accessToken = "access_token"
        case expiresAt = "expires_at"
    }
}

/// Source schema: RTCConnectionCapabilities
public struct RTCConnectionCapabilities: Codable, Sendable, Equatable {
    public let audio: Bool
    public let dataPackets: Bool
    public let dataTracks: Bool
    public let e2ee: Bool

    public init(
        audio: Bool,
        dataPackets: Bool,
        dataTracks: Bool,
        e2ee: Bool
    ) {
        self.audio = audio
        self.dataPackets = dataPackets
        self.dataTracks = dataTracks
        self.e2ee = e2ee
    }

    public enum CodingKeys: String, CodingKey, Sendable {
        case audio
        case dataPackets = "data_packets"
        case dataTracks = "data_tracks"
        case e2ee
    }
}

/// Source schema: RTCPublicationBindingMaterial
public struct RTCPublicationBindingMaterial: Codable, Sendable, Equatable {
    public let type: String
    public let bindHandle: String
    public let expiresAt: String

    public init(
        type: String,
        bindHandle: String,
        expiresAt: String
    ) {
        self.type = type
        self.bindHandle = bindHandle
        self.expiresAt = expiresAt
    }

    public enum CodingKeys: String, CodingKey, Sendable {
        case type
        case bindHandle = "bind_handle"
        case expiresAt = "expires_at"
    }
}

/// Source schema: AgentCallJoinResource.properties.microphone_publication
public struct RTCMicrophonePublication: Codable, Sendable, Equatable {
    public let publicationId: String
    public let bindingMaterial: RTCPublicationBindingMaterial

    public init(
        publicationId: String,
        bindingMaterial: RTCPublicationBindingMaterial
    ) {
        self.publicationId = publicationId
        self.bindingMaterial = bindingMaterial
    }

    public enum CodingKeys: String, CodingKey, Sendable {
        case publicationId = "publication_id"
        case bindingMaterial = "binding_material"
    }
}

/// Source schema: AgentCallJoinResource
public struct AgentCallJoinResource: Codable, Sendable, Equatable {
    public let agentCallLinkId: String
    public let connectionId: String
    public let roomId: String
    public let participantId: String
    public let serviceKind: String
    public let connectionGeneration: Int64
    public let state: String
    public let expiresAt: String
    public let revokedAt: String?
    public let connectionMaterial: RTCConnectionMaterial
    public let capabilities: RTCConnectionCapabilities
    public let microphonePublication: RTCMicrophonePublication
    public let rejoinSecret: String?
    public let contentConsentState: VisitorContentConsentState?
    public let contentConsentEpoch: Int64?

    public init(
        agentCallLinkId: String,
        connectionId: String,
        roomId: String,
        participantId: String,
        serviceKind: String,
        connectionGeneration: Int64,
        state: String,
        expiresAt: String,
        revokedAt: String? = nil,
        connectionMaterial: RTCConnectionMaterial,
        capabilities: RTCConnectionCapabilities,
        microphonePublication: RTCMicrophonePublication,
        rejoinSecret: String? = nil,
        contentConsentState: VisitorContentConsentState? = nil,
        contentConsentEpoch: Int64? = nil
    ) {
        self.agentCallLinkId = agentCallLinkId
        self.connectionId = connectionId
        self.roomId = roomId
        self.participantId = participantId
        self.serviceKind = serviceKind
        self.connectionGeneration = connectionGeneration
        self.state = state
        self.expiresAt = expiresAt
        self.revokedAt = revokedAt
        self.connectionMaterial = connectionMaterial
        self.capabilities = capabilities
        self.microphonePublication = microphonePublication
        self.rejoinSecret = rejoinSecret
        self.contentConsentState = contentConsentState
        self.contentConsentEpoch = contentConsentEpoch
    }

    public enum CodingKeys: String, CodingKey, Sendable {
        case agentCallLinkId = "agent_call_link_id"
        case connectionId = "connection_id"
        case roomId = "room_id"
        case participantId = "participant_id"
        case serviceKind = "service_kind"
        case connectionGeneration = "connection_generation"
        case state
        case expiresAt = "expires_at"
        case revokedAt = "revoked_at"
        case connectionMaterial = "connection_material"
        case capabilities
        case microphonePublication = "microphone_publication"
        case rejoinSecret = "rejoin_secret"
        case contentConsentState = "content_consent_state"
        case contentConsentEpoch = "content_consent_epoch"
    }
}

/// Source schema: AgentCallJoinResponse
public struct AgentCallJoinResponse: Codable, Sendable, Equatable {
    public let data: AgentCallJoinResource

    public init(
        data: AgentCallJoinResource
    ) {
        self.data = data
    }

    public enum CodingKeys: String, CodingKey, Sendable {
        case data
    }
}

/// Source schema: SeatSecretGrantVisitorContentConsentRequest
public struct VisitorConsentRequest: Codable, Sendable, Equatable {
    public let joinSecret: String
    public let rejoinSecret: String
    public let noticeVersion: String?

    public init(
        joinSecret: String,
        rejoinSecret: String,
        noticeVersion: String? = nil
    ) {
        self.joinSecret = joinSecret
        self.rejoinSecret = rejoinSecret
        self.noticeVersion = noticeVersion
    }

    public enum CodingKeys: String, CodingKey, Sendable {
        case joinSecret = "join_secret"
        case rejoinSecret = "rejoin_secret"
        case noticeVersion = "notice_version"
    }
}

/// Source schema: SeatSecretWithdrawVisitorContentConsentRequest
public struct VisitorConsentWithdrawRequest: Codable, Sendable, Equatable {
    public let joinSecret: String
    public let rejoinSecret: String

    public init(
        joinSecret: String,
        rejoinSecret: String
    ) {
        self.joinSecret = joinSecret
        self.rejoinSecret = rejoinSecret
    }

    public enum CodingKeys: String, CodingKey, Sendable {
        case joinSecret = "join_secret"
        case rejoinSecret = "rejoin_secret"
    }
}

/// Source schema: VisitorContentConsentResource
public struct VisitorContentConsentResource: Codable, Sendable, Equatable {
    public let visitorContentConsentId: String
    public let roomId: String
    public let agentCallLinkId: String?
    public let purpose: String
    public let state: VisitorContentConsentState
    public let consentEpoch: Int64
    public let noticeVersion: String?
    public let grantedAt: String?
    public let withdrawnAt: String?
    public let updatedAt: String

    public init(
        visitorContentConsentId: String,
        roomId: String,
        agentCallLinkId: String? = nil,
        purpose: String,
        state: VisitorContentConsentState,
        consentEpoch: Int64,
        noticeVersion: String? = nil,
        grantedAt: String? = nil,
        withdrawnAt: String? = nil,
        updatedAt: String
    ) {
        self.visitorContentConsentId = visitorContentConsentId
        self.roomId = roomId
        self.agentCallLinkId = agentCallLinkId
        self.purpose = purpose
        self.state = state
        self.consentEpoch = consentEpoch
        self.noticeVersion = noticeVersion
        self.grantedAt = grantedAt
        self.withdrawnAt = withdrawnAt
        self.updatedAt = updatedAt
    }

    public enum CodingKeys: String, CodingKey, Sendable {
        case visitorContentConsentId = "visitor_content_consent_id"
        case roomId = "room_id"
        case agentCallLinkId = "agent_call_link_id"
        case purpose
        case state
        case consentEpoch = "consent_epoch"
        case noticeVersion = "notice_version"
        case grantedAt = "granted_at"
        case withdrawnAt = "withdrawn_at"
        case updatedAt = "updated_at"
    }
}

/// Source schema: VisitorContentConsentResponse
public struct VisitorConsentResponse: Codable, Sendable, Equatable {
    public let data: VisitorContentConsentResource

    public init(
        data: VisitorContentConsentResource
    ) {
        self.data = data
    }

    public enum CodingKeys: String, CodingKey, Sendable {
        case data
    }
}

/// Source schema: RtcConnectionCreateInput.properties.agent
public struct RTCConnectionAgentOptions: Codable, Sendable, Equatable {
    public let mode: String

    public init(
        mode: String
    ) {
        self.mode = mode
    }

    public enum CodingKeys: String, CodingKey, Sendable {
        case mode
    }
}

/// Source schema: RtcConnectionCreateInput
public struct RTCConnectionCreateRequest: Codable, Sendable, Equatable {
    public let roomId: String
    public let appSessionId: String
    public let mediaEncryption: String?
    public let microphoneSourceId: String?
    public let agent: RTCConnectionAgentOptions?

    public init(
        roomId: String,
        appSessionId: String,
        mediaEncryption: String? = nil,
        microphoneSourceId: String? = nil,
        agent: RTCConnectionAgentOptions? = nil
    ) {
        self.roomId = roomId
        self.appSessionId = appSessionId
        self.mediaEncryption = mediaEncryption
        self.microphoneSourceId = microphoneSourceId
        self.agent = agent
    }

    public enum CodingKeys: String, CodingKey, Sendable {
        case roomId = "room_id"
        case appSessionId = "app_session_id"
        case mediaEncryption = "media_encryption"
        case microphoneSourceId = "microphone_source_id"
        case agent
    }
}

/// Source schema: RTCConnectionResource
public struct RTCConnectionResource: Codable, Sendable, Equatable {
    public let connectionId: String
    public let roomId: String
    public let participantId: String
    public let appSessionId: String
    public let serviceKind: String
    public let connectionGeneration: Int64
    public let state: String
    public let expiresAt: String
    public let revokedAt: String?

    public init(
        connectionId: String,
        roomId: String,
        participantId: String,
        appSessionId: String,
        serviceKind: String,
        connectionGeneration: Int64,
        state: String,
        expiresAt: String,
        revokedAt: String? = nil
    ) {
        self.connectionId = connectionId
        self.roomId = roomId
        self.participantId = participantId
        self.appSessionId = appSessionId
        self.serviceKind = serviceKind
        self.connectionGeneration = connectionGeneration
        self.state = state
        self.expiresAt = expiresAt
        self.revokedAt = revokedAt
    }

    public enum CodingKeys: String, CodingKey, Sendable {
        case connectionId = "connection_id"
        case roomId = "room_id"
        case participantId = "participant_id"
        case appSessionId = "app_session_id"
        case serviceKind = "service_kind"
        case connectionGeneration = "connection_generation"
        case state
        case expiresAt = "expires_at"
        case revokedAt = "revoked_at"
    }
}

/// Source schema: RTCConnectionResponse
public struct RTCConnectionResponse: Codable, Sendable, Equatable {
    public let data: RTCConnectionResource

    public init(
        data: RTCConnectionResource
    ) {
        self.data = data
    }

    public enum CodingKeys: String, CodingKey, Sendable {
        case data
    }
}

/// Source schema: RTCConnectionAdmissionResource
public struct RTCConnectionAdmissionResource: Codable, Sendable, Equatable {
    public let connectionId: String
    public let roomId: String
    public let participantId: String
    public let appSessionId: String
    public let serviceKind: String
    public let connectionGeneration: Int64
    public let state: String
    public let expiresAt: String
    public let revokedAt: String?
    public let connectionMaterial: RTCConnectionMaterial
    public let capabilities: RTCConnectionCapabilities
    public let microphonePublication: RTCMicrophonePublication?
    public let agentExecutionId: String?

    public init(
        connectionId: String,
        roomId: String,
        participantId: String,
        appSessionId: String,
        serviceKind: String,
        connectionGeneration: Int64,
        state: String,
        expiresAt: String,
        revokedAt: String? = nil,
        connectionMaterial: RTCConnectionMaterial,
        capabilities: RTCConnectionCapabilities,
        microphonePublication: RTCMicrophonePublication? = nil,
        agentExecutionId: String? = nil
    ) {
        self.connectionId = connectionId
        self.roomId = roomId
        self.participantId = participantId
        self.appSessionId = appSessionId
        self.serviceKind = serviceKind
        self.connectionGeneration = connectionGeneration
        self.state = state
        self.expiresAt = expiresAt
        self.revokedAt = revokedAt
        self.connectionMaterial = connectionMaterial
        self.capabilities = capabilities
        self.microphonePublication = microphonePublication
        self.agentExecutionId = agentExecutionId
    }

    public enum CodingKeys: String, CodingKey, Sendable {
        case connectionId = "connection_id"
        case roomId = "room_id"
        case participantId = "participant_id"
        case appSessionId = "app_session_id"
        case serviceKind = "service_kind"
        case connectionGeneration = "connection_generation"
        case state
        case expiresAt = "expires_at"
        case revokedAt = "revoked_at"
        case connectionMaterial = "connection_material"
        case capabilities
        case microphonePublication = "microphone_publication"
        case agentExecutionId = "agent_execution_id"
    }
}

/// Source schema: RTCConnectionAdmissionResponse
public struct RTCConnectionCreateResponse: Codable, Sendable, Equatable {
    public let data: RTCConnectionAdmissionResource

    public init(
        data: RTCConnectionAdmissionResource
    ) {
        self.data = data
    }

    public enum CodingKeys: String, CodingKey, Sendable {
        case data
    }
}

/// Source schema: RTCRoomPreparationAcceptedResource
public struct RTCRoomPreparationAcceptedResource: Codable, Sendable, Equatable {
    public let roomId: String
    public let state: String
    public let retryAfterMs: Int

    public init(
        roomId: String,
        state: String,
        retryAfterMs: Int
    ) {
        self.roomId = roomId
        self.state = state
        self.retryAfterMs = retryAfterMs
    }

    public enum CodingKeys: String, CodingKey, Sendable {
        case roomId = "room_id"
        case state
        case retryAfterMs = "retry_after_ms"
    }
}

/// Source schema: RTCRoomPreparationAcceptedResponse
public struct RTCRoomPreparationAcceptedResponse: Codable, Sendable, Equatable {
    public let data: RTCRoomPreparationAcceptedResource

    public init(
        data: RTCRoomPreparationAcceptedResource
    ) {
        self.data = data
    }

    public enum CodingKeys: String, CodingKey, Sendable {
        case data
    }
}

/// Source schema: RTCPublicationAdmissionResource
public struct RTCPublicationAdmissionResource: Codable, Sendable, Equatable {
    public let publicationId: String
    public let signalId: String
    public let roomId: String
    public let participantId: String
    public let sourceId: String
    public let connectionId: String
    public let connectionGeneration: Int64
    public let publicationGeneration: Int64
    public let profile: String
    public let mediaDirection: String
    public let desiredState: String
    public let state: String
    public let authorityExpiresAt: String
    public let requestedEndAt: String?
    public let startedAt: String?
    public let endedAt: String?
    public let bindingMaterial: RTCPublicationBindingMaterial

    public init(
        publicationId: String,
        signalId: String,
        roomId: String,
        participantId: String,
        sourceId: String,
        connectionId: String,
        connectionGeneration: Int64,
        publicationGeneration: Int64,
        profile: String,
        mediaDirection: String,
        desiredState: String,
        state: String,
        authorityExpiresAt: String,
        requestedEndAt: String? = nil,
        startedAt: String? = nil,
        endedAt: String? = nil,
        bindingMaterial: RTCPublicationBindingMaterial
    ) {
        self.publicationId = publicationId
        self.signalId = signalId
        self.roomId = roomId
        self.participantId = participantId
        self.sourceId = sourceId
        self.connectionId = connectionId
        self.connectionGeneration = connectionGeneration
        self.publicationGeneration = publicationGeneration
        self.profile = profile
        self.mediaDirection = mediaDirection
        self.desiredState = desiredState
        self.state = state
        self.authorityExpiresAt = authorityExpiresAt
        self.requestedEndAt = requestedEndAt
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.bindingMaterial = bindingMaterial
    }

    public enum CodingKeys: String, CodingKey, Sendable {
        case publicationId = "publication_id"
        case signalId = "signal_id"
        case roomId = "room_id"
        case participantId = "participant_id"
        case sourceId = "source_id"
        case connectionId = "connection_id"
        case connectionGeneration = "connection_generation"
        case publicationGeneration = "publication_generation"
        case profile
        case mediaDirection = "media_direction"
        case desiredState = "desired_state"
        case state
        case authorityExpiresAt = "authority_expires_at"
        case requestedEndAt = "requested_end_at"
        case startedAt = "started_at"
        case endedAt = "ended_at"
        case bindingMaterial = "binding_material"
    }
}

/// Source schema: RTCMediaKeyEpoch
public struct RTCMediaKeyEntry: Codable, Sendable, Equatable {
    public let epoch: Int64
    public let keyIndex: Int
    public let startsAt: String
    public let endsAt: String
    public let key: String

    public init(
        epoch: Int64,
        keyIndex: Int,
        startsAt: String,
        endsAt: String,
        key: String
    ) {
        self.epoch = epoch
        self.keyIndex = keyIndex
        self.startsAt = startsAt
        self.endsAt = endsAt
        self.key = key
    }

    public enum CodingKeys: String, CodingKey, Sendable {
        case epoch
        case keyIndex = "key_index"
        case startsAt = "starts_at"
        case endsAt = "ends_at"
        case key
    }
}

/// Source schema: RTCMediaKeyGeneration
public struct RTCMediaKeyGeneration: Codable, Sendable, Equatable {
    public let keyGeneration: Int64
    public let keyIndex: Int
    public let key: String

    public init(
        keyGeneration: Int64,
        keyIndex: Int,
        key: String
    ) {
        self.keyGeneration = keyGeneration
        self.keyIndex = keyIndex
        self.key = key
    }

    public enum CodingKeys: String, CodingKey, Sendable {
        case keyGeneration = "key_generation"
        case keyIndex = "key_index"
        case key
    }
}

/// Source schema: RTCMediaKeySender
public struct RTCMediaKeySender: Codable, Sendable, Equatable {
    public let publisherIdentity: String
    public let keys: [RTCMediaKeyEntry]?
    public let currentKey: RTCMediaKeyGeneration?

    public init(
        publisherIdentity: String,
        keys: [RTCMediaKeyEntry]? = nil,
        currentKey: RTCMediaKeyGeneration? = nil
    ) {
        self.publisherIdentity = publisherIdentity
        self.keys = keys
        self.currentKey = currentKey
    }

    public enum CodingKeys: String, CodingKey, Sendable {
        case publisherIdentity = "publisher_identity"
        case keys
        case currentKey = "current_key"
    }
}

/// Source schema: RTCMediaKeyReceiver
public struct RTCMediaKeyReceiver: Codable, Sendable, Equatable {
    public let publicationId: String?
    public let publisherIdentity: String
    public let keys: [RTCMediaKeyEntry]?
    public let currentKey: RTCMediaKeyGeneration?

    public init(
        publicationId: String? = nil,
        publisherIdentity: String,
        keys: [RTCMediaKeyEntry]? = nil,
        currentKey: RTCMediaKeyGeneration? = nil
    ) {
        self.publicationId = publicationId
        self.publisherIdentity = publisherIdentity
        self.keys = keys
        self.currentKey = currentKey
    }

    public enum CodingKeys: String, CodingKey, Sendable {
        case publicationId = "publication_id"
        case publisherIdentity = "publisher_identity"
        case keys
        case currentKey = "current_key"
    }
}

/// Source schema: RTCMediaKeysResource
public struct RTCMediaKeysResource: Codable, Sendable, Equatable {
    public let connectionId: String
    public let connectionGeneration: Int64
    public let mediaEncryption: String
    public let keyModel: String?
    public let rootVersion: String
    public let issuedAt: String
    public let expiresAt: String?
    public let sender: RTCMediaKeySender?
    public let receivers: [RTCMediaKeyReceiver]

    public init(
        connectionId: String,
        connectionGeneration: Int64,
        mediaEncryption: String,
        keyModel: String? = nil,
        rootVersion: String,
        issuedAt: String,
        expiresAt: String? = nil,
        sender: RTCMediaKeySender? = nil,
        receivers: [RTCMediaKeyReceiver]
    ) {
        self.connectionId = connectionId
        self.connectionGeneration = connectionGeneration
        self.mediaEncryption = mediaEncryption
        self.keyModel = keyModel
        self.rootVersion = rootVersion
        self.issuedAt = issuedAt
        self.expiresAt = expiresAt
        self.sender = sender
        self.receivers = receivers
    }

    public enum CodingKeys: String, CodingKey, Sendable {
        case connectionId = "connection_id"
        case connectionGeneration = "connection_generation"
        case mediaEncryption = "media_encryption"
        case keyModel = "key_model"
        case rootVersion = "root_version"
        case issuedAt = "issued_at"
        case expiresAt = "expires_at"
        case sender
        case receivers
    }
}

/// Source schema: RTCMediaKeysResponse
public struct RTCMediaKeysResponse: Codable, Sendable, Equatable {
    public let data: RTCMediaKeysResource

    public init(
        data: RTCMediaKeysResource
    ) {
        self.data = data
    }

    public enum CodingKeys: String, CodingKey, Sendable {
        case data
    }
}

/// Source schema: StartDeviceAgentCallRequest
public struct DeviceAgentCallStartRequest: Codable, Sendable, Equatable {
    public let agentProfile: String
    public let sourceId: String?

    public init(
        agentProfile: String,
        sourceId: String? = nil
    ) {
        self.agentProfile = agentProfile
        self.sourceId = sourceId
    }

    public enum CodingKeys: String, CodingKey, Sendable {
        case agentProfile = "agent_profile"
        case sourceId = "source_id"
    }
}

/// Source schema: DeviceAgentCallResponse.properties.data
public struct DeviceAgentCallResource: Codable, Sendable, Equatable {
    public let roomId: String
    public let appSessionId: String
    public let connection: RTCConnectionAdmissionResource
    public let publication: RTCPublicationAdmissionResource

    public init(
        roomId: String,
        appSessionId: String,
        connection: RTCConnectionAdmissionResource,
        publication: RTCPublicationAdmissionResource
    ) {
        self.roomId = roomId
        self.appSessionId = appSessionId
        self.connection = connection
        self.publication = publication
    }

    public enum CodingKeys: String, CodingKey, Sendable {
        case roomId = "room_id"
        case appSessionId = "app_session_id"
        case connection
        case publication
    }
}

/// Source schema: DeviceAgentCallResponse
public struct DeviceAgentCallResponse: Codable, Sendable, Equatable {
    public let data: DeviceAgentCallResource

    public init(
        data: DeviceAgentCallResource
    ) {
        self.data = data
    }

    public enum CodingKeys: String, CodingKey, Sendable {
        case data
    }
}

/// Source schema: DeviceAgentCallState
public struct DeviceAgentCallState: Codable, Sendable, Equatable {
    public let id: String
    public let state: String
    public let roomId: String
    public let endReason: String?

    public init(
        id: String,
        state: String,
        roomId: String,
        endReason: String? = nil
    ) {
        self.id = id
        self.state = state
        self.roomId = roomId
        self.endReason = endReason
    }

    public enum CodingKeys: String, CodingKey, Sendable {
        case id
        case state
        case roomId = "room_id"
        case endReason = "end_reason"
    }
}

/// Source schema: DeviceAgentCallListResponse
public struct DeviceAgentCallListResponse: Codable, Sendable, Equatable {
    public let data: [DeviceAgentCallState]

    public init(
        data: [DeviceAgentCallState]
    ) {
        self.data = data
    }

    public enum CodingKeys: String, CodingKey, Sendable {
        case data
    }
}

/// Source schema: DeviceResource
public struct DeviceSummary: Codable, Sendable, Equatable {
    public let id: String
    public let projectId: String
    public let environmentId: String
    public let applicationId: String
    public let name: String
    public let model: String
    public let status: String
    public let firmwareVersion: String
    public let sdkVersion: String
    public let metadata: [String: String]
    public let createdAt: String
    public let updatedAt: String
    public let lastSeenAt: String?
    public let revokedAt: String?
    public let callSetup: [String: OneSayJSONValue]?
    public let lastFirmwareUpdate: [String: OneSayJSONValue]?

    public init(
        id: String,
        projectId: String,
        environmentId: String,
        applicationId: String,
        name: String,
        model: String,
        status: String,
        firmwareVersion: String,
        sdkVersion: String,
        metadata: [String: String],
        createdAt: String,
        updatedAt: String,
        lastSeenAt: String? = nil,
        revokedAt: String? = nil,
        callSetup: [String: OneSayJSONValue]? = nil,
        lastFirmwareUpdate: [String: OneSayJSONValue]? = nil
    ) {
        self.id = id
        self.projectId = projectId
        self.environmentId = environmentId
        self.applicationId = applicationId
        self.name = name
        self.model = model
        self.status = status
        self.firmwareVersion = firmwareVersion
        self.sdkVersion = sdkVersion
        self.metadata = metadata
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.lastSeenAt = lastSeenAt
        self.revokedAt = revokedAt
        self.callSetup = callSetup
        self.lastFirmwareUpdate = lastFirmwareUpdate
    }

    public enum CodingKeys: String, CodingKey, Sendable {
        case id
        case projectId = "project_id"
        case environmentId = "environment_id"
        case applicationId = "application_id"
        case name
        case model
        case status
        case firmwareVersion = "firmware_version"
        case sdkVersion = "sdk_version"
        case metadata
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case lastSeenAt = "last_seen_at"
        case revokedAt = "revoked_at"
        case callSetup = "call_setup"
        case lastFirmwareUpdate = "last_firmware_update"
    }
}

/// Source schema: DevicePageEnvelope
public struct DeviceListResponse: Codable, Sendable, Equatable {
    public let data: [DeviceSummary]
    public let nextCursor: String?
    public let hasMore: Bool

    public init(
        data: [DeviceSummary],
        nextCursor: String? = nil,
        hasMore: Bool
    ) {
        self.data = data
        self.nextCursor = nextCursor
        self.hasMore = hasMore
    }

    public enum CodingKeys: String, CodingKey, Sendable {
        case data
        case nextCursor = "next_cursor"
        case hasMore = "has_more"
    }
}

/// Source schema: MyDeviceSummary
public struct MyDeviceSummary: Codable, Sendable, Equatable {
    public let device: DeviceSummary
    public let organizationId: String
    public let organizationName: String
    public let projectName: String
    public let environmentKind: String
    public let isPersonalWorkspace: Bool
    public let hardwareBoardFamily: String?
    public let hardwareShortId: String?
    public let pairedByUserId: String?
    public let standingDelegationActive: Bool?

    public init(
        device: DeviceSummary,
        organizationId: String,
        organizationName: String,
        projectName: String,
        environmentKind: String,
        isPersonalWorkspace: Bool,
        hardwareBoardFamily: String? = nil,
        hardwareShortId: String? = nil,
        pairedByUserId: String? = nil,
        standingDelegationActive: Bool? = nil
    ) {
        self.device = device
        self.organizationId = organizationId
        self.organizationName = organizationName
        self.projectName = projectName
        self.environmentKind = environmentKind
        self.isPersonalWorkspace = isPersonalWorkspace
        self.hardwareBoardFamily = hardwareBoardFamily
        self.hardwareShortId = hardwareShortId
        self.pairedByUserId = pairedByUserId
        self.standingDelegationActive = standingDelegationActive
    }

    public enum CodingKeys: String, CodingKey, Sendable {
        case device
        case organizationId = "organization_id"
        case organizationName = "organization_name"
        case projectName = "project_name"
        case environmentKind = "environment_kind"
        case isPersonalWorkspace = "is_personal_workspace"
        case hardwareBoardFamily = "hardware_board_family"
        case hardwareShortId = "hardware_short_id"
        case pairedByUserId = "paired_by_user_id"
        case standingDelegationActive = "standing_delegation_active"
    }
}

/// Source schema: MyDeviceListEnvelope
public struct MyDeviceListResponse: Codable, Sendable, Equatable {
    public let data: [MyDeviceSummary]

    public init(
        data: [MyDeviceSummary]
    ) {
        self.data = data
    }

    public enum CodingKeys: String, CodingKey, Sendable {
        case data
    }
}

/// Source schema: ExchangeDeviceProvisioningRequest
public struct DeviceProvisioningExchangeRequest: Codable, Sendable, Equatable {
    public let provisioningCode: String

    public init(
        provisioningCode: String
    ) {
        self.provisioningCode = provisioningCode
    }

    public enum CodingKeys: String, CodingKey, Sendable {
        case provisioningCode = "provisioning_code"
    }
}

/// Source schema: DeviceCredentialMetadata
public struct DeviceCredentialMetadata: Codable, Sendable, Equatable {
    public let id: String
    public let prefix: String
    public let status: String
    public let scopes: [String]
    public let createdAt: String

    public init(
        id: String,
        prefix: String,
        status: String,
        scopes: [String],
        createdAt: String
    ) {
        self.id = id
        self.prefix = prefix
        self.status = status
        self.scopes = scopes
        self.createdAt = createdAt
    }

    public enum CodingKeys: String, CodingKey, Sendable {
        case id
        case prefix
        case status
        case scopes
        case createdAt = "created_at"
    }
}

/// Source schema: DeviceCredentialResource
public struct DeviceCredentialResource: Codable, Sendable, Equatable {
    public let device: DeviceSummary
    public let credential: DeviceCredentialMetadata
    public let deviceSecret: String

    public init(
        device: DeviceSummary,
        credential: DeviceCredentialMetadata,
        deviceSecret: String
    ) {
        self.device = device
        self.credential = credential
        self.deviceSecret = deviceSecret
    }

    public enum CodingKeys: String, CodingKey, Sendable {
        case device
        case credential
        case deviceSecret = "device_secret"
    }
}

/// Source schema: DeviceCredentialEnvelope
public struct DeviceProvisioningExchangeResponse: Codable, Sendable, Equatable {
    public let data: DeviceCredentialResource

    public init(
        data: DeviceCredentialResource
    ) {
        self.data = data
    }

    public enum CodingKeys: String, CodingKey, Sendable {
        case data
    }
}

/// Source schema: DeviceAccessTokenEnvelope.properties.data
public struct DeviceAccessTokenResource: Codable, Sendable, Equatable {
    public let accessToken: String
    public let tokenType: String
    public let expiresAt: String

    public init(
        accessToken: String,
        tokenType: String,
        expiresAt: String
    ) {
        self.accessToken = accessToken
        self.tokenType = tokenType
        self.expiresAt = expiresAt
    }

    public enum CodingKeys: String, CodingKey, Sendable {
        case accessToken = "access_token"
        case tokenType = "token_type"
        case expiresAt = "expires_at"
    }
}

/// Source schema: DeviceAccessTokenEnvelope
public struct DeviceAccessTokenResponse: Codable, Sendable, Equatable {
    public let data: DeviceAccessTokenResource

    public init(
        data: DeviceAccessTokenResource
    ) {
        self.data = data
    }

    public enum CodingKeys: String, CodingKey, Sendable {
        case data
    }
}

/// Source schema: CreateDevicePairingSessionRequest
public struct DevicePairingStartRequest: Codable, Sendable, Equatable {
    public let hardwareId: String
    public let boardFamily: String
    public let model: String
    public let gatewayHost: String?
    public let firmwareVersion: String?
    public let hardwareVariant: String?
    public let applicationType: String?

    public init(
        hardwareId: String,
        boardFamily: String,
        model: String,
        gatewayHost: String? = nil,
        firmwareVersion: String? = nil,
        hardwareVariant: String? = nil,
        applicationType: String? = nil
    ) {
        self.hardwareId = hardwareId
        self.boardFamily = boardFamily
        self.model = model
        self.gatewayHost = gatewayHost
        self.firmwareVersion = firmwareVersion
        self.hardwareVariant = hardwareVariant
        self.applicationType = applicationType
    }

    public enum CodingKeys: String, CodingKey, Sendable {
        case hardwareId = "hardware_id"
        case boardFamily = "board_family"
        case model
        case gatewayHost = "gateway_host"
        case firmwareVersion = "firmware_version"
        case hardwareVariant = "hardware_variant"
        case applicationType = "application_type"
    }
}

/// Source schema: DevicePairingSessionResource
public struct DevicePairingSessionResource: Codable, Sendable, Equatable {
    public let id: String
    public let deviceCode: String
    public let userCode: String
    public let verificationUri: String
    public let verificationUriComplete: String
    public let hardwareShortId: String
    public let expiresIn: Int
    public let interval: Int
    public let expiresAt: String

    public init(
        id: String,
        deviceCode: String,
        userCode: String,
        verificationUri: String,
        verificationUriComplete: String,
        hardwareShortId: String,
        expiresIn: Int,
        interval: Int,
        expiresAt: String
    ) {
        self.id = id
        self.deviceCode = deviceCode
        self.userCode = userCode
        self.verificationUri = verificationUri
        self.verificationUriComplete = verificationUriComplete
        self.hardwareShortId = hardwareShortId
        self.expiresIn = expiresIn
        self.interval = interval
        self.expiresAt = expiresAt
    }

    public enum CodingKeys: String, CodingKey, Sendable {
        case id
        case deviceCode = "device_code"
        case userCode = "user_code"
        case verificationUri = "verification_uri"
        case verificationUriComplete = "verification_uri_complete"
        case hardwareShortId = "hardware_short_id"
        case expiresIn = "expires_in"
        case interval
        case expiresAt = "expires_at"
    }
}

/// Source schema: DevicePairingSessionEnvelope
public struct DevicePairingStartResponse: Codable, Sendable, Equatable {
    public let data: DevicePairingSessionResource

    public init(
        data: DevicePairingSessionResource
    ) {
        self.data = data
    }

    public enum CodingKeys: String, CodingKey, Sendable {
        case data
    }
}

/// Source schema: PollDevicePairingSessionRequest
public struct DevicePairingPollRequest: Codable, Sendable, Equatable {
    public let deviceCode: String

    public init(
        deviceCode: String
    ) {
        self.deviceCode = deviceCode
    }

    public enum CodingKeys: String, CodingKey, Sendable {
        case deviceCode = "device_code"
    }
}

/// Source schema: DevicePairingPollResource
public struct DevicePairingPollResource: Codable, Sendable, Equatable {
    public let status: String
    public let interval: Int
    public let expiresAt: String
    public let deviceId: String?
    public let deviceSecret: String?
    public let controlApiUrl: String?
    public let gatewayHost: String?
    public let environmentId: String?
    public let projectId: String?

    public init(
        status: String,
        interval: Int,
        expiresAt: String,
        deviceId: String? = nil,
        deviceSecret: String? = nil,
        controlApiUrl: String? = nil,
        gatewayHost: String? = nil,
        environmentId: String? = nil,
        projectId: String? = nil
    ) {
        self.status = status
        self.interval = interval
        self.expiresAt = expiresAt
        self.deviceId = deviceId
        self.deviceSecret = deviceSecret
        self.controlApiUrl = controlApiUrl
        self.gatewayHost = gatewayHost
        self.environmentId = environmentId
        self.projectId = projectId
    }

    public enum CodingKeys: String, CodingKey, Sendable {
        case status
        case interval
        case expiresAt = "expires_at"
        case deviceId = "device_id"
        case deviceSecret = "device_secret"
        case controlApiUrl = "control_api_url"
        case gatewayHost = "gateway_host"
        case environmentId = "environment_id"
        case projectId = "project_id"
    }
}

/// Source schema: DevicePairingPollEnvelope
public struct DevicePairingPollResponse: Codable, Sendable, Equatable {
    public let data: DevicePairingPollResource

    public init(
        data: DevicePairingPollResource
    ) {
        self.data = data
    }

    public enum CodingKeys: String, CodingKey, Sendable {
        case data
    }
}

/// Source schema: DevicePairingWorkspaceSummary
public struct DevicePairingWorkspaceSummary: Codable, Sendable, Equatable {
    public let organizationId: String
    public let organizationName: String
    public let isPersonal: Bool
    public let projectId: String
    public let projectName: String
    public let environmentId: String
    public let environmentKind: String

    public init(
        organizationId: String,
        organizationName: String,
        isPersonal: Bool,
        projectId: String,
        projectName: String,
        environmentId: String,
        environmentKind: String
    ) {
        self.organizationId = organizationId
        self.organizationName = organizationName
        self.isPersonal = isPersonal
        self.projectId = projectId
        self.projectName = projectName
        self.environmentId = environmentId
        self.environmentKind = environmentKind
    }

    public enum CodingKeys: String, CodingKey, Sendable {
        case organizationId = "organization_id"
        case organizationName = "organization_name"
        case isPersonal = "is_personal"
        case projectId = "project_id"
        case projectName = "project_name"
        case environmentId = "environment_id"
        case environmentKind = "environment_kind"
    }
}

/// Source schema: DevicePairingLookupResource
public struct DevicePairingLookupResource: Codable, Sendable, Equatable {
    public let sessionId: String
    public let status: String
    public let applicationType: String?
    public let boardFamily: String
    public let hardwareShortId: String
    public let model: String
    public let firmwareVersion: String?
    public let hardwareVariant: String?
    public let ownershipState: String
    public let existingDeviceId: String?
    public let existingProjectId: String?
    public let existingEnvironmentId: String?
    public let expiresAt: String
    public let workspaces: [DevicePairingWorkspaceSummary]

    public init(
        sessionId: String,
        status: String,
        applicationType: String? = nil,
        boardFamily: String,
        hardwareShortId: String,
        model: String,
        firmwareVersion: String? = nil,
        hardwareVariant: String? = nil,
        ownershipState: String,
        existingDeviceId: String? = nil,
        existingProjectId: String? = nil,
        existingEnvironmentId: String? = nil,
        expiresAt: String,
        workspaces: [DevicePairingWorkspaceSummary]
    ) {
        self.sessionId = sessionId
        self.status = status
        self.applicationType = applicationType
        self.boardFamily = boardFamily
        self.hardwareShortId = hardwareShortId
        self.model = model
        self.firmwareVersion = firmwareVersion
        self.hardwareVariant = hardwareVariant
        self.ownershipState = ownershipState
        self.existingDeviceId = existingDeviceId
        self.existingProjectId = existingProjectId
        self.existingEnvironmentId = existingEnvironmentId
        self.expiresAt = expiresAt
        self.workspaces = workspaces
    }

    public enum CodingKeys: String, CodingKey, Sendable {
        case sessionId = "session_id"
        case status
        case applicationType = "application_type"
        case boardFamily = "board_family"
        case hardwareShortId = "hardware_short_id"
        case model
        case firmwareVersion = "firmware_version"
        case hardwareVariant = "hardware_variant"
        case ownershipState = "ownership_state"
        case existingDeviceId = "existing_device_id"
        case existingProjectId = "existing_project_id"
        case existingEnvironmentId = "existing_environment_id"
        case expiresAt = "expires_at"
        case workspaces
    }
}

/// Source schema: DevicePairingLookupEnvelope
public struct DevicePairingLookupResponse: Codable, Sendable, Equatable {
    public let data: DevicePairingLookupResource

    public init(
        data: DevicePairingLookupResource
    ) {
        self.data = data
    }

    public enum CodingKeys: String, CodingKey, Sendable {
        case data
    }
}

/// Source schema: ClaimDevicePairingSessionRequest
public struct DevicePairingConfirmRequest: Codable, Sendable, Equatable {
    public let userCode: String
    public let workspaceMode: String
    public let projectId: String?
    public let environmentId: String?
    public let deviceName: String?
    public let transferConfirmed: Bool?
    public let copyConfiguration: Bool?

    public init(
        userCode: String,
        workspaceMode: String,
        projectId: String? = nil,
        environmentId: String? = nil,
        deviceName: String? = nil,
        transferConfirmed: Bool? = nil,
        copyConfiguration: Bool? = nil
    ) {
        self.userCode = userCode
        self.workspaceMode = workspaceMode
        self.projectId = projectId
        self.environmentId = environmentId
        self.deviceName = deviceName
        self.transferConfirmed = transferConfirmed
        self.copyConfiguration = copyConfiguration
    }

    public enum CodingKeys: String, CodingKey, Sendable {
        case userCode = "user_code"
        case workspaceMode = "workspace_mode"
        case projectId = "project_id"
        case environmentId = "environment_id"
        case deviceName = "device_name"
        case transferConfirmed = "transfer_confirmed"
        case copyConfiguration = "copy_configuration"
    }
}

/// Source schema: DevicePairingClaimResource
public struct DevicePairingClaimResource: Codable, Sendable, Equatable {
    public let sessionId: String
    public let status: String
    public let device: DeviceSummary
    public let organizationId: String
    public let projectId: String
    public let environmentId: String
    public let applicationId: String
    public let sourceId: String?
    public let reusedExistingDevice: Bool
    public let standingConsentRequired: Bool

    public init(
        sessionId: String,
        status: String,
        device: DeviceSummary,
        organizationId: String,
        projectId: String,
        environmentId: String,
        applicationId: String,
        sourceId: String? = nil,
        reusedExistingDevice: Bool,
        standingConsentRequired: Bool
    ) {
        self.sessionId = sessionId
        self.status = status
        self.device = device
        self.organizationId = organizationId
        self.projectId = projectId
        self.environmentId = environmentId
        self.applicationId = applicationId
        self.sourceId = sourceId
        self.reusedExistingDevice = reusedExistingDevice
        self.standingConsentRequired = standingConsentRequired
    }

    public enum CodingKeys: String, CodingKey, Sendable {
        case sessionId = "session_id"
        case status
        case device
        case organizationId = "organization_id"
        case projectId = "project_id"
        case environmentId = "environment_id"
        case applicationId = "application_id"
        case sourceId = "source_id"
        case reusedExistingDevice = "reused_existing_device"
        case standingConsentRequired = "standing_consent_required"
    }
}

/// Source schema: DevicePairingClaimEnvelope
public struct DevicePairingConfirmResponse: Codable, Sendable, Equatable {
    public let data: DevicePairingClaimResource

    public init(
        data: DevicePairingClaimResource
    ) {
        self.data = data
    }

    public enum CodingKeys: String, CodingKey, Sendable {
        case data
    }
}
