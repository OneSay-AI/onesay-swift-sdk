# Security

## Reporting a vulnerability

Report it privately to `security@onesay.com`. Please do not open a public issue.

Include the SDK version, the Swift / Xcode version and target OS, the steps to reproduce, and the impact. Do not send credentials, join secrets, or access tokens. OneSay acknowledges receipt within 3 working days.

## Supported versions

During the preview, security fixes go to the latest published version only.

| Version | Security fixes |
| --- | --- |
| Latest published version | Yes |
| Earlier versions | No |

## What this SDK assumes

- **The client is public.** Anything in an Apple app binary can be inspected and modified. Every authorization is checked on OneSay's servers, also for a client that bypasses this SDK.
- **No long-lived secret belongs in client code.** Issue short-lived user tokens from your own backend and never embed `osp_*` API keys in mobile apps.
- **Zeroize call secrets on hangup.** Call `await tokenSource.clearSecrets()` when a call ends and allocate a fresh `OneSayTokenSource` for the next call.
- **Treat logs with care.** Do not log tokens, join secrets, rejoin secrets, connection material, or user content.

## Dependencies

On Apple platforms, `OneSayRTC` resolves `livekit/client-sdk-swift` (`>= 2.20.0`), and the SwiftUI starter example optionally uses `livekit/components-swift`, both listed in `THIRD_PARTY_NOTICES.md`. Your app's `Package.resolved` records the exact versions resolved for your build. If you find a problem that you believe lies in a dependency, report it to OneSay as above; you may also report it to its maintainers.

## Your responsibilities

Your backend's credential issuing, your app's Keychain storage, your Apple entitlements and privacy permissions, and your users' data are yours.
