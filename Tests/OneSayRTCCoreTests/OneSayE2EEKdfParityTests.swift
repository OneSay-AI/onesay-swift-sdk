#if canImport(CryptoKit)
import CryptoKit
import Foundation
import XCTest

/// E2EE frame-key parity with the JavaScript SDK.
///
/// `OneSayE2EEKeyProvider` configures stock `LiveKit.KeyProviderOptions(keyDerivationAlgorithm: .hkdf)` with LiveKit's
/// default ratchet salt, so LiveKit's native frame cryptor derives each frame key as HKDF-SHA256 over the 32-byte media
/// key with salt = UTF-8 "LKFrameEncryptionKey", info = 128 zero bytes and a 16-byte output, the same as
/// `livekit-client`'s raw-key import. The vectors are copied verbatim from the platform fixture
/// `tests/fixtures/sdk-e2ee/frame-key-vectors.json` (generated from `livekit-client` 2.22.3). The PBKDF2 values are
/// LiveKit's native default (100 000 iterations), which the SDK must not select.
final class OneSayE2EEKdfParityTests: XCTestCase {
    /// Positional rows, one value per line, in fixture order: name, media key, HKDF frame key, PBKDF2 frame key (hex).
    private let vectors: [(String, String, String, String)] = [
        (
            "sequential",
            "000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f",
            "6d0dd7b3d6f4efde47ab9a9e15abde76",
            "74884f8739e616fffc831a2172ff98b7"
        ),
        (
            "sha256-label",
            "4925563fdc162e13690c217ff94b87ddfa261a0716c9b7ed37a6ea6a350294a8",
            "3c63a03c19da78481d816f118bbbe4da",
            "c9b2c12189de86f12246372ef3f6e4fe"
        ),
        (
            "all-0xa5",
            "a5a5a5a5a5a5a5a5a5a5a5a5a5a5a5a5a5a5a5a5a5a5a5a5a5a5a5a5a5a5a5a5",
            "6b79822b72e501e8adbf38db5fe33ee8",
            "8efdadf64c1f6eec0192c0df70382d7a"
        ),
    ]

    func testHKDFFrameKeysEqualTheJavaScriptSDK() throws {
        let salt = Data("LKFrameEncryptionKey".utf8)
        XCTAssertEqual(hex(salt), "4c4b4672616d65456e6372797074696f6e4b6579")
        for (name, mediaKeyHex, frameKeyHex, pbkdf2FrameKeyHex) in vectors {
            let mediaKey = try XCTUnwrap(bytes(mediaKeyHex), name)
            XCTAssertEqual(mediaKey.count, 32, name)
            let frameKey = HKDF<SHA256>.deriveKey(
                inputKeyMaterial: SymmetricKey(data: mediaKey),
                salt: salt,
                info: Data(count: 128),
                outputByteCount: 16
            )
            let derived = frameKey.withUnsafeBytes { hex(Data($0)) }
            XCTAssertEqual(derived, frameKeyHex, name)
            XCTAssertNotEqual(derived, pbkdf2FrameKeyHex, name)
        }
    }

    private func bytes(_ hex: String) -> Data? {
        var data = Data(capacity: hex.count / 2)
        var index = hex.startIndex
        while index < hex.endIndex {
            let next = hex.index(index, offsetBy: 2, limitedBy: hex.endIndex) ?? hex.endIndex
            guard next != index, let byte = UInt8(hex[index..<next], radix: 16) else { return nil }
            data.append(byte)
            index = next
        }
        return data
    }

    private func hex(_ data: Data) -> String {
        data.map { String(format: "%02x", $0) }.joined()
    }
}
#endif
