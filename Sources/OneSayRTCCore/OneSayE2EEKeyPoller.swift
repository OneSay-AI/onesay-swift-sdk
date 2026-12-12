import Foundation
import OneSayControl

/// Sink that installs per-participant 32-byte E2EE media keys into LiveKit's key provider
/// and activates the current local sender key index when an epoch becomes active.
public protocol OneSayMediaKeySink: Sendable {
    func installMediaKey(_ keyData: Data, participantIdentity: String, keyIndex: Int) async throws
    func activateSenderKeyIndex(_ keyIndex: Int, participantIdentity: String) async throws
}

public extension OneSayMediaKeySink {
    func activateSenderKeyIndex(_ keyIndex: Int, participantIdentity: String) async throws {}
}

/// Non-fatal polling error reported to observers while existing installed keys remain active.
public struct OneSayE2EEKeyPollErrorEvent: Sendable, Equatable {
    public let error: OneSayError
    /// Always `true`: transient polling errors retain existing keys and NEVER drop the active call.
    public let retainedExistingKeys: Bool

    public init(error: OneSayError, retainedExistingKeys: Bool = true) {
        self.error = error
        self.retainedExistingKeys = retainedExistingKeys
    }
}

/// Opt-in 15-second E2EE media-key poller (`GET /v1/rtc/connections/{id}/media-keys`).
///
/// Key installation semantics:
/// - Installs receiver keys first so decryption is ready before sender rotation.
/// - Stages all sender epochs in the 16-slot keyring (`keyIndex == epoch % 16`), but activates ONLY
///   the currently active sender key (`startsAt <= now`, with clock-skew fallback to the earliest
///   epoch only on initial activation). Future sender epochs (`startsAt > now`) are scheduled for
///   activation at their `startsAt` boundary without premature switch-over.
/// - Zeroizes temporary decoded key buffers immediately after passing them to the sink.
/// - Transient HTTP / 429 / network failures retain existing installed keys and NEVER drop the call.
public actor OneSayE2EEKeyPoller {
    public static let defaultPollIntervalSeconds: TimeInterval = 15.0
    public static let mediaKeyByteLength: Int = 32
    public static let keyringSize: Int = 16

    private struct InstalledKeyID: Hashable, Sendable {
        let identity: String
        let epoch: Int64
    }

    private struct ValidatedEntry: Sendable {
        let identity: String
        let epoch: Int64
        let keyIndex: Int
        let startsAtDate: Date
        let encodedKey: String
    }

    private let connectionId: String
    private let connectionGeneration: Int64
    private let pollIntervalSeconds: TimeInterval
    private let fetchKeys: @Sendable () async throws -> RTCMediaKeysResource
    private let sink: any OneSayMediaKeySink
    private let onError: (@Sendable (OneSayE2EEKeyPollErrorEvent) -> Void)?
    private let sleepNanoseconds: @Sendable (UInt64) async throws -> Void
    private let now: @Sendable () -> Date

    private var installedKeys: Set<InstalledKeyID> = []
    private var pollTask: Task<Void, Never>?
    private var pendingActivationTask: Task<Void, Never>?
    private var pendingActivationEpoch: Int64?
    private var stopped: Bool = false

    public private(set) var consecutiveFailureCount: Int = 0
    public private(set) var successfulPollCount: Int = 0
    public private(set) var activeSenderEpoch: Int64?
    public private(set) var activeSenderKeyIndex: Int?

    public init(
        connectionId: String,
        connectionGeneration: Int64,
        fetchKeys: @escaping @Sendable () async throws -> RTCMediaKeysResource,
        sink: any OneSayMediaKeySink,
        pollIntervalSeconds: TimeInterval = OneSayE2EEKeyPoller.defaultPollIntervalSeconds,
        onError: (@Sendable (OneSayE2EEKeyPollErrorEvent) -> Void)? = nil,
        sleepNanoseconds: @escaping @Sendable (UInt64) async throws -> Void = { try await Task.sleep(nanoseconds: $0) },
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.connectionId = connectionId
        self.connectionGeneration = connectionGeneration
        self.fetchKeys = fetchKeys
        self.sink = sink
        self.pollIntervalSeconds = max(pollIntervalSeconds, 0.05)
        self.onError = onError
        self.sleepNanoseconds = sleepNanoseconds
        self.now = now
    }

    /// Convenience initializer wired directly to `OneSayControlClient.getRTCMediaKeys(connectionId:)`.
    public init(
        control: OneSayControlClient,
        connectionId: String,
        connectionGeneration: Int64,
        sink: any OneSayMediaKeySink,
        pollIntervalSeconds: TimeInterval = OneSayE2EEKeyPoller.defaultPollIntervalSeconds,
        onError: (@Sendable (OneSayE2EEKeyPollErrorEvent) -> Void)? = nil
    ) {
        self.init(
            connectionId: connectionId,
            connectionGeneration: connectionGeneration,
            fetchKeys: {
                try await control.getRTCMediaKeys(connectionId: connectionId).value
            },
            sink: sink,
            pollIntervalSeconds: pollIntervalSeconds,
            onError: onError
        )
    }

    /// Count of distinct `(participantIdentity, epoch)` keys currently installed in the sink.
    public var installedKeyCount: Int {
        installedKeys.count
    }

    /// Performs a single media-key fetch and installs any newly issued sender/receiver epoch keys.
    /// On failure, retains all previously installed keys, notifies `onError`, and returns `false`.
    @discardableResult
    public func refreshOnce() async -> Bool {
        guard !stopped else { return false }
        do {
            let resource = try await fetchKeys()
            guard !stopped else { return false }
            try await applyResource(resource)
            consecutiveFailureCount = 0
            successfulPollCount += 1
            return true
        } catch {
            guard !stopped else { return false }
            consecutiveFailureCount += 1
            let oneSayError = (error as? OneSayError)
                ?? OneSayError.networkUnavailable(
                    "E2EE media key refresh failed: \(error.localizedDescription)",
                    isRetryable: true
                )
            onError?(OneSayE2EEKeyPollErrorEvent(error: oneSayError, retainedExistingKeys: true))
            return false
        }
    }

    /// Starts periodic polling every `pollIntervalSeconds` (default 15 s).
    public func start(immediateRefresh: Bool = true) {
        guard !stopped, pollTask == nil else { return }
        let intervalNs = UInt64((pollIntervalSeconds * 1_000_000_000.0).rounded())
        let sleepFn = self.sleepNanoseconds
        pollTask = Task { [weak self] in
            if immediateRefresh {
                _ = await self?.refreshOnce()
            }
            while !Task.isCancelled {
                do {
                    try await sleepFn(intervalNs)
                } catch {
                    break
                }
                guard let self, !Task.isCancelled else { break }
                let isStopped = await self.isStopped
                if isStopped { break }
                _ = await self.refreshOnce()
            }
        }
    }

    /// Stops periodic polling, cancels any pending sender rotation timer, and clears internal state.
    public func stop() {
        stopped = true
        pollTask?.cancel()
        pollTask = nil
        pendingActivationTask?.cancel()
        pendingActivationTask = nil
        pendingActivationEpoch = nil
        activeSenderEpoch = nil
        activeSenderKeyIndex = nil
        installedKeys.removeAll()
    }

    private var isStopped: Bool {
        stopped
    }

    private func applyResource(_ resource: RTCMediaKeysResource) async throws {
        guard resource.connectionId == connectionId,
              resource.connectionGeneration == connectionGeneration,
              resource.mediaEncryption == "e2ee" else {
            throw OneSayError.responseInvalid(
                "RTC media key response does not match the active E2EE connection.",
                type: "sdk.rtc_encryption"
            )
        }

        // Validate every receiver and sender entry up front before mutating the keyring.
        var validatedReceivers: [ValidatedEntry] = []
        for receiver in resource.receivers {
            let entries = try validateEntries(receiver.keys ?? [], identity: receiver.publisherIdentity)
            validatedReceivers.append(contentsOf: entries)
        }

        var validatedSender: [ValidatedEntry] = []
        if let sender = resource.sender {
            validatedSender = try validateEntries(sender.keys ?? [], identity: sender.publisherIdentity)
                .sorted { $0.epoch < $1.epoch }
        }

        // 1. Install receiver keys first so decryption is ready before any sender rotation.
        for entry in validatedReceivers {
            try await installIfNeeded(entry)
        }

        // 2. Stage all sender keys in the keyring, activate only the current active epoch,
        //    and schedule activation for the next future epoch without premature switching.
        guard !validatedSender.isEmpty else {
            return
        }

        for entry in validatedSender {
            try await installIfNeeded(entry)
        }

        let currentTime = now()
        let eligibleEntries = validatedSender.filter { $0.startsAtDate <= currentTime }
        let chosenActive: ValidatedEntry?
        if let latestEligible = eligibleEntries.last {
            chosenActive = latestEligible
        } else if activeSenderEpoch == nil {
            // Clock-skew fallback on initial bootstrap: activate earliest staged key so local audio can send.
            chosenActive = validatedSender.first
        } else {
            chosenActive = nil
        }

        if let active = chosenActive,
           activeSenderEpoch == nil || active.epoch > (activeSenderEpoch ?? Int64.min) {
            try await sink.activateSenderKeyIndex(active.keyIndex, participantIdentity: active.identity)
            activeSenderEpoch = active.epoch
            activeSenderKeyIndex = active.keyIndex
        }

        let nextFuture = validatedSender.first { entry in
            entry.startsAtDate > currentTime && entry.epoch > (activeSenderEpoch ?? Int64.min)
        }
        if let nextEntry = nextFuture {
            scheduleSenderActivation(nextEntry, from: currentTime)
        } else {
            pendingActivationTask?.cancel()
            pendingActivationTask = nil
            pendingActivationEpoch = nil
        }
    }

    private func scheduleSenderActivation(_ nextEntry: ValidatedEntry, from currentTime: Date) {
        if pendingActivationEpoch == nextEntry.epoch, pendingActivationTask != nil {
            return
        }
        pendingActivationTask?.cancel()
        pendingActivationEpoch = nextEntry.epoch

        let delaySeconds = max(nextEntry.startsAtDate.timeIntervalSince(currentTime), 0.0)
        let boundedSeconds = min(delaySeconds, 3_600.0)
        let rotationDelayNs = UInt64((boundedSeconds * 1_000_000_000.0).rounded())
        let sleepFn = self.sleepNanoseconds
        let nextEpoch = nextEntry.epoch
        let nextKeyIndex = nextEntry.keyIndex
        let identity = nextEntry.identity

        pendingActivationTask = Task { [weak self] in
            do {
                if rotationDelayNs > 0 {
                    try await sleepFn(rotationDelayNs)
                }
            } catch {
                return
            }
            guard let self, !Task.isCancelled else { return }
            await self.activateScheduledSenderKey(
                epoch: nextEpoch,
                keyIndex: nextKeyIndex,
                identity: identity
            )
        }
    }

    private func activateScheduledSenderKey(epoch: Int64, keyIndex: Int, identity: String) async {
        guard !stopped else { return }
        guard installedKeys.contains(InstalledKeyID(identity: identity, epoch: epoch)) else { return }
        guard activeSenderEpoch == nil || epoch > (activeSenderEpoch ?? Int64.min) else { return }
        do {
            try await sink.activateSenderKeyIndex(keyIndex, participantIdentity: identity)
            activeSenderEpoch = epoch
            activeSenderKeyIndex = keyIndex
            if pendingActivationEpoch == epoch {
                pendingActivationEpoch = nil
                pendingActivationTask = nil
            }
        } catch {
            guard !stopped else { return }
            let oneSayError = (error as? OneSayError)
                ?? OneSayError.responseInvalid(
                    "Failed to activate scheduled E2EE sender key index \(keyIndex): \(error.localizedDescription)",
                    type: "sdk.rtc_encryption"
                )
            onError?(OneSayE2EEKeyPollErrorEvent(error: oneSayError, retainedExistingKeys: true))
        }
    }

    private func validateEntries(
        _ entries: [RTCMediaKeyEntry],
        identity: String
    ) throws -> [ValidatedEntry] {
        guard !identity.isEmpty else {
            throw OneSayError.responseInvalid(
                "RTC media key publisher identity must not be empty.",
                type: "sdk.rtc_encryption"
            )
        }
        var validated: [ValidatedEntry] = []
        validated.reserveCapacity(entries.count)
        for entry in entries {
            guard entry.epoch >= 0 else {
                throw OneSayError.responseInvalid(
                    "RTC media key epoch \(entry.epoch) must be non-negative.",
                    type: "sdk.rtc_encryption"
                )
            }
            guard entry.keyIndex >= 0, entry.keyIndex < Self.keyringSize else {
                throw OneSayError.responseInvalid(
                    "RTC media key index \(entry.keyIndex) is outside 0..<\(Self.keyringSize).",
                    type: "sdk.rtc_encryption"
                )
            }
            let expectedIndex = Int(entry.epoch % Int64(Self.keyringSize))
            guard entry.keyIndex == expectedIndex else {
                throw OneSayError.responseInvalid(
                    "RTC media key index \(entry.keyIndex) does not match epoch % \(Self.keyringSize) (\(expectedIndex)).",
                    type: "sdk.rtc_encryption"
                )
            }
            guard let startsAtDate = Self.parseISO8601Date(entry.startsAt),
                  let endsAtDate = Self.parseISO8601Date(entry.endsAt),
                  endsAtDate > startsAtDate else {
                throw OneSayError.responseInvalid(
                    "RTC media key entry has an invalid starts_at / ends_at schedule window.",
                    type: "sdk.rtc_encryption"
                )
            }
            guard var decoded = Data(base64Encoded: entry.key) else {
                throw OneSayError.responseInvalid(
                    "RTC media key material is not valid Base64.",
                    type: "sdk.rtc_encryption"
                )
            }
            let byteCount = decoded.count
            Self.zeroize(&decoded)
            guard byteCount == Self.mediaKeyByteLength else {
                throw OneSayError.responseInvalid(
                    "RTC media key material must decode to \(Self.mediaKeyByteLength) bytes.",
                    type: "sdk.rtc_encryption"
                )
            }
            validated.append(
                ValidatedEntry(
                    identity: identity,
                    epoch: entry.epoch,
                    keyIndex: entry.keyIndex,
                    startsAtDate: startsAtDate,
                    encodedKey: entry.key
                )
            )
        }
        return validated
    }

    private func installIfNeeded(_ entry: ValidatedEntry) async throws {
        let keyID = InstalledKeyID(identity: entry.identity, epoch: entry.epoch)
        if installedKeys.contains(keyID) {
            return
        }
        guard var keyData = Data(base64Encoded: entry.encodedKey),
              keyData.count == Self.mediaKeyByteLength else {
            throw OneSayError.responseInvalid(
                "RTC media key material must decode to \(Self.mediaKeyByteLength) bytes.",
                type: "sdk.rtc_encryption"
            )
        }
        defer {
            Self.zeroize(&keyData)
        }
        try await sink.installMediaKey(keyData, participantIdentity: entry.identity, keyIndex: entry.keyIndex)
        installedKeys.insert(keyID)
    }

    private static func parseISO8601Date(_ raw: String) -> Date? {
        let withFractional = ISO8601DateFormatter()
        withFractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let parsed = withFractional.date(from: raw) {
            return parsed
        }
        let standard = ISO8601DateFormatter()
        standard.formatOptions = [.withInternetDateTime]
        return standard.date(from: raw)
    }

    private static func zeroize(_ data: inout Data) {
        if !data.isEmpty {
            data.resetBytes(in: 0..<data.count)
        }
        data.removeAll(keepingCapacity: false)
    }
}
