#if canImport(LiveKit)
import Foundation
import LiveKit
import OneSayControl
import OneSayRTCCore

/// Non-intrusive `LiveKit.RoomDelegate` observer that reconciles visitor consent state across
/// pre-join admission snapshots and live participant attribute updates (`onesay.consent.content_delivery`,
/// `onesay.consent.epoch`) using `OneSayConsentStateMachine`.
public final class OneSayConsentObserver: NSObject, RoomDelegate, @unchecked Sendable {
    public let stateMachine: OneSayConsentStateMachine
    private let tokenSourceCore: OneSayTokenSourceCore?
    private let lock = NSLock()
    private weak var observedRoom: Room?

    public init(
        stateMachine: OneSayConsentStateMachine = OneSayConsentStateMachine(),
        tokenSourceCore: OneSayTokenSourceCore? = nil
    ) {
        self.stateMachine = stateMachine
        self.tokenSourceCore = tokenSourceCore
        super.init()
    }

    public convenience init(
        stateMachine: OneSayConsentStateMachine = OneSayConsentStateMachine(),
        tokenSource: OneSayTokenSource
    ) {
        self.init(stateMachine: stateMachine, tokenSourceCore: tokenSource.core)
    }

    /// Attaches this observer to a stock `LiveKit.Room` without interfering with other delegates.
    public func attach(to room: Room) {
        lock.withLock {
            observedRoom = room
        }
        room.add(delegate: self)
        syncFromRoomAndAdmission(room)
    }

    /// Detaches this observer from the stock `LiveKit.Room`.
    public func detach(from room: Room) {
        room.remove(delegate: self)
        lock.withLock {
            if observedRoom === room {
                observedRoom = nil
            }
        }
    }

    // MARK: - RoomDelegate

    public func roomDidConnect(_ room: Room) {
        syncFromRoomAndAdmission(room)
    }

    public func roomDidReconnect(_ room: Room) {
        syncFromRoomAndAdmission(room)
    }

    public func room(_ room: Room, didCompleteReconnectWithMode reconnectMode: ReconnectMode) {
        syncFromRoomAndAdmission(room)
    }

    public func room(
        _ room: Room,
        participant: Participant,
        didUpdateAttributes attributes: [String: String]
    ) {
        let isLocalParticipant: Bool
        if participant === room.localParticipant {
            isLocalParticipant = true
        } else if let participantId = participant.identity?.stringValue,
                  let localId = room.localParticipant.identity?.stringValue,
                  !participantId.isEmpty,
                  participantId == localId {
            isLocalParticipant = true
        } else {
            isLocalParticipant = false
        }
        guard isLocalParticipant else {
            return
        }

        // Upstream LiveKit passes only changed keys in `attributes` (`attributesDiff`).
        // Merge the participant's full attribute map with the diff before parsing `(state, epoch)`.
        var mergedAttributes = participant.attributes
        for (key, value) in attributes {
            mergedAttributes[key] = value
        }

        let machine = stateMachine
        Task {
            await machine.apply(attributes: mergedAttributes)
        }
    }

    private func syncFromRoomAndAdmission(_ room: Room) {
        let localAttributes = room.localParticipant.attributes
        let machine = stateMachine
        let core = tokenSourceCore
        Task {
            if let admissionConsent = await core?.lastAdmission?.consent {
                await machine.apply(admissionConsent)
            }
            await machine.apply(attributes: localAttributes)
        }
    }
}
#endif
