#if canImport(LiveKit)
import Foundation
import LiveKit
import OneSayControl
import OneSayRTCCore

private final class LiveKitBaseKeyProviderSink: OneSayMediaKeySink, @unchecked Sendable {
    let keyProvider: BaseKeyProvider

    init(keyProvider: BaseKeyProvider) {
        self.keyProvider = keyProvider
    }

    func installMediaKey(_ keyData: Data, participantIdentity: String, keyIndex: Int) async throws {
        keyProvider.setKey(
            keyData: keyData,
            participantId: participantIdentity,
            index: Int32(keyIndex)
        )
    }

    func activateSenderKeyIndex(_ keyIndex: Int, participantIdentity: String) async throws {
        keyProvider.setCurrentKeyIndex(Int32(keyIndex))
    }
}

/// Opt-in E2EE key provider bridging `OneSayE2EEKeyPoller` directly into stock `LiveKit.BaseKeyProvider`
/// (`sharedKey: false`, `ratchetWindowSize: 0`, `keyDerivationAlgorithm: .hkdf`).
///
/// Pass `encryptionOptions` into stock `LiveKit.RoomOptions(encryptionOptions: provider.encryptionOptions)`
/// before connecting. Transient media-key polling errors retain existing installed keys and never drop the call.
public final class OneSayE2EEKeyProvider: @unchecked Sendable {
    public let liveKitKeyProvider: BaseKeyProvider
    public let poller: OneSayE2EEKeyPoller

    /// Upstream LiveKit `EncryptionOptions` (`client-sdk-swift >= 2.16.0`) for `RoomOptions(encryptionOptions:)`.
    public var encryptionOptions: EncryptionOptions {
        EncryptionOptions(keyProvider: liveKitKeyProvider)
    }

    public init(
        control: OneSayControlClient,
        connectionId: String,
        connectionGeneration: Int64,
        pollIntervalSeconds: TimeInterval = OneSayE2EEKeyPoller.defaultPollIntervalSeconds,
        onError: (@Sendable (OneSayE2EEKeyPollErrorEvent) -> Void)? = nil
    ) {
        let options = KeyProviderOptions(
            sharedKey: false,
            ratchetWindowSize: 0,
            keyDerivationAlgorithm: .hkdf
        )
        let keyProvider = BaseKeyProvider(options: options)
        let sink = LiveKitBaseKeyProviderSink(keyProvider: keyProvider)
        self.liveKitKeyProvider = keyProvider
        self.poller = OneSayE2EEKeyPoller(
            control: control,
            connectionId: connectionId,
            connectionGeneration: connectionGeneration,
            sink: sink,
            pollIntervalSeconds: pollIntervalSeconds,
            onError: onError
        )
    }

    /// Starts the 15-second media key polling loop.
    public func start(immediateRefresh: Bool = true) async {
        await poller.start(immediateRefresh: immediateRefresh)
    }

    /// Stops the media key polling loop cleanly after Room disconnect.
    public func stop() async {
        await poller.stop()
    }
}
#endif
