<picture><source media="(prefers-color-scheme: dark) and (max-width: 600px)" srcset="assets/banner-dark-640.png"><source media="(prefers-color-scheme: light) and (max-width: 600px)" srcset="assets/banner-light-640.png"><source media="(prefers-color-scheme: dark)" srcset="assets/banner-dark-1280.png"><img alt="OneSay Swift SDK: realtime voice for iOS and Apple apps" src="assets/banner-light-1280.png" width="100%"></picture>

# OneSay Swift SDK

Add OneSay realtime voice and hardware companion workflows to iOS, macOS, visionOS, and tvOS applications: OpenAPI-generated Control API contracts, pre-join `TokenSource` composition with unmodified upstream LiveKit `Session` and `Room`, visitor content consent, and RFC 8628 hardware pairing in Swift 6.

**Preview** · Swift 6.2+ · iOS 15+ / macOS 13+ / visionOS 26+ / tvOS 17+ · [English](README.md) | [简体中文](README.zh-CN.md)

> APIs may change while this SDK is in preview.

## Features

| Capability | Summary |
| --- | --- |
| LiveKit `TokenSource` bridge | `OneSayTokenSource` conforms directly to upstream `LiveKit.TokenSourceConfigurable` and plugs straight into stock `LiveKit.Session(tokenSource:)` and `LiveKit.Room` without wrapping or hiding native media APIs |
| Pre-join admission modes | Guest call links (`POST /v1/agent-calls/join` with automatic in-memory `rejoin_secret` rotation), authenticated Room admission (`POST /v1/rtc/connections` with HTTP 202 preparation retry), and device-initiated calls (`POST /v1/devices/{deviceId}/agent-calls`) |
| Native Apple audio hygiene | Stock `LiveKit.AudioManager.shared` remains the sole owner of `AVAudioSession` routing and hardware acoustic echo cancellation (`VoiceProcessingIO`), with opt-in CallKit handoff support |
| Visitor content consent | Monotonic `(state, epoch)` `OneSayConsentStateMachine` and non-intrusive `RoomDelegate` (`OneSayConsentObserver`) plus direct-seat grant and withdraw helpers |
| Opt-in E2EE media keys | `OneSayE2EEKeyProvider` and `OneSayMediaKeyController` install OneSay media keys at join into upstream LiveKit `BaseKeyProvider` (HKDF derivation, media-only `E2EEOptions`) and refresh them on server rotation notices over LiveKit data, on reconnect and by bounded self-heal, with no polling |
| Hardware companion pairing | RFC 8628 QR URL parser and Crockford Base32 normalization (`OneSayHardwarePairing`), `lookupDevicePairing`, `claimDevicePairing`, and `listMyDevices` |
| Control API & portability | Deterministic OpenAPI-generated `OneSayControl` and `OneSayRTCCore` libraries build and pass unit and conformance tests on both Apple platforms and Linux |

## Architecture

| Library | Platforms | Purpose |
| --- | --- | --- |
| `OneSayControl` | Apple + Linux | Generated operation descriptors and `Codable` DTOs, `OneSayControlClient`, bounded `URLSessionOneSayTransport`, canonical JSON + SHA-256 Consent helpers, `Idempotency-Key` validation, `OneSayError`, and `OneSayHardwarePairing` |
| `OneSayRTCCore` | Apple + Linux | Platform-independent `OneSayTokenSourceCore` actor, monotonic `OneSayConsentStateMachine`, and opt-in `OneSayMediaKeyController` |
| `OneSayRTC` | iOS, macOS, visionOS, tvOS | Thin bridge implementing upstream `LiveKit.TokenSourceConfigurable` (`OneSayTokenSource`), `OneSayConsentObserver`, and `OneSayE2EEKeyProvider` against unmodified [`livekit/client-sdk-swift`](https://github.com/livekit/client-sdk-swift) `>= 2.20.0` |

## Requirements

- **Swift 6.2 or later** (`swift-tools-version: 6.2`, the same as `livekit/client-sdk-swift` 2.20.0). Core libraries (`OneSayControl` and `OneSayRTCCore`) build and test on Linux as well as Apple platforms.
- **Apple platforms for `OneSayRTC`:** iOS 15+, macOS 13+, visionOS 26+, or tvOS 17+, built with Xcode 26 or later and Swift Package Manager.
- **Upstream LiveKit Swift SDK:** `OneSayRTC` resolves [`livekit/client-sdk-swift`](https://github.com/livekit/client-sdk-swift) `>= 2.20.0` automatically through SwiftPM on Apple targets.
- **OneSay account and project.** Defaults to `OneSayEnvironment.production` (`https://api.onesay.com`). Pass `OneSayEnvironment.custom(url)` to target another regional node; realtime media URLs come dynamically from pre-join admission.

## Installation

Add the package to your `Package.swift` dependencies directly from GitHub over HTTPS:

```swift
dependencies: [
    .package(url: "https://github.com/OneSay-AI/onesay-swift-sdk.git", from: "0.2.1"),
]
```

Or pin tag `v0.2.1` in Xcode (**File → Add Package Dependencies…**) using:

```text
https://github.com/OneSay-AI/onesay-swift-sdk.git
```

Link `OneSayControl`, `OneSayRTCCore`, and `OneSayRTC` to your Apple app target.

## Quick start

### Guest AI Agent call with stock LiveKit `Session`

```swift
import LiveKit
import OneSayControl
import OneSayRTC

let tokenSource = OneSayTokenSource(
    environment: .production,
    joinSecret: joinSecret,
    displayName: "Visitor"
)

let session = Session(tokenSource: tokenSource)
await session.start()
if let error = session.error {
    await session.end()
    await tokenSource.clearSecrets()
    throw error
}

// On hangup, clear in-memory seat secrets and create a fresh token source for the next call:
await session.end()
await tokenSource.clearSecrets()
```

### Hardware companion QR pairing (RFC 8628)

```swift
import OneSayControl

let parsed = try OneSayHardwarePairing.parsePairingQRCode(scannedURL)
let client = try OneSayControlClient(
    environment: .production,
    tokenProvider: { try await fetchShortLivedUserBearerToken() }
)

let lookup = try await client.lookupDevicePairing(userCode: parsed.userCode)
let claimed = try await client.claimDevicePairing(
    DevicePairingConfirmRequest(
        userCode: parsed.userCode,
        workspaceMode: "personal_default"
    )
)
let devices = try await client.listMyDevices()
```

### Opt-in E2EE media keys on a stock `Room`

For an admitted connection with `media_encryption` `e2ee`, read its keys before you connect:

```swift
import LiveKit
import OneSayControl
import OneSayRTC

@MainActor
final class EncryptedCall {
    // Stock Room holds its delegates weakly: keep the key provider for the Room's lifetime.
    private var keys: OneSayE2EEKeyProvider?
    private var room: Room?

    func join(
        control: OneSayControlClient,
        connectionId: String,
        roomId: String,
        connectionGeneration: Int64,
        serverUrl: String,
        participantToken: String
    ) async throws {
        let keys = OneSayE2EEKeyProvider(
            control: control,
            connectionId: connectionId,
            roomId: roomId,
            connectionGeneration: connectionGeneration
        )
        let room = Room(roomOptions: RoomOptions(e2eeOptions: keys.e2eeOptions))
        self.keys = keys
        self.room = room
        keys.attach(to: room)
        try await keys.refresh() // a failure here must fail the join
        try await room.connect(url: serverUrl, token: participantToken)
    }
}
```

- **Keys at join:** `refresh()` installs every receiver key first and the local sender key last into stock `BaseKeyProvider` (ring slot `key_generation % 16`), then activates the sender slot with `setCurrentKeyIndex`. A local track published later uses the same slot.
- **Frame keys and media only:** the key provider derives each frame key with HKDF (`keyDerivationAlgorithm: .hkdf`) and LiveKit's default ratchet salt, so every OneSay SDK derives the same frame key from a media key and mixed E2EE calls decrypt. `e2eeOptions` (`RoomOptions(e2eeOptions:)`) encrypts media only, like the JavaScript SDK. Upstream marks `E2EEOptions` deprecated in favour of `EncryptionOptions`, which also encrypts data packets and needs every participant to decrypt them; not every OneSay participant does, so the SDK's deprecated `encryptionOptions` is kept only for existing callers.
- **Lifetime:** keep the `OneSayE2EEKeyProvider` in a stored property, as `EncryptedCall` does, until the Room has disconnected. Stock `Room` holds its delegates weakly, so a provider that nothing else references stops receiving rotation notices, reconnects and E2EE failure states, without an error.
- **No polling:** keys are read again only when LiveKit delivers a server-origin rotation notice (topic `onesay.e2ee.rotate`, no sender participant), when the Room completes a reconnect (quick or full), or as a bounded self-heal after an E2EE failure state or a track from a publisher without a key.
- **Failures:** a failed background read is retried after one-shot waits of 1, 2, 4, 8 and 16 s, then the optional `failed` callback receives the error once (a denial is reported at once). Installed keys stay and the SDK never disconnects the Room; removing access is enforced by the service.
- **Disconnect:** the Room's disconnect, or `detach(from:)`, stops all key work.

Key notes:

- **Default environment:** Omitting `environment` (or passing `.production`) targets `https://api.onesay.com`. Use `.custom(url)` for another regional node.
- **Short-lived tokens only:** Mobile apps must never embed `osp_*` server API keys. `OneSayControlClient` rejects `osp_*` values both at initialization and whenever returned by `tokenProvider`.
- **Server-authoritative JWT expiry:** The SDK never compares JWT `exp` claims against the local device wall clock, avoiding false failures under clock skew.
- **Audio ownership:** Never mutate `AVAudioSession.sharedInstance()` directly in normal voice apps; stock `LiveKit.AudioManager.shared` manages routing and hardware AEC automatically.

For a full walkthrough including SwiftUI integration, visitor content consent, and opt-in CallKit handoff, see the [Quickstart](docs/QUICKSTART.md).

## Verification scope

- `OneSayControl` and `OneSayRTCCore` (Control client, canonical JSON and Consent digests, RFC 8628 hardware pairing, `OneSayTokenSourceCore`, `OneSayConsentStateMachine`, `OneSayMediaKeyController`, and conformance vectors) compile and pass `swift test` under Swift 6.
- Apple-platform `OneSayRTC` (`client-sdk-swift >= 2.20.0`) and `Examples/AgentStarterSwift` require a macOS Xcode environment for Apple binary linking and a physical Apple device for end-to-end hardware AEC and CallKit audio verification.

## Examples

| Example | Shows |
| --- | --- |
| [`Examples/AgentStarterSwift`](Examples/AgentStarterSwift/README.md) | Complete SwiftUI app combining stock `LiveKit.Session(tokenSource:)`, `BarAudioVisualizer`, visitor content consent controls, CallKit handoff recipe, and RFC 8628 hardware companion QR pairing |

## Documentation

- [Quickstart: AI Agent call and hardware pairing on Apple platforms](docs/QUICKSTART.md)
- [SwiftUI starter example](Examples/AgentStarterSwift/README.md)
- [OneSay Developer Portal & API Reference](https://developers.onesay.com)
- [Changelog](CHANGELOG.md)

## Security

Assume the SDK, app binary, protocols, and any connection material handled on device can be inspected and reproduced by untrusted clients. Client-side checks grant no authority; OneSay enforces all authorization, consent, delegation, and quota checks on the server.

Never embed platform or provider secrets in an application, and never log real credentials.

To report a vulnerability, see [SECURITY.md](SECURITY.md).

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md).

## Contact

- SDK questions: `sdk@onesay.com`
- Security reports: `security@onesay.com` (see [SECURITY.md](SECURITY.md))

## License

OneSay's own source code is licensed under the Apache License 2.0. See [LICENSE](LICENSE) and [NOTICE](NOTICE).

Third-party packages retain their own licenses (including `livekit/client-sdk-swift`) and are listed in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
