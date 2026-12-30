import Foundation
import OneSayControl

/// Sink that installs per-participant 32-byte E2EE media keys into LiveKit's key provider
/// and activates the local sender key index after the sender's key is installed.
public protocol OneSayMediaKeySink: Sendable {
    func installMediaKey(_ keyData: Data, participantIdentity: String, keyIndex: Int) async throws
    func activateSenderKeyIndex(_ keyIndex: Int, participantIdentity: String) async throws
}

public extension OneSayMediaKeySink {
    func activateSenderKeyIndex(_ keyIndex: Int, participantIdentity: String) async throws {}
}

/// Selected-mode E2EE media keys for one admitted RTC connection.
///
/// Keys are read once at join (`refresh()`, awaited before the LiveKit connect; a failure fails the join closed)
/// and read again only when one of these happens:
/// - a server-origin rotation notice arrives over LiveKit data (topic `onesay.e2ee.rotate`, no sender participant),
/// - the LiveKit Room reconnects,
/// - LiveKit reports an encryption error or a track from a publisher whose key is unknown (bounded self-heal).
///
/// There is no periodic read, no client-clock expiry and no scheduled key activation. Receiver keys are installed
/// before the local sender key, and the sender key index is activated through the sink right after it.
/// A failed background read keeps installed keys and never disconnects the Room; `failed` is called once per
/// failure episode. Decoded key buffers are wiped as soon as they have been handed to the sink.
public actor OneSayMediaKeyController {
    /// Size of LiveKit's per-participant key ring; a key's index is `key_generation % ringSize`.
    public static let ringSize: Int = 16
    /// LiveKit data topic of server-origin rotation notices.
    public static let rotationTopic: String = "onesay.e2ee.rotate"
    /// One-shot retry delays in seconds; the last value repeats.
    public static let backoffSeconds: [UInt64] = [1, 2, 4, 8, 16, 30]
    /// Retries before a failure episode is reported through `failed`.
    public static let maxBackoffRetries: Int = 5
    /// Largest receiver list accepted in one media-key response.
    public static let maxReceivers: Int = 64
    /// Largest rotation notice payload in bytes.
    public static let maxRotationNoticeBytes: Int = 512
    /// Length of one decoded media key in bytes.
    public static let mediaKeyByteLength: Int = 32

    private static let legacyEpochMilliseconds: Int64 = 30_000
    private static let maxSafeInteger: Int64 = 9_007_199_254_740_991
    private static let noticeReasons: Set<String> = ["member_revoked", "permission_downgraded", "publisher_joined"]

    private enum Trigger: Sendable {
        case notice
        case reconnected
        case selfHeal
        case retry
    }

    private let connectionId: String
    private let roomId: String
    private let connectionGeneration: Int64
    private let read: @Sendable () async throws -> RTCMediaKeysResource
    private let sink: any OneSayMediaKeySink
    private let localIdentity: (@Sendable () -> String?)?
    private let failed: (@Sendable (OneSayError) -> Void)?
    private let sleepNanoseconds: @Sendable (UInt64) async throws -> Void

    private var installedGenerations: [String: Int64] = [:]
    private var installedLegacyEpochs: [String: Set<Int64>] = [:]
    private var knownPeers: Set<String> = []
    private var pendingNoticeTargets: [String: Int64] = [:]
    private var inflight: Task<Bool, Error>?
    private var pendingGeneralRefresh = false
    private var observedResponse = false
    private var hasLocalSender = false
    private var disposed = false
    private var reported = false
    private var consecutiveFailures = 0
    private var noProgressRetries = 0
    private var retryTimer: Task<Void, Never>?
    private var retryTimerToken: UInt64 = 0

    /// Ring slot most recently activated for the local sender, or `nil` before the first sender install.
    public private(set) var activeSenderKeyIndex: Int?

    /// - Parameters:
    ///   - read: one `getRTCMediaKeys` call for this connection.
    ///   - localIdentity: this connection's LiveKit participant identity, used only to ignore notices about itself
    ///     on a subscribe-only connection.
    ///   - failed: called once per failure episode (non-retryable denial or exhausted retries).
    ///   - sleepNanoseconds: one-shot wait used for retry backoff (injectable for tests).
    public init(
        connectionId: String,
        roomId: String,
        connectionGeneration: Int64,
        read: @escaping @Sendable () async throws -> RTCMediaKeysResource,
        sink: any OneSayMediaKeySink,
        localIdentity: (@Sendable () -> String?)? = nil,
        failed: (@Sendable (OneSayError) -> Void)? = nil,
        sleepNanoseconds: @escaping @Sendable (UInt64) async throws -> Void = { try await Task.sleep(nanoseconds: $0) }
    ) {
        self.connectionId = connectionId
        self.roomId = roomId
        self.connectionGeneration = connectionGeneration
        self.read = read
        self.sink = sink
        self.localIdentity = localIdentity
        self.failed = failed
        self.sleepNanoseconds = sleepNanoseconds
    }

    /// Convenience initializer reading keys through `OneSayControlClient.getRTCMediaKeys(connectionId:)`.
    public init(
        control: OneSayControlClient,
        connectionId: String,
        roomId: String,
        connectionGeneration: Int64,
        sink: any OneSayMediaKeySink,
        localIdentity: (@Sendable () -> String?)? = nil,
        failed: (@Sendable (OneSayError) -> Void)? = nil
    ) {
        self.init(
            connectionId: connectionId,
            roomId: roomId,
            connectionGeneration: connectionGeneration,
            read: {
                try await control.getRTCMediaKeys(connectionId: connectionId).value
            },
            sink: sink,
            localIdentity: localIdentity,
            failed: failed
        )
    }

    // MARK: - Public entry points

    /// Reads and installs the current keys. Concurrent callers share one read. Throws on any failure
    /// (an `sdk.rtc_encryption` error for an invalid response); call it before the LiveKit connect.
    public func refresh() async throws {
        let task = try singleFlight()
        let progressed = try await task.value
        guard !disposed else { return }
        consecutiveFailures = 0
        if progressed {
            noProgressRetries = 0
            reported = false
            clearRetryTimer()
        }
        if hasPendingWork() {
            clearPendingWork()
            triggerBackground(.notice)
        }
    }

    /// Handles the payload of a server-origin rotation notice (already filtered with `isServerRotationNotice`).
    /// Anything that is not a valid notice for this Room with a newer key generation is ignored without a read.
    public func onRotationNotice(_ payload: Data) {
        guard !disposed else { return }
        guard let notice = Self.parseRotationNotice(payload, expectedRoomId: roomId) else { return }
        if observedResponse && !hasLocalSender, let local = localIdentity?(), local == notice.publisherIdentity {
            return
        }
        if let installed = installedGenerations[notice.publisherIdentity], installed >= notice.keyGeneration {
            return
        }
        consecutiveFailures = 0
        noProgressRetries = 0
        reported = false
        clearRetryTimer()
        triggerBackground(.notice, noticeTarget: (identity: notice.publisherIdentity, generation: notice.keyGeneration))
    }

    /// Handles a LiveKit encryption error (a failed frame cryptor state or a data decryption failure).
    public func onEncryptionError(participantIdentity: String? = nil) {
        scheduleSelfHeal()
    }

    /// Handles a subscribed remote track; a publisher without an installed key starts a bounded self-heal.
    public func onTrackSubscribed(publisherIdentity: String) {
        guard !disposed, Self.isPublisherIdentity(publisherIdentity) else { return }
        guard !knownPeers.contains(publisherIdentity) else { return }
        scheduleSelfHeal()
    }

    /// Handles a LiveKit Room reconnect.
    public func onReconnected() {
        guard !disposed else { return }
        consecutiveFailures = 0
        noProgressRetries = 0
        reported = false
        clearRetryTimer()
        triggerBackground(.reconnected)
    }

    /// Stops all background work and forgets installed-key bookkeeping (call on Room disconnect).
    public func dispose() {
        disposed = true
        clearPendingWork()
        clearRetryTimer()
        installedGenerations.removeAll()
        installedLegacyEpochs.removeAll()
        knownPeers.removeAll()
    }

    /// LiveKit data filter for rotation notices: no sender participant (LiveKit server `SendData`),
    /// topic `onesay.e2ee.rotate`, and 1...512 payload bytes. `isReliable` is `nil` when the LiveKit
    /// callback does not expose the packet kind; `false` (a lossy packet) is rejected.
    public static func isServerRotationNotice(
        participantPresent: Bool,
        topic: String,
        payload: Data,
        isReliable: Bool? = nil
    ) -> Bool {
        guard !participantPresent,
              isReliable != false,
              topic == rotationTopic,
              !payload.isEmpty,
              payload.count <= maxRotationNoticeBytes else {
            return false
        }
        return true
    }

    // MARK: - Single flight

    private func singleFlight() throws -> Task<Bool, Error> {
        guard !disposed else {
            throw Self.encryptionError("RTC media keys are closed.")
        }
        if let inflight {
            return inflight
        }
        let task = Task<Bool, Error> {
            try await self.runRefreshOnce()
        }
        inflight = task
        return task
    }

    private func runRefreshOnce() async throws -> Bool {
        do {
            let progressed = try await refreshOnce()
            inflight = nil
            return progressed
        } catch {
            inflight = nil
            throw error
        }
    }

    private func refreshOnce() async throws -> Bool {
        let value = try await read()
        if disposed { return false }
        guard value.connectionId == connectionId,
              value.connectionGeneration == connectionGeneration,
              value.mediaEncryption == "e2ee",
              let issuedAt = Self.parseRFC3339Milliseconds(value.issuedAt),
              value.receivers.count <= Self.maxReceivers else {
            throw Self.invalidResponse()
        }
        let generationMode: Bool
        if value.keyModel == "generation" {
            generationMode = true
        } else if value.keyModel == nil {
            generationMode = false
        } else {
            throw Self.invalidResponse()
        }

        var allPlanned: [PlannedMediaKey] = []
        var receivers: [PlannedMediaKey] = []
        var sender: [PlannedMediaKey] = []
        do {
            var seenReceivers: Set<String> = []
            if generationMode {
                for receiver in value.receivers {
                    guard seenReceivers.insert(receiver.publisherIdentity).inserted else {
                        throw Self.encryptionError("RTC media key response contains duplicate receiver identities.")
                    }
                    let planned = try Self.planGeneration(
                        identity: receiver.publisherIdentity,
                        currentKey: receiver.currentKey
                    )
                    allPlanned.append(planned)
                    receivers.append(planned)
                }
                if let senderEntry = value.sender {
                    guard !seenReceivers.contains(senderEntry.publisherIdentity) else {
                        throw Self.encryptionError("RTC media key response sender collides with receiver.")
                    }
                    let planned = try Self.planGeneration(
                        identity: senderEntry.publisherIdentity,
                        currentKey: senderEntry.currentKey
                    )
                    allPlanned.append(planned)
                    sender = [planned]
                }
            } else {
                guard let expiresRaw = value.expiresAt,
                      let windowEnd = Self.parseRFC3339Milliseconds(expiresRaw),
                      windowEnd > issuedAt,
                      windowEnd - issuedAt <= 2 * Self.legacyEpochMilliseconds else {
                    throw Self.invalidResponse()
                }
                for receiver in value.receivers {
                    guard seenReceivers.insert(receiver.publisherIdentity).inserted else {
                        throw Self.encryptionError("RTC media key response contains duplicate receiver identities.")
                    }
                    let planned = try Self.planLegacy(
                        identity: receiver.publisherIdentity,
                        keys: receiver.keys,
                        issuedAt: issuedAt,
                        windowEnd: windowEnd
                    )
                    allPlanned.append(contentsOf: planned)
                    receivers.append(contentsOf: planned)
                }
                if let senderEntry = value.sender {
                    guard !seenReceivers.contains(senderEntry.publisherIdentity) else {
                        throw Self.encryptionError("RTC media key response sender collides with receiver.")
                    }
                    let planned = try Self.planLegacy(
                        identity: senderEntry.publisherIdentity,
                        keys: senderEntry.keys,
                        issuedAt: issuedAt,
                        windowEnd: windowEnd
                    )
                    allPlanned.append(contentsOf: planned)
                    // The current epoch (first entry) is installed last, so it is the activated sender slot.
                    sender = Array(planned.reversed())
                }
            }
        } catch {
            for key in allPlanned {
                key.material.wipe()
            }
            throw error
        }

        defer {
            for key in allPlanned {
                key.material.wipe()
            }
        }

        var progressed = false
        var installedReceivers = 0
        // Receivers first, so the local sender's slot is the last key LiveKit receives in this refresh.
        for key in receivers {
            if disposed {
                key.material.wipe()
                continue
            }
            if isInstalled(key) {
                key.material.wipe()
                knownPeers.insert(key.identity)
                continue
            }
            try await installKey(key)
            recordInstalled(key, isReceiver: true)
            installedReceivers += 1
            progressed = true
        }

        observedResponse = true
        hasLocalSender = !sender.isEmpty
        var installedAny = installedReceivers > 0
        var installedSender: [PlannedMediaKey] = []
        for key in sender {
            if disposed {
                key.material.wipe()
                continue
            }
            let fresh = !isInstalled(key)
            if !fresh && !installedAny {
                key.material.wipe()
                continue
            }
            try await installKey(key)
            installedAny = true
            installedSender.append(key)
            if fresh {
                progressed = true
            }
        }

        // LiveKit's native key provider keeps the sender's active ring slot apart from setKey, so the
        // sender slot is activated once, right after the last sender install of this refresh. The
        // sender's keys count as installed only after activation returns, so a refresh after a failed
        // activation installs and activates again.
        if let lastSenderKey = installedSender.last, !disposed {
            try await activateSender(lastSenderKey)
            if !disposed {
                for key in installedSender {
                    recordInstalled(key, isReceiver: false)
                }
                activeSenderKeyIndex = lastSenderKey.keyIndex
            }
        }
        return progressed
    }

    private func installKey(_ key: PlannedMediaKey) async throws {
        do {
            try await sink.installMediaKey(key.material.bytes, participantIdentity: key.identity, keyIndex: key.keyIndex)
        } catch let error as OneSayError {
            throw error
        } catch let error as CancellationError {
            throw error
        } catch {
            throw Self.encryptionError("RTC media key could not be installed.")
        }
    }

    private func activateSender(_ key: PlannedMediaKey) async throws {
        do {
            try await sink.activateSenderKeyIndex(key.keyIndex, participantIdentity: key.identity)
        } catch let error as OneSayError {
            throw error
        } catch let error as CancellationError {
            throw error
        } catch {
            throw Self.encryptionError("RTC media key index could not be activated.")
        }
    }

    private func isInstalled(_ key: PlannedMediaKey) -> Bool {
        switch key.version {
        case .generation(let generation):
            guard let installed = installedGenerations[key.identity] else { return false }
            return installed >= generation
        case .legacyEpoch(let epoch):
            return installedLegacyEpochs[key.identity]?.contains(epoch) ?? false
        }
    }

    private func recordInstalled(_ key: PlannedMediaKey, isReceiver: Bool) {
        switch key.version {
        case .generation(let generation):
            if Self.isNewer(generation, than: installedGenerations[key.identity]) {
                installedGenerations[key.identity] = generation
            }
        case .legacyEpoch(let epoch):
            var epochs = installedLegacyEpochs[key.identity] ?? []
            epochs.insert(epoch)
            if epochs.count > Self.ringSize {
                let stale = epochs.sorted().prefix(epochs.count - Self.ringSize)
                for value in stale {
                    epochs.remove(value)
                }
            }
            installedLegacyEpochs[key.identity] = epochs
        }
        if isReceiver {
            knownPeers.insert(key.identity)
        }
    }

    // MARK: - Background triggers

    private func triggerBackground(_ trigger: Trigger, noticeTarget: (identity: String, generation: Int64)? = nil) {
        guard !disposed else { return }
        if inflight != nil {
            if let noticeTarget {
                if Self.isNewer(noticeTarget.generation, than: pendingNoticeTargets[noticeTarget.identity]) {
                    pendingNoticeTargets[noticeTarget.identity] = noticeTarget.generation
                }
            } else {
                pendingGeneralRefresh = true
            }
            return
        }
        let task: Task<Bool, Error>
        do {
            task = try singleFlight()
        } catch {
            return
        }
        Task {
            await self.finishBackground(task, trigger: trigger)
        }
    }

    private func finishBackground(_ task: Task<Bool, Error>, trigger: Trigger) async {
        do {
            let progressed = try await task.value
            guard !disposed else { return }
            consecutiveFailures = 0
            if progressed {
                noProgressRetries = 0
                reported = false
                clearRetryTimer()
            } else if trigger == .selfHeal {
                noProgressRetries += 1
            }
            if hasPendingWork() {
                clearPendingWork()
                if progressed || noProgressRetries < Self.maxBackoffRetries {
                    triggerBackground(.notice)
                }
            }
        } catch {
            guard !disposed else { return }
            clearPendingWork()
            if let sdkError = error as? OneSayError, !sdkError.isRetryable {
                reportFailure(error)
                return
            }
            consecutiveFailures += 1
            if consecutiveFailures <= Self.maxBackoffRetries {
                scheduleBackoff(.retry, attempt: consecutiveFailures - 1)
            } else {
                reportFailure(error)
            }
        }
    }

    private func scheduleBackoff(_ trigger: Trigger, attempt: Int) {
        guard !disposed, retryTimer == nil else { return }
        let index = min(max(0, attempt), Self.backoffSeconds.count - 1)
        let waitNanoseconds = Self.backoffSeconds[index] * 1_000_000_000
        retryTimerToken &+= 1
        let token = retryTimerToken
        let oneShotWait = sleepNanoseconds
        // One one-shot wait per failure; nothing repeats on its own.
        retryTimer = Task { [weak self] in
            do {
                try await oneShotWait(waitNanoseconds)
            } catch {
                return
            }
            await self?.retryTimerFired(token: token, trigger: trigger)
        }
    }

    private func retryTimerFired(token: UInt64, trigger: Trigger) {
        guard token == retryTimerToken, retryTimer != nil else { return }
        retryTimer = nil
        guard !disposed else { return }
        triggerBackground(trigger)
    }

    private func clearRetryTimer() {
        retryTimer?.cancel()
        retryTimer = nil
        retryTimerToken &+= 1
    }

    private func scheduleSelfHeal() {
        guard !disposed else { return }
        if inflight != nil {
            if noProgressRetries < Self.maxBackoffRetries && consecutiveFailures < Self.maxBackoffRetries {
                pendingGeneralRefresh = true
            }
            return
        }
        guard retryTimer == nil else { return }
        guard noProgressRetries < Self.maxBackoffRetries, consecutiveFailures < Self.maxBackoffRetries else { return }
        if noProgressRetries == 0 && consecutiveFailures == 0 {
            triggerBackground(.selfHeal)
        } else {
            scheduleBackoff(.selfHeal, attempt: max(noProgressRetries, consecutiveFailures) - 1)
        }
    }

    private func reportFailure(_ error: Error) {
        guard !reported, !disposed else { return }
        reported = true
        let sdkError = (error as? OneSayError) ?? Self.encryptionError("RTC media keys could not be refreshed.")
        failed?(sdkError)
    }

    private func hasPendingWork() -> Bool {
        let localId: String? = (observedResponse && !hasLocalSender) ? localIdentity?() : nil
        for (identity, target) in pendingNoticeTargets {
            if let localId, !localId.isEmpty, identity == localId {
                pendingNoticeTargets.removeValue(forKey: identity)
                continue
            }
            if let installed = installedGenerations[identity], installed >= target {
                pendingNoticeTargets.removeValue(forKey: identity)
            }
        }
        return pendingGeneralRefresh || !pendingNoticeTargets.isEmpty
    }

    private func clearPendingWork() {
        pendingGeneralRefresh = false
        pendingNoticeTargets.removeAll()
    }

    // MARK: - Validation helpers

    private static func isNewer(_ value: Int64, than previous: Int64?) -> Bool {
        guard let previous else { return true }
        return value > previous
    }

    private static func encryptionError(_ message: String) -> OneSayError {
        OneSayError(
            code: .resourceStateInvalid,
            message: message,
            type: "sdk.rtc_encryption",
            isRetryable: false
        )
    }

    private static func invalidResponse() -> OneSayError {
        encryptionError("RTC media key response is invalid.")
    }

    static func isPublisherIdentity(_ value: String) -> Bool {
        let bytes = Array(value.utf8)
        guard bytes.count == 32 else { return false }
        return bytes.allSatisfy { ($0 >= 0x30 && $0 <= 0x39) || ($0 >= 0x61 && $0 <= 0x66) }
    }

    private static func decodeKey(_ encoded: String) -> Data? {
        guard encoded.utf8.count == 44, var decoded = Data(base64Encoded: encoded) else { return nil }
        guard decoded.count == mediaKeyByteLength else {
            decoded.resetBytes(in: 0..<decoded.count)
            return nil
        }
        return decoded
    }

    private static func planGeneration(identity: String, currentKey: RTCMediaKeyGeneration?) throws -> PlannedMediaKey {
        guard isPublisherIdentity(identity),
              let currentKey,
              currentKey.keyGeneration >= 0,
              currentKey.keyGeneration <= maxSafeInteger,
              Int64(currentKey.keyIndex) == currentKey.keyGeneration % Int64(ringSize),
              let material = decodeKey(currentKey.key) else {
            throw invalidResponse()
        }
        return PlannedMediaKey(
            identity: identity,
            version: .generation(currentKey.keyGeneration),
            keyIndex: currentKey.keyIndex,
            material: MediaKeyMaterial(material)
        )
    }

    private static func planLegacy(
        identity: String,
        keys: [RTCMediaKeyEntry]?,
        issuedAt: Int64,
        windowEnd: Int64
    ) throws -> [PlannedMediaKey] {
        guard isPublisherIdentity(identity), let keys, keys.count >= 1, keys.count <= 2 else {
            throw invalidResponse()
        }
        let current = floorDivide(issuedAt, legacyEpochMilliseconds)
        var out: [PlannedMediaKey] = []
        for (position, entry) in keys.enumerated() {
            let material = decodeKey(entry.key).map(MediaKeyMaterial.init)
            var valid = material != nil
                && entry.epoch == current + Int64(position)
                && Int64(entry.keyIndex) == entry.epoch % Int64(ringSize)
            if valid {
                let expectedStart = entry.epoch * legacyEpochMilliseconds
                let startsAt = parseRFC3339Milliseconds(entry.startsAt)
                let endsAt = parseRFC3339Milliseconds(entry.endsAt)
                valid = startsAt == expectedStart
                    && endsAt == expectedStart + legacyEpochMilliseconds
                    && expectedStart < windowEnd
            }
            guard valid, let keyMaterial = material else {
                material?.wipe()
                for planned in out {
                    planned.material.wipe()
                }
                throw invalidResponse()
            }
            out.append(
                PlannedMediaKey(
                    identity: identity,
                    version: .legacyEpoch(entry.epoch),
                    keyIndex: entry.keyIndex,
                    material: keyMaterial
                )
            )
        }
        return out
    }

    private static func floorDivide(_ value: Int64, _ divisor: Int64) -> Int64 {
        let quotient = value / divisor
        return (value % divisor != 0 && value < 0) ? quotient - 1 : quotient
    }

    /// Parses an RFC 3339 timestamp (`YYYY-MM-DDTHH:MM:SS[.fraction](Z|±HH:MM)`) into Unix milliseconds.
    /// Parse only: the result is compared with other server timestamps, never with a local clock.
    static func parseRFC3339Milliseconds(_ text: String) -> Int64? {
        let bytes = Array(text.utf8)
        guard bytes.count >= 20, bytes.count <= 64 else { return nil }
        func number(_ start: Int, _ count: Int) -> Int64? {
            var value: Int64 = 0
            for index in start..<(start + count) {
                let byte = bytes[index]
                guard byte >= 0x30, byte <= 0x39 else { return nil }
                value = value * 10 + Int64(byte - 0x30)
            }
            return value
        }
        guard let year = number(0, 4), bytes[4] == 0x2D,
              let month = number(5, 2), bytes[7] == 0x2D,
              let day = number(8, 2), bytes[10] == 0x54 || bytes[10] == 0x74,
              let hour = number(11, 2), bytes[13] == 0x3A,
              let minute = number(14, 2), bytes[16] == 0x3A,
              let second = number(17, 2) else {
            return nil
        }
        var cursor = 19
        var milliseconds: Int64 = 0
        if bytes[cursor] == 0x2E {
            cursor += 1
            let fractionStart = cursor
            while cursor < bytes.count, bytes[cursor] >= 0x30, bytes[cursor] <= 0x39 {
                cursor += 1
            }
            guard cursor > fractionStart else { return nil }
            var scale: Int64 = 100
            for index in fractionStart..<min(cursor, fractionStart + 3) {
                milliseconds += Int64(bytes[index] - 0x30) * scale
                scale /= 10
            }
        }
        guard cursor < bytes.count else { return nil }
        var offsetSeconds: Int64 = 0
        switch bytes[cursor] {
        case 0x5A, 0x7A:
            cursor += 1
        case 0x2B, 0x2D:
            guard cursor + 6 == bytes.count,
                  let offsetHour = number(cursor + 1, 2),
                  bytes[cursor + 3] == 0x3A,
                  let offsetMinute = number(cursor + 4, 2),
                  offsetHour <= 23,
                  offsetMinute <= 59 else {
                return nil
            }
            let sign: Int64 = bytes[cursor] == 0x2B ? 1 : -1
            offsetSeconds = sign * (offsetHour * 3_600 + offsetMinute * 60)
            cursor += 6
        default:
            return nil
        }
        guard cursor == bytes.count,
              month >= 1, month <= 12,
              day >= 1, day <= daysInMonth(year: year, month: month),
              hour <= 23, minute <= 59, second <= 59 else {
            return nil
        }
        let days = daysFromCivil(year: year, month: month, day: day)
        let seconds = days * 86_400 + hour * 3_600 + minute * 60 + second - offsetSeconds
        return seconds * 1_000 + milliseconds
    }

    private static func daysInMonth(year: Int64, month: Int64) -> Int64 {
        switch month {
        case 2:
            let leap = (year % 4 == 0 && year % 100 != 0) || year % 400 == 0
            return leap ? 29 : 28
        case 4, 6, 9, 11:
            return 30
        default:
            return 31
        }
    }

    /// Days since 1970-01-01 for a proleptic Gregorian civil date.
    private static func daysFromCivil(year: Int64, month: Int64, day: Int64) -> Int64 {
        let shiftedYear = month <= 2 ? year - 1 : year
        let era = (shiftedYear >= 0 ? shiftedYear : shiftedYear - 399) / 400
        let yearOfEra = shiftedYear - era * 400
        let monthFromMarch = (month + 9) % 12
        let dayOfYear = (153 * monthFromMarch + 2) / 5 + day - 1
        let dayOfEra = yearOfEra * 365 + yearOfEra / 4 - yearOfEra / 100 + dayOfYear
        return era * 146_097 + dayOfEra - 719_468
    }

    // MARK: - Rotation notices

    struct RotationNotice: Sendable, Equatable {
        let publisherIdentity: String
        let keyGeneration: Int64
    }

    /// Strictly parses a rotation notice: a JSON object with exactly `v` (integer 1), `room_id` (this Room),
    /// `publisher_identity`, `key_generation` (integer 0...2^53-1) and `reason`. Anything else returns `nil`.
    static func parseRotationNotice(_ payload: Data, expectedRoomId: String) -> RotationNotice? {
        let bytes = [UInt8](payload)
        guard !bytes.isEmpty, bytes.count <= maxRotationNoticeBytes else { return nil }
        var parser = StrictNoticeParser(bytes)
        guard let members = parser.parseFlatObject(),
              members.count == 5,
              case .integer(1)? = members["v"],
              case .string(let noticeRoomId)? = members["room_id"],
              noticeRoomId == expectedRoomId,
              case .string(let publisherIdentity)? = members["publisher_identity"],
              isPublisherIdentity(publisherIdentity),
              case .integer(let keyGeneration)? = members["key_generation"],
              keyGeneration >= 0,
              keyGeneration <= maxSafeInteger,
              case .string(let reason)? = members["reason"],
              noticeReasons.contains(reason) else {
            return nil
        }
        return RotationNotice(publisherIdentity: publisherIdentity, keyGeneration: keyGeneration)
    }
}

/// Decoded key bytes shared by one refresh; wiped after the sink received them or when planning fails.
private final class MediaKeyMaterial {
    private(set) var bytes: Data

    init(_ bytes: Data) {
        self.bytes = bytes
    }

    func wipe() {
        if !bytes.isEmpty {
            bytes.resetBytes(in: 0..<bytes.count)
        }
        bytes = Data()
    }
}

private struct PlannedMediaKey {
    enum Version {
        case generation(Int64)
        case legacyEpoch(Int64)
    }

    let identity: String
    let version: Version
    let keyIndex: Int
    let material: MediaKeyMaterial
}

private enum NoticeScalar {
    case string(String)
    case integer(Int64)
    case other
}

/// Minimal strict JSON reader for one flat rotation notice object: rejects duplicate or empty keys, nested
/// values, fractions, exponents, negative numbers, invalid UTF-8, NUL and unpaired surrogates, and trailing content.
private struct StrictNoticeParser {
    private let bytes: [UInt8]
    private var cursor = 0

    init(_ bytes: [UInt8]) {
        self.bytes = bytes
    }

    mutating func parseFlatObject() -> [String: NoticeScalar]? {
        skipSpace()
        guard take(0x7B) else { return nil }
        var members: [String: NoticeScalar] = [:]
        skipSpace()
        if take(0x7D) {
            skipSpace()
            return cursor == bytes.count ? members : nil
        }
        while true {
            skipSpace()
            guard let key = parseString(), !key.isEmpty, members[key] == nil else { return nil }
            skipSpace()
            guard take(0x3A) else { return nil }
            skipSpace()
            guard let value = parseScalar() else { return nil }
            members[key] = value
            skipSpace()
            if take(0x2C) {
                continue
            }
            if take(0x7D) {
                break
            }
            return nil
        }
        skipSpace()
        return cursor == bytes.count ? members : nil
    }

    private static func isSpace(_ byte: UInt8) -> Bool {
        byte == 0x20 || byte == 0x09 || byte == 0x0A || byte == 0x0D
    }

    private static func endsLiteral(_ byte: UInt8) -> Bool {
        isSpace(byte) || byte == 0x2C || byte == 0x7D || byte == 0x5D
    }

    private mutating func skipSpace() {
        while cursor < bytes.count, Self.isSpace(bytes[cursor]) {
            cursor += 1
        }
    }

    private mutating func take(_ byte: UInt8) -> Bool {
        guard cursor < bytes.count, bytes[cursor] == byte else { return false }
        cursor += 1
        return true
    }

    private mutating func parseScalar() -> NoticeScalar? {
        guard cursor < bytes.count else { return nil }
        if bytes[cursor] == 0x22 {
            guard let text = parseString() else { return nil }
            return .string(text)
        }
        let start = cursor
        while cursor < bytes.count, !Self.endsLiteral(bytes[cursor]) {
            cursor += 1
        }
        let raw = Array(bytes[start..<cursor])
        if raw == Array("true".utf8) || raw == Array("false".utf8) || raw == Array("null".utf8) {
            return .other
        }
        guard let first = raw.first, first >= 0x30, first <= 0x39 else { return nil }
        if first == 0x30 {
            return raw.count == 1 ? .integer(0) : nil
        }
        var value: Int64 = 0
        for byte in raw {
            guard byte >= 0x30, byte <= 0x39 else { return nil }
            let (multiplied, multiplyOverflow) = value.multipliedReportingOverflow(by: 10)
            let (sum, addOverflow) = multiplied.addingReportingOverflow(Int64(byte - 0x30))
            guard !multiplyOverflow, !addOverflow else { return nil }
            value = sum
        }
        return .integer(value)
    }

    private mutating func parseString() -> String? {
        guard take(0x22) else { return nil }
        var out: [UInt8] = []
        while cursor < bytes.count {
            let byte = bytes[cursor]
            cursor += 1
            if byte == 0x22 {
                let text = String(decoding: out, as: UTF8.self)
                // Invalid UTF-8 is repaired by the decoder; a repaired string differs from its input bytes.
                guard Array(text.utf8) == out else { return nil }
                return text
            }
            if byte == 0x5C {
                guard cursor < bytes.count else { return nil }
                let escape = bytes[cursor]
                cursor += 1
                switch escape {
                case 0x22, 0x5C, 0x2F:
                    out.append(escape)
                case 0x62:
                    out.append(0x08)
                case 0x66:
                    out.append(0x0C)
                case 0x6E:
                    out.append(0x0A)
                case 0x72:
                    out.append(0x0D)
                case 0x74:
                    out.append(0x09)
                case 0x75:
                    guard let unit = parseHex4() else { return nil }
                    var scalarValue = unit
                    if unit >= 0xD800 && unit <= 0xDBFF {
                        guard take(0x5C), take(0x75), let low = parseHex4(), low >= 0xDC00, low <= 0xDFFF else {
                            return nil
                        }
                        scalarValue = 0x10000 + ((unit - 0xD800) << 10) + (low - 0xDC00)
                    } else if unit >= 0xDC00 && unit <= 0xDFFF {
                        return nil
                    }
                    guard scalarValue != 0, let scalar = Unicode.Scalar(scalarValue) else { return nil }
                    out.append(contentsOf: Array(String(Character(scalar)).utf8))
                default:
                    return nil
                }
                continue
            }
            guard byte >= 0x20 else { return nil }
            out.append(byte)
        }
        return nil
    }

    private mutating func parseHex4() -> UInt32? {
        guard cursor + 4 <= bytes.count else { return nil }
        var value: UInt32 = 0
        for _ in 0..<4 {
            let byte = bytes[cursor]
            cursor += 1
            let digit: UInt32
            switch byte {
            case 0x30...0x39:
                digit = UInt32(byte - 0x30)
            case 0x41...0x46:
                digit = UInt32(byte - 0x41) + 10
            case 0x61...0x66:
                digit = UInt32(byte - 0x61) + 10
            default:
                return nil
            }
            value = (value << 4) | digit
        }
        return value
    }
}
