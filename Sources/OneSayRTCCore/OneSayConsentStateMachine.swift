import Foundation
import OneSayControl

/// Canonical LiveKit participant attribute keys carrying visitor content delivery consent state.
public enum OneSayConsentAttributes: Sendable {
    public static let contentDeliveryKey: String = "onesay.consent.content_delivery"
    public static let epochKey: String = "onesay.consent.epoch"
}

/// Immutable `(state, epoch)` snapshot for visitor conversation content delivery consent.
public struct OneSayVisitorConsentSnapshot: Sendable, Equatable, Hashable {
    public let state: VisitorContentConsentState
    public let epoch: Int64

    public init(state: VisitorContentConsentState, epoch: Int64) {
        self.state = state
        self.epoch = epoch
    }

    /// Parses a valid `(state, epoch)` pair from typed optional fields.
    /// Rejects non-positive epochs (`epoch < 1`).
    public static func parse(
        state: VisitorContentConsentState?,
        epoch: Int64?
    ) -> OneSayVisitorConsentSnapshot? {
        guard let state, let epoch, epoch >= 1 else {
            return nil
        }
        return OneSayVisitorConsentSnapshot(state: state, epoch: epoch)
    }

    /// Parses a valid `(state, epoch)` pair from LiveKit participant attributes.
    public static func parse(attributes: [String: String]) -> OneSayVisitorConsentSnapshot? {
        guard let rawState = attributes[OneSayConsentAttributes.contentDeliveryKey],
              let state = VisitorContentConsentState(rawValue: rawState),
              let rawEpoch = attributes[OneSayConsentAttributes.epochKey],
              let epoch = parsePositiveEpoch(rawEpoch) else {
            return nil
        }
        return OneSayVisitorConsentSnapshot(state: state, epoch: epoch)
    }

    /// Parses consent attributes from a participant JWT's `attributes` claim without
    /// inspecting or validating any wall-clock expiry claim.
    public static func parseFromJWTClaims(_ token: String) -> OneSayVisitorConsentSnapshot? {
        let segments = token.split(separator: ".", omittingEmptySubsequences: false)
        guard segments.count == 3 else { return nil }
        guard let payloadData = decodeBase64URL(String(segments[1])) else { return nil }
        struct PartialTokenAttributes: Decodable {
            let attributes: [String: String]?
        }
        guard let decoded = try? JSONDecoder().decode(PartialTokenAttributes.self, from: payloadData),
              let attributes = decoded.attributes else {
            return nil
        }
        return parse(attributes: attributes)
    }

    private static func parsePositiveEpoch(_ raw: String) -> Int64? {
        let utf8 = raw.utf8
        guard !utf8.isEmpty, utf8.count <= 18 else { return nil }
        guard let first = utf8.first, first >= 0x31 && first <= 0x39 else { return nil }
        for byte in utf8 where byte < 0x30 || byte > 0x39 {
            return nil
        }
        guard let parsed = Int64(raw), parsed >= 1 else { return nil }
        return parsed
    }

    private static func decodeBase64URL(_ segment: String) -> Data? {
        var normalized = segment
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let remainder = normalized.count % 4
        if remainder != 0 {
            normalized.append(String(repeating: "=", count: 4 - remainder))
        }
        return Data(base64Encoded: normalized)
    }
}

/// Pure, deterministic monotonic `(state, epoch)` consent reducer.
/// Never regresses to a lower epoch and allows same-epoch transition strictly toward `.withdrawn`.
public struct OneSayConsentReducer: Sendable, Equatable {
    public private(set) var current: OneSayVisitorConsentSnapshot?

    public init(initial: OneSayVisitorConsentSnapshot? = nil) {
        if let initial, initial.epoch >= 1 {
            self.current = initial
        } else {
            self.current = nil
        }
    }

    public var hasAuthoritativeState: Bool {
        current != nil
    }

    /// Effective state for UI rendering (`denied` before any authoritative server snapshot arrives).
    public var effectiveState: VisitorContentConsentState {
        current?.state ?? .denied
    }

    public var effectiveEpoch: Int64 {
        current?.epoch ?? 0
    }

    /// Attempts to advance state with an incoming snapshot.
    /// Returns `true` if the reducer accepted a new authoritative state/epoch, or `false` if ignored as stale/duplicate.
    @discardableResult
    public mutating func apply(_ incoming: OneSayVisitorConsentSnapshot) -> Bool {
        guard incoming.epoch >= 1 else {
            return false
        }
        guard let existing = current else {
            current = incoming
            return true
        }
        if incoming.epoch > existing.epoch {
            current = incoming
            return true
        }
        if incoming.epoch < existing.epoch {
            return false
        }
        // Same epoch: transition only toward `.withdrawn` from a non-withdrawn state.
        if incoming.state == .withdrawn && existing.state != .withdrawn {
            current = incoming
            return true
        }
        return false
    }

    public mutating func reset() {
        current = nil
    }
}

/// Concurrency-safe actor wrapping `OneSayConsentReducer` with `AsyncStream` observation
/// across HTTP admission/consent responses, JWT claims, and LiveKit participant attributes.
public actor OneSayConsentStateMachine {
    private var reducer: OneSayConsentReducer
    private var continuations: [UUID: AsyncStream<OneSayVisitorConsentSnapshot>.Continuation] = [:]

    public init(initial: OneSayVisitorConsentSnapshot? = nil) {
        self.reducer = OneSayConsentReducer(initial: initial)
    }

    public func currentSnapshot() -> OneSayVisitorConsentSnapshot? {
        reducer.current
    }

    public func effectiveState() -> VisitorContentConsentState {
        reducer.effectiveState
    }

    public func effectiveEpoch() -> Int64 {
        reducer.effectiveEpoch
    }

    /// Applies an authoritative snapshot and broadcasts if the state or epoch advanced.
    @discardableResult
    public func apply(_ incoming: OneSayVisitorConsentSnapshot) -> Bool {
        let changed = reducer.apply(incoming)
        if changed, let latest = reducer.current {
            for continuation in continuations.values {
                continuation.yield(latest)
            }
        }
        return changed
    }

    /// Parses and applies LiveKit participant attributes (`onesay.consent.content_delivery`, `onesay.consent.epoch`).
    @discardableResult
    public func apply(attributes: [String: String]) -> Bool {
        guard let snapshot = OneSayVisitorConsentSnapshot.parse(attributes: attributes) else {
            return false
        }
        return apply(snapshot)
    }

    /// Applies a `VisitorContentConsentResource` returned by Control grant/withdraw endpoints.
    @discardableResult
    public func apply(resource: VisitorContentConsentResource) -> Bool {
        guard let snapshot = OneSayVisitorConsentSnapshot.parse(
            state: resource.state,
            epoch: resource.consentEpoch
        ) else {
            return false
        }
        return apply(snapshot)
    }

    /// Parses and applies consent attributes from a participant JWT's `attributes` claim.
    @discardableResult
    public func apply(jwt: String) -> Bool {
        guard let snapshot = OneSayVisitorConsentSnapshot.parseFromJWTClaims(jwt) else {
            return false
        }
        return apply(snapshot)
    }

    /// Subscribes to monotonic consent updates. Optionally yields the current snapshot immediately.
    public func updates(emitCurrent: Bool = true) -> AsyncStream<OneSayVisitorConsentSnapshot> {
        let id = UUID()
        return AsyncStream { continuation in
            if emitCurrent, let current = reducer.current {
                continuation.yield(current)
            }
            continuations[id] = continuation
            continuation.onTermination = { [weak self] _ in
                Task {
                    await self?.removeContinuation(id: id)
                }
            }
        }
    }

    public func reset() {
        reducer.reset()
    }

    private func removeContinuation(id: UUID) {
        continuations.removeValue(forKey: id)
    }
}
