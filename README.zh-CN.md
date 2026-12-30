<picture><source media="(prefers-color-scheme: dark) and (max-width: 600px)" srcset="assets/banner-dark-640.png"><source media="(prefers-color-scheme: light) and (max-width: 600px)" srcset="assets/banner-light-640.png"><source media="(prefers-color-scheme: dark)" srcset="assets/banner-dark-1280.png"><img alt="OneSay Swift SDK：面向iOS与Apple应用的实时语音" src="assets/banner-light-1280.png" width="100%"></picture>

# OneSay Swift SDK

为iOS、macOS、visionOS与tvOS应用接入OneSay实时语音与硬件伴侣能力：基于OpenAPI生成的中枢API契约、直接组合未修改上游LiveKit `Session`与`Room`的加入前`TokenSource`、访客内容同意及RFC 8628硬件配对，使用Swift 6编写。

**预览版** · Swift 6.2+ · iOS 15+ / macOS 13+ / visionOS 26+ / tvOS 17+ · [English](README.md) | [简体中文](README.zh-CN.md)

> 预览期间API可能变化。

## 功能

| 能力 | 说明 |
| --- | --- |
| LiveKit `TokenSource`桥接 | `OneSayTokenSource`直接遵循上游`LiveKit.TokenSourceConfigurable`，可直接传入标准`LiveKit.Session(tokenSource:)`与`LiveKit.Room`，不封装也不隐藏原生媒体API |
| 加入前准入模式 | 支持访客通话链接（`POST /v1/agent-calls/join`，内置内存态`rejoin_secret`轮换）、已认证房间准入（`POST /v1/rtc/connections`，内置HTTP 202准备态重试）及设备发起通话（`POST /v1/devices/{deviceId}/agent-calls`） |
| 原生Apple音频管理 | 标准`LiveKit.AudioManager.shared`独占管理`AVAudioSession`路由与硬件回声消除（`VoiceProcessingIO`），同时支持按需启用CallKit音频托管 |
| 访客内容同意 | 提供单调`(state, epoch)`状态机`OneSayConsentStateMachine`、非侵入式`RoomDelegate`（`OneSayConsentObserver`）以及直接席位授予/撤回接口 |
| 可选E2EE媒体密钥 | `OneSayE2EEKeyProvider`与`OneSayMediaKeyController`在入会时把OneSay媒体密钥装入上游LiveKit `BaseKeyProvider`（HKDF派生、仅加密媒体的`E2EEOptions`），之后只在收到经LiveKit数据通道下发的服务端轮换通知、重连或有上限的自愈时更新，不做轮询 |
| 硬件伴侣配对 | 提供RFC 8628二维码URL解析与Crockford Base32规范化（`OneSayHardwarePairing`），支持`lookupDevicePairing`、`claimDevicePairing`与`listMyDevices` |
| 中枢API与跨平台可测性 | 确定性OpenAPI生成的`OneSayControl`与`OneSayRTCCore`库同时支持在Apple平台与Linux上构建并运行单元测试和契约向量测试 |

## 架构

| 库模块 | 平台 | 职责 |
| --- | --- | --- |
| `OneSayControl` | Apple + Linux | 生成的操作描述与`Codable` DTO、`OneSayControlClient`、有界`URLSessionOneSayTransport`、规范JSON与SHA-256同意摘要工具、`Idempotency-Key`校验、`OneSayError`以及`OneSayHardwarePairing` |
| `OneSayRTCCore` | Apple + Linux | 平台无关的`OneSayTokenSourceCore` actor、单调`OneSayConsentStateMachine`及可选`OneSayMediaKeyController` |
| `OneSayRTC` | iOS、macOS、visionOS、tvOS | 面向未修改上游[`livekit/client-sdk-swift`](https://github.com/livekit/client-sdk-swift) `>= 2.20.0`的薄桥接层，提供`OneSayTokenSource`、`OneSayConsentObserver`与`OneSayE2EEKeyProvider` |

## 环境要求

- **Swift 6.2或更高版本**（`swift-tools-version: 6.2`，与`livekit/client-sdk-swift` 2.20.0一致）。核心库（`OneSayControl`与`OneSayRTCCore`）在Linux与Apple平台上均可编译与测试。
- **`OneSayRTC`的Apple平台要求：** iOS 15+、macOS 13+、visionOS 26+或tvOS 17+，使用Xcode 26或更高版本与Swift Package Manager构建。
- **上游LiveKit Swift SDK：** 在Apple目标平台上，SwiftPM会自动解析[`livekit/client-sdk-swift`](https://github.com/livekit/client-sdk-swift) `>= 2.20.0`。
- **OneSay账号和项目。** 默认连接`OneSayEnvironment.production`（`https://api.onesay.com`）。如需连接其他地域节点，请传入`OneSayEnvironment.custom(url)`；实时媒体地址由加入前准入响应动态下发。

## 安装

直接通过HTTPS在`Package.swift`中引入GitHub仓库：

```swift
dependencies: [
    .package(url: "https://github.com/OneSay-AI/onesay-swift-sdk.git", from: "0.2.1"),
]
```

或在Xcode中通过 **File → Add Package Dependencies…** 填入以下地址并选择标签`v0.2.1`：

```text
https://github.com/OneSay-AI/onesay-swift-sdk.git
```

随后将`OneSayControl`、`OneSayRTCCore`与`OneSayRTC`链接到你的Apple应用目标。

## 快速入门

### 使用标准LiveKit `Session`加入访客AI Agent通话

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

// 挂断时清空内存中的席位凭据，并为下一次通话创建新的TokenSource：
await session.end()
await tokenSource.clearSecrets()
```

### 硬件伴侣二维码配对（RFC 8628）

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

### 在标准`Room`上启用可选E2EE媒体密钥

对`media_encryption`为`e2ee`的已准入连接，先读取密钥再建立连接：

```swift
import LiveKit
import OneSayControl
import OneSayRTC

@MainActor
final class EncryptedCall {
    // 标准Room以弱引用持有委托：在Room的整个生命周期内保留密钥提供方。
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
        try await keys.refresh() // 这里失败时必须放弃入会
        try await room.connect(url: serverUrl, token: participantToken)
    }
}
```

- **入会时取得密钥：** `refresh()`先把所有接收端密钥、最后把本地发送端密钥装入标准`BaseKeyProvider`（环形槽位为`key_generation % 16`），随后用`setCurrentKeyIndex`启用发送端槽位。之后发布的本地轨道也使用该槽位。
- **帧密钥与仅加密媒体：** 密钥提供方用HKDF（`keyDerivationAlgorithm: .hkdf`）和LiveKit默认的棘轮盐值派生每个帧密钥，因此所有OneSay SDK从同一个媒体密钥派生出相同的帧密钥，混合SDK的E2EE通话可以互相解密。`e2eeOptions`（`RoomOptions(e2eeOptions:)`）只加密媒体，与JavaScript SDK一致。上游已把`E2EEOptions`标为弃用，改推`EncryptionOptions`；后者还会加密数据包，需要每个参与者都能解密，而并非每个OneSay参与者都能做到，所以SDK中已弃用的`encryptionOptions`只为现有调用方保留。
- **生命周期：** 把`OneSayE2EEKeyProvider`保存在存储属性中（如`EncryptedCall`所示），直到Room断开为止。标准`Room`以弱引用持有委托，没有其他强引用的密钥提供方会收不到轮换通知、重连与E2EE失败状态，而且不会报错。
- **不做轮询：** 只有在LiveKit送达服务端发出的轮换通知（主题`onesay.e2ee.rotate`，没有发送方参与者）、Room完成重连（快速重连或完整重连），或者出现E2EE失败状态、订阅到尚无密钥的发布者轨道而触发有上限的自愈时，才会重新读取密钥。
- **失败处理：** 后台读取失败后，依次在1、2、4、8、16秒的单次等待后重试，之后通过可选的`failed`回调报告一次错误（拒绝类错误立即报告）。已装入的密钥保留，SDK不会断开Room；撤销访问由服务端执行。
- **断开连接：** Room断开或调用`detach(from:)`后，所有密钥工作随之停止。

关键说明：

- **默认环境：** 省略`environment`（或传入`.production`）默认连接`https://api.onesay.com`。连接其他地域节点时传入`.custom(url)`。
- **仅使用短期Token：** 移动应用切勿内嵌`osp_*`服务端API密钥。`OneSayControlClient`在初始化时以及每次`tokenProvider`返回时均会拒绝`osp_*`凭据。
- **服务端权威校验JWT过期：** SDK不在本地拿设备系统时钟比对JWT `exp`，避免设备时钟偏差导致误拒。
- **音频控制权：** 常规语音应用切勿直接修改`AVAudioSession.sharedInstance()`；标准`LiveKit.AudioManager.shared`会自动接管路由与硬件回声消除。

包含SwiftUI集成、访客内容同意与CallKit音频托管的完整步骤请阅读[快速入门](docs/QUICKSTART.zh-CN.md)。

## 验证范围说明

- `OneSayControl`与`OneSayRTCCore`（中枢客户端、规范JSON与同意摘要、RFC 8628硬件配对、`OneSayTokenSourceCore`、`OneSayConsentStateMachine`、`OneSayMediaKeyController`以及全部契约测试向量）已在Swift 6下通过`swift test`。
- Apple专属的`OneSayRTC`（依赖`client-sdk-swift >= 2.20.0`）与`Examples/AgentStarterSwift`需要在macOS Xcode环境下完成Apple目标链接，并在真机上完成端到端硬件回声消除与CallKit音频验证。

## 示例

| 示例 | 说明 |
| --- | --- |
| [`Examples/AgentStarterSwift`](Examples/AgentStarterSwift/README.md) | 完整的SwiftUI示例应用，结合标准`LiveKit.Session(tokenSource:)`、`BarAudioVisualizer`、访客内容同意控制、CallKit音频托管指南与RFC 8628硬件伴侣扫码配对 |

## 文档

- [快速入门：在Apple平台接入AI Agent通话与硬件配对](docs/QUICKSTART.zh-CN.md)
- [SwiftUI示例说明（英文）](Examples/AgentStarterSwift/README.md)
- [OneSay开发者文档与API参考](https://developers.onesay.com/zh-CN/)
- [更新日志](CHANGELOG.zh-CN.md)

## 安全

请假定SDK、应用二进制、协议及设备端处理的连接材料均可被不受信任的客户端观察和复现。客户端内的检查不授予任何权限，所有鉴权、用户同意、委托与额度检查均由OneSay服务端统一执行。

切勿在应用中嵌入平台或服务商密钥，也不要在日志中输出真实凭据。

报告安全漏洞请见[SECURITY.zh-CN.md](SECURITY.zh-CN.md)。

## 参与贡献

请见[CONTRIBUTING.zh-CN.md](CONTRIBUTING.zh-CN.md)。

## 联系方式

- SDK咨询：`sdk@onesay.com`
- 安全报告：`security@onesay.com`（见[SECURITY.zh-CN.md](SECURITY.zh-CN.md)）

## 许可证

OneSay自身源代码采用Apache License 2.0，详见[LICENSE](LICENSE)与[NOTICE](NOTICE)。

第三方软件包保留各自许可证（包括`livekit/client-sdk-swift`），列于[THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。
