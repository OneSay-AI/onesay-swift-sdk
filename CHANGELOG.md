# Changelog

[English](CHANGELOG.md) | [简体中文](CHANGELOG.zh-CN.md)

## 0.1.0 (preview)

The initial preview release of OneSay Swift SDK (`OneSaySwift`). APIs may change during 0.x.

### Added

- **`OneSayControl` (Apple + Linux):** Deterministic OpenAPI-generated operation descriptors and `Codable` DTOs, `OneSayControlClient`, bounded `URLSessionOneSayTransport` (64 KiB response limit), canonical JSON and SHA-256 Consent digest helpers, `Idempotency-Key` validation, structured `OneSayError`, and RFC 8628 hardware companion QR pairing helpers (`OneSayHardwarePairing`, `lookupDevicePairing`, `claimDevicePairing`, `listMyDevices`).
- **`OneSayRTCCore` (Apple + Linux):** Platform-independent `OneSayTokenSourceCore` actor supporting guest Agent call links, authenticated Room admission (with HTTP 202 preparation retry), and device-initiated calls; monotonic `(state, epoch)` `OneSayConsentStateMachine`; and opt-in `OneSayE2EEKeyPoller`.
- **`OneSayRTC` (iOS 15+, macOS 13+, visionOS 1+, tvOS 15+):** Thin bridge directly conforming to upstream `LiveKit.TokenSourceConfigurable` (`OneSayTokenSource`), non-intrusive `RoomDelegate` (`OneSayConsentObserver`), and opt-in `BaseKeyProvider` wiring (`OneSayE2EEKeyProvider`) against unmodified `livekit/client-sdk-swift >= 2.16.0`.
- **SwiftUI starter example (`Examples/AgentStarterSwift`):** Reference app combining stock `LiveKit.Session(tokenSource:)`, `BarAudioVisualizer`, visitor content consent controls, hardware companion QR pairing, and opt-in CallKit audio handoff guidance.

### Known limits

- Core libraries (`OneSayControl` and `OneSayRTCCore`) and conformance suites are verified with `swift test` under Swift 6 on Linux. Apple-target linking of `OneSayRTC` against `livekit/client-sdk-swift` and physical iPhone hardware AEC / CallKit verification require macOS Xcode and a physical Apple device.
- Legacy non-LiveKit Task WebSocket binary dictation is intentionally excluded from the mobile SDK core.
