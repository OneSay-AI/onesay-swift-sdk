# AgentStarterSwift

SwiftUI quickstart modeled directly on [`livekit-examples/agent-starter-swift`](https://github.com/livekit-examples/agent-starter-swift) and [`livekit/components-swift`](https://github.com/livekit/components-swift).

## What This Starter Demonstrates

1. **Direct LiveKit `Session` composition:** Passes `OneSayTokenSource` straight into unmodified `LiveKit.Session(tokenSource:)` and renders agent audio using stock `BarAudioVisualizer`.
2. **Clean per-call lifecycle:** Calls `await tokenSource.clearSecrets()` on hangup and creates a fresh `OneSayTokenSource` + `Session` for the next call.
3. **Configurable region/environment:** Defaults to `OneSayEnvironment.production` (`https://api.onesay.com`) and accepts `.custom(url)` for regional or dedicated nodes across both the Voice Agent tab and the Hardware Companion QR Pairing tab.
4. **Visitor Content Consent:** Attaches `OneSayConsentObserver` non-intrusively to `session.room` and supports live grant/withdraw controls.
5. **RFC 8628 Hardware Companion Pairing:** Parses `/pair?code=...` or `/cloud/pair/?code=...` QR URLs, normalizes 6-character Crockford Base32 codes, and runs lookup, claim, and device listing with zero secret fields exposed to the UI.

## Xcode Setup

1. Create a new iOS 15+ (or macOS 13+ / visionOS 26+ / tvOS 17+) SwiftUI App target in Xcode 26 or later.
2. Add this Swift package (`OneSaySwift`) plus [`livekit/components-swift`](https://github.com/livekit/components-swift) as Swift Package Dependencies.
3. Link `OneSayControl`, `OneSayRTCCore`, `OneSayRTC`, `LiveKit`, and `LiveKitComponents` to your app target.
4. Add `NSMicrophoneUsageDescription` to `Info.plist`.
5. Copy `AgentStarterApp.swift` into your app target and run on a physical iPhone to verify hardware acoustic echo cancellation (`VoiceProcessingIO`).

## Audio Routing and Opt-In CallKit Recipe

Never configure `AVAudioSession.sharedInstance()` directly in normal voice apps; stock `LiveKit.AudioManager.shared` manages `.playback` to `.playAndRecord` transitions and hardware AEC automatically.

If your app integrates Apple CallKit (`CXProvider`), follow the single upstream LiveKit handoff **before** joining the room:

```swift
import LiveKit

// Disable automatic audio session configuration before connecting when CallKit owns audio activation.
AudioManager.shared.audioSession.isAutomaticConfigurationEnabled = false
```

Then forward `CXProviderDelegate.provider(_:didActivate:)` and `provider(_:didDeactivate:)` to LiveKit's `AudioManager` per the upstream `client-sdk-swift` CallKit guide.
