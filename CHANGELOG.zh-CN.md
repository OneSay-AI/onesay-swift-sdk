# 更新日志

[English](CHANGELOG.md) | [简体中文](CHANGELOG.zh-CN.md)

## 0.2.1（预览版）

### 变更

- **E2EE媒体密钥改为入会时下发、随LiveKit事件更新，移除轮询器**。`OneSayRTCCore`中的`OneSayMediaKeyController`取代`OneSayE2EEKeyPoller`，同时移除15秒轮询循环、`start()`/`stop()`、`pollIntervalSeconds`、按计划启用发送端密钥以及`OneSayE2EEKeyPollErrorEvent`。入会时调用`refresh()`读取一次密钥（失败即放弃入会），之后只在收到经LiveKit数据通道下发的服务端轮换通知（主题`onesay.e2ee.rotate`，没有发送方参与者）、Room重连，或出现E2EE失败状态、订阅到尚无密钥的发布者轨道而触发有上限的自愈时再次读取。后台读取失败后依次在1、2、4、8、16秒的单次等待后重试，之后通过`failed`报告一次；已装入的密钥保留，Room不会被断开。`OneSayE2EEKeyProvider`新增`roomId`参数，作为非侵入式`RoomDelegate`提供`attach(to:)`、`detach(from:)`与`refresh()`，并以`controller`取代`poller`。`OneSayMediaKeySink`保持不变。
- **上游LiveKit Swift SDK要求`>= 2.20.0`**。`client-sdk-swift` 2.19.0起，`BaseKeyProvider.setCurrentKeyIndex`会作用于已发布和之后发布的发送端轨道；2.20.0起，收到的数据按服务端标注的发送方身份归属，因此只有服务端发出的数据没有参与者。
- **Swift 6.2工具版本，tvOS 17与visionOS 26**。`Package.swift`声明`swift-tools-version: 6.2`、`.tvOS(.v17)`与`.visionOS(.v26)`，与`livekit/client-sdk-swift` 2.20.0的下限一致，SwiftPM因此能在所有声明的平台上解析`OneSayRTC`。构建需要Xcode 26或更高版本。iOS 15与macOS 13的下限保持不变。
- **每次重连完成后都会重新读取密钥**。`OneSayE2EEKeyProvider`改在`room(_:didCompleteReconnectWithMode:)`中重新读取密钥（上游在快速重连即恢复会话之后和完整重连之后都会调用它），不再使用`roomDidReconnect(_:)`（上游在快速重连后不会调用）。以断开告终的重连不会读取密钥。
- **通过`e2eeOptions`只加密媒体**。`OneSayE2EEKeyProvider.e2eeOptions`返回上游`E2EEOptions`，用于`RoomOptions(e2eeOptions:)`，与JavaScript SDK一样只加密媒体。`encryptionOptions`已弃用：上游`EncryptionOptions`还会加密数据包，而并非每个OneSay参与者都能解密。帧密钥仍由HKDF派生（`keyDerivationAlgorithm: .hkdf`）；Python、Rust、Android与Flutter SDK现在派生出相同的帧密钥，因此混合SDK的E2EE通话可在所有OneSay SDK之间互相解密。
- **`DevicePairingStartRequest.gatewayHost`改为可选（`String?`）**。默认值为`nil`，并新增可选字段`applicationType: String?`。此前将`gatewayHost`按非空`String`读取的代码需处理`nil`。
- **生成的OpenAPI契约与模型更新至接口约定协议5–11**。`OneSaySpecMetadata.servedContractProtocols`现为`[5, 6, 7, 8, 9, 10, 11]`，`currentContractProtocol`为`11`（SDK默认协议仍为`5`）；`DeviceSummary`新增可选字段`callSetup`（`call_setup`）与`lastFirmwareUpdate`（`last_firmware_update`）；新增8个错误码（`acl_list_full`、`capacity_exceeded`、`memory_backend_unavailable`、`memory_config_invalid`、`memory_config_unsupported`、`no_active_turn`、`sandbox_not_configured`、`unsupported_content`）；`OneSayControlClient`改为直接从生成描述符派生`devicePrincipalOperationIds`与`protocolDeclarationOperationIds`。

### 修复

- **基于轮次的E2EE密钥现可正确装入**。接口协议7及以上的媒体密钥响应带有`key_model: "generation"`，每个发送端与接收端各有一个`current_key`。SDK把每个`current_key`装入环形槽位`key_generation % 16`（先接收端，最后本地发送端，再调用一次`setCurrentKeyIndex`），不再只读取`keys`——那样不会装入任何密钥却报告成功。任何无效响应（包括缺少`current_key`的轮次条目）都会以`sdk.rtc_encryption`错误失败，且不装入任何密钥。

## 0.2.0（预览版）

### 变更

- **设备模式默认使用Agent预设`call`**。`OneSayTokenSourceCore.defaultDeviceAgentProfile`现为`call`，即所在环境的实时AI Agent，也是OneSay提供的唯一Agent预设。之前的默认值`voice.realtime.v1`不是Agent预设，所以这类通话不会有Agent加入。对于其他预设，服务会在创建任何内容之前拒绝，返回404 `resource_not_found`（`details.resource`为`agent_profile`）。
- **生成的OpenAPI契约与模型更新至接口协议5–8**。重新生成`OneSayGeneratedSpec.swift`与`OneSayGeneratedModels.swift`，包含已提供服务的接口协议`[5, 6, 7, 8]`、`getRTCMediaKeys`协议声明支持、已发布的Agent预设错误码与授权，以及基于轮次的`RTCMediaKeysResource`（`key_model`、`current_key`、可选`keys`与`expires_at`）DTO更新。
- **E2EE密钥轮询器空安全处理**。`OneSayE2EEKeyPoller`现可安全处理基于轮次的`RTCMediaKeysResource`响应中的可选`keys`列表。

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
