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

    /// Upstream `client-sdk-swift >= 2.20.0` applies the current key index to every published sender frame
    /// cryptor at once and stamps it on each sender frame cryptor created later (a track published after
    /// this call), so no OneSay code touches frame cryptors.
    func activateSenderKeyIndex(_ keyIndex: Int, participantIdentity: String) async throws {
        keyProvider.setCurrentKeyIndex(Int32(keyIndex))
    }
}

/// Weak reference to the attached stock `LiveKit.Room`, read only for the local participant identity.
private final class AttachedRoomIdentity: @unchecked Sendable {
    private let lock = NSLock()
    private weak var room: Room?

    func set(_ room: Room?) {
        lock.lock()
        self.room = room
        lock.unlock()
    }

    func localIdentity() -> String? {
        lock.lock()
        let current = room
        lock.unlock()
        return current?.localParticipant.identity?.stringValue
    }
}

/// Opt-in E2EE media keys for one admitted RTC connection on stock `LiveKit.Room`.
///
/// Keys go into stock `LiveKit.BaseKeyProvider` (`sharedKey: false`, `ratchetWindowSize: 0`,
/// `keyDerivationAlgorithm: .hkdf`) through `OneSayMediaKeyController`. HKDF with LiveKit's default ratchet salt
/// derives the same frame key from a media key as the JavaScript, Go, C++, Python, Rust, Android and Flutter SDKs.
/// This object is also a non-intrusive `RoomDelegate`: server-origin rotation notices, E2EE failure states,
/// subscribed tracks, reconnects and the disconnect of the attached Room feed the controller. There is no periodic
/// key read.
///
/// Keep this object strongly referenced (for example in a property next to the Room) for the Room's lifetime:
/// stock `Room` holds its delegates weakly, so a provider that is no longer referenced stops receiving
/// rotation notices, reconnects and E2EE failure states.
///
/// ```swift
/// let keys = OneSayE2EEKeyProvider(control: control, connectionId: connectionId, roomId: roomId,
///                                  connectionGeneration: connectionGeneration)
/// self.keys = keys                  // kept for the Room's lifetime
/// let room = Room(roomOptions: RoomOptions(e2eeOptions: keys.e2eeOptions))
/// keys.attach(to: room)
/// try await keys.refresh()          // join-time keys; a failure fails the join closed
/// try await room.connect(url: serverUrl, token: participantToken)
/// ```
public final class OneSayE2EEKeyProvider: NSObject, RoomDelegate, @unchecked Sendable {
    public let liveKitKeyProvider: BaseKeyProvider
    public let controller: OneSayMediaKeyController
    private let attachedRoom: AttachedRoomIdentity

    /// Upstream LiveKit `E2EEOptions` for `RoomOptions(e2eeOptions:)`: media-only encryption, like the JavaScript
    /// SDK. Upstream marks the `E2EEOptions` type deprecated in favour of `EncryptionOptions`, which also encrypts
    /// data packets and, in upstream's words, requires support from all platforms; not every OneSay participant
    /// decrypts data packets.
    public var e2eeOptions: E2EEOptions {
        E2EEOptions(keyProvider: liveKitKeyProvider)
    }

    /// Upstream LiveKit `EncryptionOptions` for `RoomOptions(encryptionOptions:)`. It also encrypts data packets,
    /// which not every OneSay participant decrypts; use `e2eeOptions`.
    @available(*, deprecated, message: "Use e2eeOptions: EncryptionOptions also encrypts data packets, which not every OneSay participant decrypts.")
    public var encryptionOptions: EncryptionOptions {
        EncryptionOptions(keyProvider: liveKitKeyProvider)
    }

    /// - Parameters:
    ///   - localIdentity: this connection's LiveKit identity; defaults to the attached Room's local participant.
    ///   - failed: called once per failure episode of a background key read; installed keys stay and the
    ///     Room is never disconnected by the SDK.
    public init(
        control: OneSayControlClient,
        connectionId: String,
        roomId: String,
        connectionGeneration: Int64,
        localIdentity: (@Sendable () -> String?)? = nil,
        failed: (@Sendable (OneSayError) -> Void)? = nil
    ) {
        let options = KeyProviderOptions(
            sharedKey: false,
            ratchetWindowSize: 0,
            keyDerivationAlgorithm: .hkdf
        )
        let keyProvider = BaseKeyProvider(options: options)
        let attachedRoom = AttachedRoomIdentity()
        let identitySource: @Sendable () -> String? = localIdentity ?? { attachedRoom.localIdentity() }
        self.liveKitKeyProvider = keyProvider
        self.attachedRoom = attachedRoom
        self.controller = OneSayMediaKeyController(
            control: control,
            connectionId: connectionId,
            roomId: roomId,
            connectionGeneration: connectionGeneration,
            sink: LiveKitBaseKeyProviderSink(keyProvider: keyProvider),
            localIdentity: identitySource,
            failed: failed
        )
        super.init()
    }

    /// Reads and installs the join-time keys. Await it before `Room.connect`; a thrown error must fail the join.
    public func refresh() async throws {
        try await controller.refresh()
    }

    /// Adds this object as a delegate of a stock `LiveKit.Room` without interfering with other delegates.
    public func attach(to room: Room) {
        attachedRoom.set(room)
        room.add(delegate: self)
    }

    /// Removes this object from the Room's delegates and stops all key work.
    public func detach(from room: Room) {
        room.remove(delegate: self)
        attachedRoom.set(nil)
        let controller = self.controller
        Task {
            await controller.dispose()
        }
    }

    // MARK: - RoomDelegate

    /// Server-origin rotation notices: LiveKit server `SendData` arrives with no sender participant
    /// (`client-sdk-swift >= 2.20.0` attributes data to the server-stamped sender identity). This callback does
    /// not expose the packet kind, so the reliable-channel check is not available here; the other checks apply.
    public func room(
        _ room: Room,
        participant: RemoteParticipant?,
        didReceiveData data: Data,
        forTopic topic: String,
        encryptionType: EncryptionType
    ) {
        guard OneSayMediaKeyController.isServerRotationNotice(
            participantPresent: participant != nil,
            topic: topic,
            payload: data
        ) else {
            return
        }
        let controller = self.controller
        let payload = Data(data)
        Task {
            await controller.onRotationNotice(payload)
        }
    }

    public func room(_ room: Room, trackPublication: TrackPublication, didUpdateE2EEState state: E2EEState) {
        switch state {
        case .missing_key, .encryption_failed, .decryption_failed, .internal_error:
            let controller = self.controller
            Task {
                await controller.onEncryptionError(participantIdentity: nil)
            }
        default:
            return
        }
    }

    public func room(_ room: Room, didFailToDecryptDataWithEror error: LiveKitError) {
        let controller = self.controller
        Task {
            await controller.onEncryptionError(participantIdentity: nil)
        }
    }

    public func room(_ room: Room, participant: RemoteParticipant, didSubscribeTrack publication: RemoteTrackPublication) {
        guard let identity = participant.identity?.stringValue else { return }
        let controller = self.controller
        Task {
            await controller.onTrackSubscribed(publisherIdentity: identity)
        }
    }

    /// Upstream `client-sdk-swift >= 2.20.0` reports every completed reconnect, quick (resume) and full, here;
    /// `roomDidReconnect(_:)` is not called for a quick reconnect. A reconnect that ended in a disconnect also
    /// clears the reconnect mode, so the key read runs only when the Room is connected again.
    public func room(_ room: Room, didCompleteReconnectWithMode reconnectMode: ReconnectMode) {
        guard room.connectionState == .connected else { return }
        let controller = self.controller
        Task {
            await controller.onReconnected()
        }
    }

    public func room(_ room: Room, didDisconnectWithError error: LiveKitError?) {
        attachedRoom.set(nil)
        let controller = self.controller
        Task {
            await controller.dispose()
        }
    }
}
#endif
