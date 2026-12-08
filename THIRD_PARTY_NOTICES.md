# Third-party notices

This SDK's own source is licensed under Apache-2.0; see `LICENSE`. Its source includes no vendored third-party source code. On Apple platforms, Swift Package Manager resolves the upstream packages below under their own licenses. Applications that link or distribute them must keep their notices.

| Package | Version | License | Source |
| --- | --- | --- | --- |
| `livekit/client-sdk-swift` (`OneSayRTC` dependency on Apple platforms) | >= 2.16.0 | Apache-2.0 | https://github.com/livekit/client-sdk-swift |
| `livekit/components-swift` (optional, SwiftUI starter example only) | >= 0.1.0 | Apache-2.0 | https://github.com/livekit/components-swift |

`livekit/client-sdk-swift` brings in its own transitive dependencies (including WebRTC binaries and Swift protobuf packages) resolved by SwiftPM according to its upstream `Package.swift`. Read each upstream repository's `LICENSE` and `NOTICE` files for full transitive license terms.
