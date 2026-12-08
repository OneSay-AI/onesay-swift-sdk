# 更新日志

[English](CHANGELOG.md) | [简体中文](CHANGELOG.zh-CN.md)

## 0.1.0（预览版）

OneSay Swift SDK（`OneSaySwift`）首个预览版本。0.x期间API可能变化。

### 新增

- **`OneSayControl`（Apple + Linux）：** 确定性OpenAPI生成的操作描述与`Codable` DTO、`OneSayControlClient`、有界`URLSessionOneSayTransport`（64 KiB响应上限）、规范JSON与SHA-256同意摘要工具、`Idempotency-Key`校验、结构化`OneSayError`，以及RFC 8628硬件伴侣二维码配对工具（`OneSayHardwarePairing`、`lookupDevicePairing`、`claimDevicePairing`、`listMyDevices`）。
- **`OneSayRTCCore`（Apple + Linux）：** 平台无关的`OneSayTokenSourceCore` actor（支持访客Agent通话链接、带HTTP 202准备重试的已认证房间准入以及设备发起通话）、单调`(state, epoch)`状态机`OneSayConsentStateMachine`，以及可选`OneSayE2EEKeyPoller`。
- **`OneSayRTC`（iOS 15+、macOS 13+、visionOS 1+、tvOS 15+）：** 直接遵循未修改上游`livekit/client-sdk-swift >= 2.16.0`的薄桥接层，提供`OneSayTokenSource`（`LiveKit.TokenSourceConfigurable`）、非侵入式`RoomDelegate`（`OneSayConsentObserver`）以及可选`BaseKeyProvider`接线（`OneSayE2EEKeyProvider`）。
- **SwiftUI示例应用（`Examples/AgentStarterSwift`）：** 结合标准`LiveKit.Session(tokenSource:)`、`BarAudioVisualizer`、访客内容同意控制、硬件伴侣扫码配对与CallKit音频托管说明的完整示例。

### 已知限制

- 核心库（`OneSayControl`与`OneSayRTCCore`）及全部契约向量测试已在Linux平台的Swift 6工具链下通过`swift test`。依赖`livekit/client-sdk-swift`的Apple目标链接（`OneSayRTC`）以及iPhone真机硬件回声消除与CallKit验证需要macOS Xcode与真机环境完成。
- 移动SDK核心包不包含旧版非LiveKit的Task WebSocket二进制听写通道。
