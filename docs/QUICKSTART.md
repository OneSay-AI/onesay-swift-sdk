# Quickstart: AI Agent call and hardware pairing on Apple platforms

[English](QUICKSTART.md) | [简体中文](QUICKSTART.zh-CN.md)

Connect an iOS, macOS, visionOS, or tvOS app to a OneSay AI Agent voice call using unmodified `LiveKit.Session(tokenSource:)`, observe and update visitor content consent, and pair OneSay OS hardware via RFC 8628 QR codes.

## Prerequisites

- Xcode 26 or later (Swift 6.2 or later) and an Apple app target (`iOS 15+`, `macOS 13+`, `visionOS 26+`, or `tvOS 17+`).
- Microphone permission configured in `Info.plist` (`NSMicrophoneUsageDescription`).
- A OneSay account and project. Defaults to `OneSayEnvironment.production` (`https://api.onesay.com`); pass `.custom(url)` for another regional node.
- For guest AI Agent calls: a 43-character `join_secret` minted by your backend or Agent Call Link.
- For authenticated Room calls and hardware pairing: a short-lived user bearer token returned by your token provider (never an `osp_*` server API key).

## 1. Add the Swift package

Add `https://github.com/OneSay-AI/onesay-swift-sdk.git` (`from: "0.2.1"`) in SwiftPM or Xcode and link `OneSayControl`, `OneSayRTCCore`, and `OneSayRTC`.

If you use SwiftUI visualizers such as `BarAudioVisualizer`, also add [`livekit/components-swift`](https://github.com/livekit/components-swift) and link `LiveKitComponents`.

## 2. Join a guest AI Agent call

Pass `OneSayTokenSource` directly to stock `LiveKit.Session(tokenSource:)`:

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
```

`OneSayTokenSource` fetches admission credentials from `POST /v1/agent-calls/join`, stores the returned `rejoin_secret` in memory for reconnects, and returns a stock `LiveKit.TokenSourceResponse`. All upstream audio tracks, video tracks, data tracks, text/byte streams, and RPC APIs on `session.room` remain directly accessible.

## 3. Observe and update visitor content consent

Attach `OneSayConsentObserver` as a non-intrusive `RoomDelegate` on `session.room`:

```swift
let observer = OneSayConsentObserver(
    stateMachine: OneSayConsentStateMachine(),
    tokenSource: tokenSource
)
observer.attach(to: session.room)

// The visitor's own press sends one request; a failure is shown and never repeated by code.
Button("Allow") {
    Task {
        do {
            _ = try await tokenSource.grantVisitorContentConsent(noticeVersion: "v1")
        } catch {
            showMessage("We couldn't confirm your choice. Please press again.")
        }
    }
}
Button("Withdraw") {
    Task {
        do {
            _ = try await tokenSource.withdrawVisitorContentConsent()
        } catch {
            showMessage("We couldn't confirm the withdrawal. Please press again.")
        }
    }
}
```

**Only the visitor's own press gives or withdraws Consent.** Call the grant and withdraw methods only in the handler of that press: never at the join, on a reconnect, on a timer or in the background. One press sends one request. When it fails or no answer arrives, say that it is not confirmed and let the visitor press again; code never repeats it, even when the error is marked retryable. Until then, show Consent as unconfirmed, not as declined: the request may already have taken effect. Show Consent as withdrawn only after the request has succeeded.

## 4. End the call cleanly

Zeroize in-memory seat secrets on hangup and create a fresh `OneSayTokenSource` and `Session` for the next call:

```swift
observer.detach(from: session.room)
await session.end()
await tokenSource.clearSecrets()
```

## 5. Authenticated Room admission

For authenticated users joining an authorized Room (`POST /v1/rtc/connections`):

```swift
let control = try OneSayControlClient(
    environment: .production,
    tokenProvider: { try await fetchShortLivedUserBearerToken() }
)

let tokenSource = OneSayTokenSource(
    control: control,
    roomId: roomId,
    appSessionId: appSessionId,
    microphoneSourceId: microphoneSourceId
)

let session = Session(tokenSource: tokenSource)
await session.start()
```

`OneSayTokenSourceCore` automatically retries HTTP `202` Room preparation responses with bounded `:ready-<n>` idempotency keys.

## 6. Hardware companion QR pairing (RFC 8628)

```swift
let parsed = try OneSayHardwarePairing.parsePairingQRCode(scannedURL)
let control = try OneSayControlClient(
    environment: .production,
    tokenProvider: { try await fetchShortLivedUserBearerToken() }
)

let preview = try await control.lookupDevicePairing(userCode: parsed.userCode)
let claimed = try await control.claimDevicePairing(
    DevicePairingConfirmRequest(
        userCode: parsed.userCode,
        workspaceMode: "personal_default"
    )
)
let devices = try await control.listMyDevices()
```

## 7. Audio routing and optional CallKit handoff

Never configure `AVAudioSession.sharedInstance()` directly in standard voice apps; stock `LiveKit.AudioManager.shared` manages `.playback` / `.playAndRecord` transitions and hardware AEC (`VoiceProcessingIO`) automatically.

When integrating Apple CallKit (`CXProvider`), disable automatic audio session configuration once before starting the session and forward CallKit activation callbacks to LiveKit's `AudioManager`:

```swift
import LiveKit

AudioManager.shared.audioSession.isAutomaticConfigurationEnabled = false
```

## Troubleshooting

| Error / symptom | Meaning and action |
| --- | --- |
| `token_invalid` or `authentication_required` | A server `osp_*` credential or missing bearer token was supplied — return a short-lived user token from `tokenProvider` |
| `grant_missing` (403) or `room_closed` (409) | Admission was refused or the Room closed — obtain fresh authorization instead of retrying |
| `pairing_code_invalid` (400) or `pairing_session_expired` (410) | The 6-character pairing code is malformed or expired — restart pairing on the device |
| `device_already_claimed` (409) | The device is already bound to another owner — revoke or unbind it first |
| `OneSayTokenSource` refuses a second call after `clearSecrets()` | Expected — allocate a fresh `OneSayTokenSource` and `Session` for each new call |

## Next

- [SwiftUI starter app](../Examples/AgentStarterSwift/README.md)
- [OneSay Developer Portal & API Reference](https://developers.onesay.com)
- [OneSay Android SDK](https://github.com/OneSay-AI/onesay-android-sdk)
- [OneSay React Native SDK](https://github.com/OneSay-AI/onesay-react-native-sdk)
