# Changelog

[English](CHANGELOG.md) | [简体中文](CHANGELOG.zh-CN.md)

## 0.2.1 (preview)

### Changed

- **E2EE media keys arrive at join and on LiveKit events; the poller is removed.** `OneSayMediaKeyController` (in `OneSayRTCCore`) replaces `OneSayE2EEKeyPoller`, its 15-second loop, `start()`/`stop()`, `pollIntervalSeconds`, scheduled sender activation and `OneSayE2EEKeyPollErrorEvent`. Keys are read once at join with `refresh()` (a failure fails the join closed) and read again only on a server-origin rotation notice over LiveKit data (topic `onesay.e2ee.rotate`, no sender participant), on Room reconnect, or by bounded self-heal after an E2EE failure state or a track from a publisher without a key. A failed background read is retried after one-shot waits of 1, 2, 4, 8 and 16 s and then reported once through `failed`; installed keys stay and the Room is never disconnected. `OneSayE2EEKeyProvider` now takes `roomId`, is a non-intrusive `RoomDelegate` (`attach(to:)`, `detach(from:)`, `refresh()`), and exposes `controller` instead of `poller`. `OneSayMediaKeySink` is unchanged.
- **Upstream LiveKit Swift SDK `>= 2.20.0`.** `client-sdk-swift` 2.19.0 applies `BaseKeyProvider.setCurrentKeyIndex` to published and later-published sender tracks, and 2.20.0 attributes received data to the server-stamped sender identity, so only server-sent data arrives with no participant.
- **Swift 6.2 tools, tvOS 17 and visionOS 26.** `Package.swift` declares `swift-tools-version: 6.2`, `.tvOS(.v17)` and `.visionOS(.v26)`, the same floors as `livekit/client-sdk-swift` 2.20.0, so SwiftPM resolves `OneSayRTC` on every declared platform. Building needs Xcode 26 or later. The iOS 15 and macOS 13 floors are unchanged.
- **Every completed reconnect re-reads the keys.** `OneSayE2EEKeyProvider` re-reads keys in `room(_:didCompleteReconnectWithMode:)`, which upstream calls after both quick (resume) and full reconnects, instead of `roomDidReconnect(_:)`, which upstream does not call after a quick reconnect. A reconnect that ends in a disconnect reads nothing.
- **Media-only encryption through `e2eeOptions`.** `OneSayE2EEKeyProvider.e2eeOptions` returns upstream `E2EEOptions` for `RoomOptions(e2eeOptions:)`, which encrypts media only, like the JavaScript SDK. `encryptionOptions` is deprecated: upstream `EncryptionOptions` also encrypts data packets, which not every OneSay participant decrypts. Frame keys stay HKDF-derived (`keyDerivationAlgorithm: .hkdf`); the Python, Rust, Android and Flutter SDKs now derive the same frame keys, so mixed E2EE calls decrypt across all OneSay SDKs.
- **`DevicePairingStartRequest.gatewayHost` is now optional (`String?`).** Its default is `nil`, and optional `applicationType: String?` is added. Callers that previously read `gatewayHost` as non-optional `String` must handle `nil`.
- **Generated OpenAPI spec and models updated for Contract Protocols 5–11.** `OneSaySpecMetadata.servedContractProtocols` is `[5, 6, 7, 8, 9, 10, 11]` and `currentContractProtocol` is `11` (SDK default stays `5`). `DeviceSummary` adds optional `callSetup` (`call_setup`) and `lastFirmwareUpdate` (`last_firmware_update`), eight new error codes are added (`acl_list_full`, `capacity_exceeded`, `memory_backend_unavailable`, `memory_config_invalid`, `memory_config_unsupported`, `no_active_turn`, `sandbox_not_configured`, `unsupported_content`), and `OneSayControlClient` derives `devicePrincipalOperationIds` and `protocolDeclarationOperationIds` directly from generated descriptors.

### Fixed

- **Generation-based E2EE keys are installed.** For Contract Protocol 7 and later, media-key responses carry `key_model: "generation"` with one `current_key` per sender and receiver. The SDK installs each `current_key` at ring slot `key_generation % 16` (receivers first, the local sender last, then one `setCurrentKeyIndex`) instead of reading only `keys`, which installed nothing and reported success. A response that is invalid in any way, including a generation entry without `current_key`, fails with an `sdk.rtc_encryption` error and installs nothing.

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
