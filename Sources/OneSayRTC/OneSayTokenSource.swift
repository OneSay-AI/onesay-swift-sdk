#if canImport(LiveKit)
import Foundation
import LiveKit
import OneSayControl
import OneSayRTCCore

/// Direct upstream `LiveKit.TokenSourceConfigurable` implementation backed by `OneSayTokenSourceCore`.
///
/// Plug this directly into stock `LiveKit.Session(tokenSource:)` or `LiveKit.Room` without wrapping
/// or hiding any upstream LiveKit media, participant, or audio session API.
/// Stock `LiveKit.AudioManager.shared` remains the sole owner of native iOS audio routing.
public final class OneSayTokenSource: TokenSourceConfigurable, Sendable {
    public let core: OneSayTokenSourceCore

    public init(core: OneSayTokenSourceCore) {
        self.core = core
    }

    /// Creates a guest Agent Call Link token source (`POST /v1/agent-calls/join`).
    public convenience init(
        environment: OneSayEnvironment = .production,
        joinSecret: String,
        displayName: String,
        rejoinSecret: String? = nil,
        visitorContentConsent: VisitorContentConsentDecisionInput? = nil,
        protocolDigest: String? = nil,
        idempotencyKey: String? = nil,
        transport: any OneSayHTTPTransport = URLSessionOneSayTransport()
    ) {
        self.init(
            core: OneSayTokenSourceCore(
                mode: .guest(
                    environment: environment,
                    joinSecret: joinSecret,
                    displayName: displayName,
                    rejoinSecret: rejoinSecret,
                    visitorContentConsent: visitorContentConsent,
                    protocolDigest: protocolDigest,
                    idempotencyKey: idempotencyKey
                ),
                transport: transport
            )
        )
    }

    /// Creates an authenticated Room admission token source (`POST /v1/rtc/connections`).
    public convenience init(
        control: OneSayControlClient,
        roomId: String,
        appSessionId: String,
        delegationId: String? = nil,
        mediaEncryption: String? = nil,
        microphoneSourceId: String? = nil,
        agent: RTCConnectionAgentOptions? = nil,
        idempotencyKey: String? = nil
    ) {
        self.init(
            core: OneSayTokenSourceCore(
                mode: .authenticated(
                    control: control,
                    roomId: roomId,
                    appSessionId: appSessionId,
                    delegationId: delegationId,
                    mediaEncryption: mediaEncryption,
                    microphoneSourceId: microphoneSourceId,
                    agent: agent,
                    idempotencyKey: idempotencyKey
                ),
                transport: control.transport
            )
        )
    }

    /// Creates a Device-initiated Agent Call token source (`POST /v1/devices/{deviceId}/agent-calls`).
    public convenience init(
        environment: OneSayEnvironment = .production,
        deviceId: String,
        agentProfile: String = OneSayTokenSourceCore.defaultDeviceAgentProfile,
        sourceId: String? = nil,
        deviceAccessTokenProvider: @escaping OneSayTokenProvider,
        idempotencyKey: String? = nil,
        transport: any OneSayHTTPTransport = URLSessionOneSayTransport()
    ) {
        self.init(
            core: OneSayTokenSourceCore(
                mode: .device(
                    environment: environment,
                    deviceId: deviceId,
                    agentProfile: agentProfile,
                    sourceId: sourceId,
                    deviceAccessTokenProvider: deviceAccessTokenProvider,
                    idempotencyKey: idempotencyKey
                ),
                transport: transport
            )
        )
    }

    /// Conforms directly to upstream `LiveKit.TokenSourceConfigurable`.
    public func fetch(_ options: TokenRequestOptions) async throws -> TokenSourceResponse {
        let response = try await core.fetch(participantNameOverride: options.participantName)
        guard let serverURL = response.serverURL else {
            throw OneSayError.responseInvalid("OneSay admission returned a malformed realtime server URL.")
        }
        return TokenSourceResponse(
            serverURL: serverURL,
            participantToken: response.participantToken,
            participantName: response.participantName ?? options.participantName,
            roomName: response.roomName
        )
    }

    /// Zeroizes all in-memory secrets (`join_secret`, `rejoin_secret`) and cancels in-flight fetches.
    /// Call on hangup and create a fresh `OneSayTokenSource` for the next call.
    public func clearSecrets() async {
        await core.clearSecrets()
    }

    /// Returns the latest non-secret admission metadata (`roomId`, `connectionId`, `consent`, etc.).
    public func lastAdmission() async -> OneSayAdmissionSnapshot? {
        await core.lastAdmission
    }

    /// Grants visitor content delivery consent using this guest token source's in-memory seat secrets.
    public func grantVisitorContentConsent(
        noticeVersion: String? = nil,
        idempotencyKey: String? = nil
    ) async throws -> VisitorContentConsentResource {
        try await core.grantVisitorContentConsent(
            noticeVersion: noticeVersion,
            idempotencyKey: idempotencyKey
        )
    }

    /// Withdraws visitor content delivery consent using this guest token source's in-memory seat secrets.
    public func withdrawVisitorContentConsent(
        idempotencyKey: String? = nil
    ) async throws -> VisitorContentConsentResource {
        try await core.withdrawVisitorContentConsent(idempotencyKey: idempotencyKey)
    }
}
#endif
