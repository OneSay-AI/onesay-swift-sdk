# 快速入门：在Apple平台接入AI Agent通话与硬件配对

[English](QUICKSTART.md) | [简体中文](QUICKSTART.zh-CN.md)

在iOS、macOS、visionOS或tvOS应用中通过未修改的`LiveKit.Session(tokenSource:)`接入OneSay AI Agent语音通话，观察并更新访客内容同意，以及使用RFC 8628二维码配对OneSay OS硬件设备。

## 准备工作

- Xcode 26或更高版本（Swift 6.2或更高版本）及Apple应用目标（`iOS 15+`、`macOS 13+`、`visionOS 26+`或`tvOS 17+`）。
- 在`Info.plist`中配置麦克风权限说明（`NSMicrophoneUsageDescription`）。
- OneSay账号和项目。默认连接`OneSayEnvironment.production`（`https://api.onesay.com`）；连接其他地域节点时传入`.custom(url)`。
- 访客AI Agent通话：由自有后端或通话链接签发的43位`join_secret`。
- 已认证房间通话与硬件配对：由Token提供器返回的短期用户Bearer Token（切勿使用`osp_*`服务端API密钥）。

## 1. 引入Swift包

通过SwiftPM或Xcode添加`https://github.com/OneSay-AI/onesay-swift-sdk.git`（`from: "0.2.1"`），并将`OneSayControl`、`OneSayRTCCore`与`OneSayRTC`链接到应用目标。

如需使用`BarAudioVisualizer`等SwiftUI可视化组件，请同时添加[`livekit/components-swift`](https://github.com/livekit/components-swift)并链接`LiveKitComponents`。

## 2. 加入访客AI Agent通话

将`OneSayTokenSource`直接传入标准`LiveKit.Session(tokenSource:)`：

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

`OneSayTokenSource`会向`POST /v1/agent-calls/join`请求加入凭据，仅在内存中缓存返回的`rejoin_secret`以支持重连，并返回标准`LiveKit.TokenSourceResponse`。`session.room`上的全部上游音频、视频、数据轨道、文本/字节流与RPC接口均可直接使用。

## 3. 观察与更新访客内容同意

将`OneSayConsentObserver`作为非侵入式`RoomDelegate`附加到`session.room`：

```swift
let observer = OneSayConsentObserver(
    stateMachine: OneSayConsentStateMachine(),
    tokenSource: tokenSource
)
observer.attach(to: session.room)

// 由访客自己按下，按一次只发一次请求；失败时告诉访客，代码不重发。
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

**只有访客自己按下，才能给出或撤回用户同意。** 授予和撤回方法只能在访客按下按钮的处理函数里调用，不能在加入、重连、定时器或后台调用。按一次只发一次请求。请求失败或没有收到答复时，告诉访客尚未确认，由访客再按一次；即使错误标记为可重试，也不要用代码自动重发。收到确认之前，状态应显示为“未确认”，不要显示为“未同意”，因为请求可能已经生效。只有撤回请求成功后，才能显示已撤回。

## 4. 干净结束通话

挂断时立即清空内存中的席位凭据，并为下一次通话创建新的`OneSayTokenSource`与`Session`：

```swift
observer.detach(from: session.room)
await session.end()
await tokenSource.clearSecrets()
```

## 5. 已认证房间准入

用于已登录用户加入授权房间（`POST /v1/rtc/connections`）：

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

`OneSayTokenSourceCore`会自动按有界`:ready-<n>`幂等键重试HTTP `202`房间准备响应。

## 6. 硬件伴侣二维码配对（RFC 8628）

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

## 7. 音频路由与可选CallKit音频托管

常规语音应用切勿直接配置`AVAudioSession.sharedInstance()`；标准`LiveKit.AudioManager.shared`会自动处理`.playback`与`.playAndRecord`切换及硬件回声消除（`VoiceProcessingIO`）。

若应用集成Apple CallKit（`CXProvider`），请在启动会话前关闭自动音频会话配置，并将CallKit激活回调转发给LiveKit的`AudioManager`：

```swift
import LiveKit

AudioManager.shared.audioSession.isAutomaticConfigurationEnabled = false
```

## 常见问题

| 错误 / 现象 | 含义与处理 |
| --- | --- |
| `token_invalid`或`authentication_required` | 传入了`osp_*`服务端密钥或缺少Bearer Token——请由`tokenProvider`返回短期用户Token |
| `grant_missing`（403）或`room_closed`（409） | 准入被拒绝或房间已关闭——请先重新获取授权，不要直接重试 |
| `pairing_code_invalid`（400）或`pairing_session_expired`（410） | 6位配对码格式无效或已过期——请在设备上重新发起配对 |
| `device_already_claimed`（409） | 设备已绑定其他所有者——需先解除绑定或撤销原设备 |
| 调用`clearSecrets()`后再次使用同一个`OneSayTokenSource`失败 | 符合预期——每次新通话请创建新的`OneSayTokenSource`与`Session` |

## 下一步

- [SwiftUI示例应用说明（英文）](../Examples/AgentStarterSwift/README.md)
- [OneSay开发者文档与API参考](https://developers.onesay.com/zh-CN/)
- [OneSay Android SDK](https://github.com/OneSay-AI/onesay-android-sdk)
- [OneSay React Native SDK](https://github.com/OneSay-AI/onesay-react-native-sdk)
