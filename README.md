<picture><source media="(prefers-color-scheme: dark) and (max-width: 600px)" srcset="assets/banner-dark-640.png"><source media="(prefers-color-scheme: light) and (max-width: 600px)" srcset="assets/banner-light-640.png"><source media="(prefers-color-scheme: dark)" srcset="assets/banner-dark-1280.png"><img alt="OneSay Swift SDK: realtime voice for iOS and Apple apps" src="assets/banner-light-1280.png" width="100%"></picture>

# OneSay Swift SDK

Add OneSay realtime voice and hardware companion workflows to iOS, macOS, visionOS, and tvOS applications: OpenAPI-generated Control API contracts, pre-join `TokenSource` composition with unmodified upstream LiveKit `Session` and `Room`, visitor content consent, and RFC 8628 hardware pairing in Swift 6.

**Preview** · Swift 6 · iOS 15+ / macOS 13+ / visionOS 1+ / tvOS 15+ · [English](README.md) | [简体中文](README.zh-CN.md)

> APIs may change while this SDK is in preview.

## Features

| Capability | Summary |
| --- | --- |
| LiveKit `TokenSource` bridge | `OneSayTokenSource` conforms directly to upstream `LiveKit.TokenSourceConfigurable` and plugs straight into stock `LiveKit.Session(tokenSource:)` and `LiveKit.Room` without wrapping or hiding native media APIs |
| Pre-join admission modes | Guest call links (`POST /v1/agent-calls/join` with automatic in-memory `rejoin_secret` rotation), authenticated Room admission (`POST /v1/rtc/connections` with HTTP 202 preparation retry), and device-initiated calls (`POST /v1/devices/{deviceId}/agent-calls`) |
| Native Apple audio hygiene | Stock `LiveKit.AudioManager.shared` remains the sole owner of `AVAudioSession` routing and hardware acoustic echo cancellation (`VoiceProcessingIO`), with opt-in CallKit handoff support |
| Visitor content consent | Monotonic `(state, epoch)` `OneSayConsentStateMachine` and non-intrusive `RoomDelegate` (`OneSayConsentObserver`) plus direct-seat grant and withdraw helpers |
| Opt-in E2EE key delivery | `OneSayE2EEKeyPoller` and `OneSayE2EEKeyProvider` wire OneSay media keys into upstream LiveKit `BaseKeyProvider` with HKDF derivation and `EncryptionOptions` |
| Hardware companion pairing | RFC 8628 QR URL parser and Crockford Base32 normalization (`OneSayHardwarePairing`), `lookupDevicePairing`, `claimDevicePairing`, and `listMyDevices` |
| Control API & portability | Deterministic OpenAPI-generated `OneSayControl` and `OneSayRTCCore` libraries build and pass unit and conformance tests on both Apple platforms and Linux |

## Architecture

| Library | Platforms | Purpose |
| --- | --- | --- |
| `OneSayControl` | Apple + Linux | Generated operation descriptors and `Codable` DTOs, `OneSayControlClient`, bounded `URLSessionOneSayTransport`, canonical JSON + SHA-256 Consent helpers, `Idempotency-Key` validation, `OneSayError`, and `OneSayHardwarePairing` |
| `OneSayRTCCore` | Apple + Linux | Platform-independent `OneSayTokenSourceCore` actor, monotonic `OneSayConsentStateMachine`, and opt-in `OneSayE2EEKeyPoller` |
| `OneSayRTC` | iOS, macOS, visionOS, tvOS | Thin bridge implementing upstream `LiveKit.TokenSourceConfigurable` (`OneSayTokenSource`), `OneSayConsentObserver`, and `OneSayE2EEKeyProvider` against unmodified [`livekit/client-sdk-swift`](https://github.com/livekit/client-sdk-swift) `>= 2.16.0` |

## Requirements

- **Swift 6.0 or later** (`swift-tools-version: 6.0`). Core libraries (`OneSayControl` and `OneSayRTCCore`) build and test on Linux as well as Apple platforms.
- **Apple platforms for `OneSayRTC`:** iOS 15+, macOS 13+, visionOS 1+, or tvOS 15+, built with Xcode and Swift Package Manager.
- **Upstream LiveKit Swift SDK:** `OneSayRTC` resolves [`livekit/client-sdk-swift`](https://github.com/livekit/client-sdk-swift) `>= 2.16.0` automatically through SwiftPM on Apple targets.
- **OneSay account and project.** Defaults to `OneSayEnvironment.production` (`https://api.onesay.com`). Pass `OneSayEnvironment.custom(url)` to target another regional node; realtime media URLs come dynamically from pre-join admission.

## Installation

Add the package to your `Package.swift` dependencies directly from GitHub over HTTPS:

```swift
dependencies: [
    .package(url: "https://github.com/OneSay-AI/onesay-swift-sdk.git", from: "0.2.0"),
]
```

Or pin tag `v0.2.0` in Xcode (**File → Add Package Dependencies…**) using:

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

Key notes:

- **Default environment:** Omitting `environment` (or passing `.production`) targets `https://api.onesay.com`. Use `.custom(url)` for another regional node.
- **Short-lived tokens only:** Mobile apps must never embed `osp_*` server API keys. `OneSayControlClient` rejects `osp_*` values both at initialization and whenever returned by `tokenProvider`.
- **Server-authoritative JWT expiry:** The SDK never compares JWT `exp` claims against the local device wall clock, avoiding false failures under clock skew.
- **Audio ownership:** Never mutate `AVAudioSession.sharedInstance()` directly in normal voice apps; stock `LiveKit.AudioManager.shared` manages routing and hardware AEC automatically.

For a full walkthrough including SwiftUI integration, visitor content consent, and opt-in CallKit handoff, see the [Quickstart](docs/QUICKSTART.md).

## Verification scope

- `OneSayControl` and `OneSayRTCCore` (Control client, canonical JSON and Consent digests, RFC 8628 hardware pairing, `OneSayTokenSourceCore`, `OneSayConsentStateMachine`, `OneSayE2EEKeyPoller`, and conformance vectors) compile and pass `swift test` under Swift 6.
- Apple-platform `OneSayRTC` (`client-sdk-swift >= 2.16.0`) and `Examples/AgentStarterSwift` require a macOS Xcode environment for Apple binary linking and a physical Apple device for end-to-end hardware AEC and CallKit audio verification.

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
