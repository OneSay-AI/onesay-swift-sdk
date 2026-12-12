# Changelog

[English](CHANGELOG.md) | [简体中文](CHANGELOG.zh-CN.md)

## 0.2.0 (preview)

### Changed

- **Device mode defaults to the Agent profile `call`.** `OneSayTokenSourceCore.defaultDeviceAgentProfile` is now `call`: the Environment's realtime AI Agent and the one Agent profile OneSay offers. The earlier default, `voice.realtime.v1`, is not an Agent profile, so no Agent joined those calls. The service refuses any other profile with 404 `resource_not_found` (`details.resource` is `agent_profile`) before it creates anything.
- **Generated OpenAPI spec and models updated for Contract Protocols 5–8.** Regenerated `OneSayGeneratedSpec.swift` and `OneSayGeneratedModels.swift` with served Contract Protocols `[5, 6, 7, 8]`, `getRTCMediaKeys` protocol declaration support, published Agent Profile error codes and grants, and generation-based `RTCMediaKeysResource` (`key_model`, `current_key`, optional `keys` and `expires_at`) DTO updates.
- **Null-safe E2EE key poller handling.** `OneSayE2EEKeyPoller` now safely handles optional `keys` lists in generation-based `RTCMediaKeysResource` responses.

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
