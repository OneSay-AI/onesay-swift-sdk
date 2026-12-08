import Foundation
#if canImport(CryptoKit)
import CryptoKit
#endif

/// Deterministic canonical JSON serializer and SHA-256 digest utility for OneSay Consent contracts.
public enum OneSayCanonicalJSON: Sendable {
    /// Default domain prefix prepended prior to SHA-256 hashing of canonical Consent payloads.
    public static let consentDomainPrefix: String = "onesay.consent.action.v1\n"

    /// Serializes a `OneSayJSONValue` into deterministic canonical JSON:
    /// - Object keys sorted by raw UTF-8 byte order (never locale-dependent or UTF-16 order).
    /// - Strings escaped using canonical JSON control escapes plus `<`, `>`, `&`, U+2028, and U+2029.
    /// - Zero extraneous whitespace; non-negative integer enforcement for Consent payloads.
    public static func serialize(
        _ value: OneSayJSONValue,
        allowNegativeOrFloatingNumbers: Bool = false
    ) throws -> String {
        var output = ""
        try appendCanonical(value, to: &output, allowNegativeOrFloatingNumbers: allowNegativeOrFloatingNumbers)
        return output
    }

    /// Parses raw JSON data into `OneSayJSONValue` and returns its canonical JSON representation.
    public static func serializeData(
        _ jsonData: Data,
        allowNegativeOrFloatingNumbers: Bool = false
    ) throws -> String {
        let decoded: OneSayJSONValue
        do {
            decoded = try JSONDecoder().decode(OneSayJSONValue.self, from: jsonData)
        } catch {
            throw OneSayError.invalidInput("Input is not valid JSON for canonical serialization.")
        }
        return try serialize(decoded, allowNegativeOrFloatingNumbers: allowNegativeOrFloatingNumbers)
    }

    /// Computes the lowercase 64-character hexadecimal SHA-256 digest of arbitrary data.
    public static func sha256Hex(_ data: Data) -> String {
        #if canImport(CryptoKit)
        let digest = SHA256.hash(data: data)
        return hexString(from: Array(digest))
        #else
        return hexString(from: pureSwiftSHA256(Array(data)))
        #endif
    }

    /// Computes the lowercase 64-character hexadecimal SHA-256 digest of a UTF-8 string.
    public static func sha256Hex(_ string: String) -> String {
        sha256Hex(Data(string.utf8))
    }

    /// Computes `sha256(utf8(domainPrefix + canonicalJSON))` from a structured JSON value.
    public static func consentDigest(
        for value: OneSayJSONValue,
        domainPrefix: String = consentDomainPrefix
    ) throws -> String {
        let canonical = try serialize(value, allowNegativeOrFloatingNumbers: false)
        return consentDigest(canonicalJSON: canonical, domainPrefix: domainPrefix)
    }

    /// Computes `sha256(utf8(domainPrefix + canonicalJSON))` from an already-canonicalized JSON string.
    public static func consentDigest(
        canonicalJSON: String,
        domainPrefix: String = consentDomainPrefix
    ) -> String {
        sha256Hex(domainPrefix + canonicalJSON)
    }

    private static func appendCanonical(
        _ value: OneSayJSONValue,
        to output: inout String,
        allowNegativeOrFloatingNumbers: Bool
    ) throws {
        switch value {
        case .null:
            output.append("null")
        case .bool(let flag):
            output.append(flag ? "true" : "false")
        case .integer(let number):
            if !allowNegativeOrFloatingNumbers && number < 0 {
                throw OneSayError.invalidInput(
                    "Canonical Consent JSON requires non-negative integers.",
                    code: .consentRequestMismatch
                )
            }
            output.append(String(number))
        case .number(let number):
            guard number.isFinite else {
                throw OneSayError.invalidInput(
                    "Canonical JSON does not permit NaN or infinite numbers.",
                    code: .consentRequestMismatch
                )
            }
            if !allowNegativeOrFloatingNumbers {
                let isNegativeZero = number == 0 && number.sign == .minus
                guard !isNegativeZero,
                      number >= 0,
                      number <= 9_007_199_254_740_991.0,
                      let exact = Int64(exactly: number) else {
                    throw OneSayError.invalidInput(
                        "Canonical Consent JSON requires non-negative safe integers.",
                        code: .consentRequestMismatch
                    )
                }
                output.append(String(exact))
            } else {
                if number == 0 {
                    output.append("0")
                } else if let exact = Int64(exactly: number) {
                    output.append(String(exact))
                } else {
                    output.append(String(number))
                }
            }
        case .string(let text):
            appendEscapedString(text, to: &output)
        case .array(let elements):
            output.append("[")
            for (index, element) in elements.enumerated() {
                if index > 0 {
                    output.append(",")
                }
                try appendCanonical(
                    element,
                    to: &output,
                    allowNegativeOrFloatingNumbers: allowNegativeOrFloatingNumbers
                )
            }
            output.append("]")
        case .object(let dictionary):
            output.append("{")
            let sortedKeys = dictionary.keys.sorted { lhs, rhs in
                lhs.utf8.lexicographicallyPrecedes(rhs.utf8)
            }
            for (index, key) in sortedKeys.enumerated() {
                if index > 0 {
                    output.append(",")
                }
                appendEscapedString(key, to: &output)
                output.append(":")
                if let entry = dictionary[key] {
                    try appendCanonical(
                        entry,
                        to: &output,
                        allowNegativeOrFloatingNumbers: allowNegativeOrFloatingNumbers
                    )
                }
            }
            output.append("}")
        }
    }

    private static func appendEscapedString(_ text: String, to output: inout String) {
        output.append("\"")
        for scalar in text.unicodeScalars {
            switch scalar.value {
            case 0x22:
                output.append("\\\"")
            case 0x5C:
                output.append("\\\\")
            case 0x08:
                output.append("\\b")
            case 0x09:
                output.append("\\t")
            case 0x0A:
                output.append("\\n")
            case 0x0C:
                output.append("\\f")
            case 0x0D:
                output.append("\\r")
            case 0x3C:
                output.append("\\u003c")
            case 0x3E:
                output.append("\\u003e")
            case 0x26:
                output.append("\\u0026")
            case 0x2028:
                output.append("\\u2028")
            case 0x2029:
                output.append("\\u2029")
            case 0x00...0x1F:
                let hex = String(scalar.value, radix: 16, uppercase: false)
                output.append("\\u")
                if hex.count < 4 {
                    output.append(String(repeating: "0", count: 4 - hex.count))
                }
                output.append(hex)
            default:
                output.unicodeScalars.append(scalar)
            }
        }
        output.append("\"")
    }

    private static func hexString(from bytes: [UInt8]) -> String {
        let alphabet: [UInt8] = Array("0123456789abcdef".utf8)
        var chars = [UInt8]()
        chars.reserveCapacity(bytes.count * 2)
        for byte in bytes {
            chars.append(alphabet[Int(byte >> 4)])
            chars.append(alphabet[Int(byte & 0x0F)])
        }
        return String(decoding: chars, as: UTF8.self)
    }

    /// Zero-dependency FIPS 180-4 SHA-256 implementation used on Linux and verified directly in unit tests.
    internal static func pureSwiftSHA256(_ message: [UInt8]) -> [UInt8] {
        let k: [UInt32] = [
            0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
            0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
            0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
            0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
            0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
            0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
            0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
            0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
        ]

        var h0: UInt32 = 0x6a09e667
        var h1: UInt32 = 0xbb67ae85
        var h2: UInt32 = 0x3c6ef372
        var h3: UInt32 = 0xa54ff53a
        var h4: UInt32 = 0x510e527f
        var h5: UInt32 = 0x9b05688c
        var h6: UInt32 = 0x1f83d9ab
        var h7: UInt32 = 0x5be0cd19

        let bitLength = UInt64(message.count) &* 8
        var padded = message
        padded.append(0x80)
        while (padded.count % 64) != 56 {
            padded.append(0x00)
        }
        for shift in stride(from: 56, through: 0, by: -8) {
            padded.append(UInt8((bitLength >> UInt64(shift)) & 0xFF))
        }

        var w = [UInt32](repeating: 0, count: 64)
        for chunkStart in stride(from: 0, to: padded.count, by: 64) {
            for i in 0..<16 {
                let j = chunkStart + i * 4
                w[i] = (UInt32(padded[j]) << 24)
                    | (UInt32(padded[j + 1]) << 16)
                    | (UInt32(padded[j + 2]) << 8)
                    | UInt32(padded[j + 3])
            }
            for i in 16..<64 {
                let s0 = rightRotate(w[i - 15], by: 7) ^ rightRotate(w[i - 15], by: 18) ^ (w[i - 15] >> 3)
                let s1 = rightRotate(w[i - 2], by: 17) ^ rightRotate(w[i - 2], by: 19) ^ (w[i - 2] >> 10)
                w[i] = w[i - 16] &+ s0 &+ w[i - 7] &+ s1
            }

            var a = h0
            var b = h1
            var c = h2
            var d = h3
            var e = h4
            var f = h5
            var g = h6
            var h = h7

            for i in 0..<64 {
                let s1 = rightRotate(e, by: 6) ^ rightRotate(e, by: 11) ^ rightRotate(e, by: 25)
                let ch = (e & f) ^ ((~e) & g)
                let temp1 = h &+ s1 &+ ch &+ k[i] &+ w[i]
                let s0 = rightRotate(a, by: 2) ^ rightRotate(a, by: 13) ^ rightRotate(a, by: 22)
                let maj = (a & b) ^ (a & c) ^ (b & c)
                let temp2 = s0 &+ maj

                h = g
                g = f
                f = e
                e = d &+ temp1
                d = c
                c = b
                b = a
                a = temp1 &+ temp2
            }

            h0 = h0 &+ a
            h1 = h1 &+ b
            h2 = h2 &+ c
            h3 = h3 &+ d
            h4 = h4 &+ e
            h5 = h5 &+ f
            h6 = h6 &+ g
            h7 = h7 &+ h
        }

        var digest = [UInt8]()
        digest.reserveCapacity(32)
        for word in [h0, h1, h2, h3, h4, h5, h6, h7] {
            digest.append(UInt8((word >> 24) & 0xFF))
            digest.append(UInt8((word >> 16) & 0xFF))
            digest.append(UInt8((word >> 8) & 0xFF))
            digest.append(UInt8(word & 0xFF))
        }
        return digest
    }

    @inline(__always)
    private static func rightRotate(_ value: UInt32, by count: UInt32) -> UInt32 {
        (value >> count) | (value << (32 - count))
    }
}
