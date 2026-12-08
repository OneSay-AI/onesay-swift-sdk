import Foundation

/// Parsed result of a hardware companion QR pairing URL (RFC 8628 single-device pairing flow).
public struct ParsedPairingQRCode: Sendable, Equatable {
    public let url: URL
    public let host: String
    public let path: String
    /// Normalized 6-character uppercase Crockford Base32 user code.
    public let userCode: String
    /// Human-readable `XXX-XXX` pairing code format.
    public let formattedUserCode: String

    public init(url: URL, host: String, path: String, userCode: String) {
        self.url = url
        self.host = host
        self.path = path
        self.userCode = userCode
        if userCode.count >= 6 {
            let splitIndex = userCode.index(userCode.startIndex, offsetBy: 3)
            self.formattedUserCode = "\(userCode[..<splitIndex])-\(userCode[splitIndex...])"
        } else {
            self.formattedUserCode = userCode
        }
    }
}

/// Strict RFC 8628 hardware companion pairing helpers (Crockford Base32 code normalization,
/// QR URL parsing, and zero-secret response verification).
public enum OneSayHardwarePairing: Sendable {
    public static let codeLength: Int = 6

    /// Secret field names that MUST NEVER appear in companion pairing lookup/claim/list responses.
    public static let forbiddenSecretFieldNames: Set<String> = [
        "device_secret",
        "device_code",
        "provisioning_code",
        "secret_hash",
    ]

    /// Accepted QR URL pathnames (normalized without trailing slash).
    public static let supportedPaths: Set<String> = [
        "/pair",
        "/cloud/pair",
    ]

    private static let separators: Set<Unicode.Scalar> = [
        " ", "\t", "\r", "\n",
        "-", "_",
        "\u{00B7}", // middle dot
        "\u{2022}", // bullet
        "\u{2027}", // hyphenation point
        "\u{2219}", // mathematical bullet symbol
        "\u{2013}", // en dash
        "\u{2014}", // em dash
        "\u{FF0D}", // fullwidth hyphen-minus
    ]

    private static let crockfordBase32ASCII: Set<UInt8> = Set("0123456789ABCDEFGHJKMNPQRSTVWXYZ".utf8)

    /// Normalizes a 6-character Crockford Base32 hardware pairing code:
    /// - Strips spaces, hyphens, underscores, middle dots, and dashes.
    /// - Uppercases ASCII letters and maps visual lookalikes (`O -> 0`, `I -> 1`, `L -> 1`).
    /// - Strictly rejects `U`, non-Crockford characters, and lengths other than 6.
    public static func normalizePairingUserCode(_ raw: String) throws -> String {
        var normalizedBytes: [UInt8] = []
        normalizedBytes.reserveCapacity(codeLength)

        for scalar in raw.unicodeScalars {
            if separators.contains(scalar) {
                continue
            }
            guard scalar.isASCII else {
                throw OneSayError.invalidInput(
                    "Hardware pairing code must contain only Crockford Base32 ASCII characters.",
                    code: .pairingCodeInvalid
                )
            }
            var byte = UInt8(scalar.value)
            if byte >= 0x61 && byte <= 0x7A {
                byte -= 32 // ASCII lowercase -> uppercase
            }
            switch byte {
            case 0x4F: // 'O' -> '0'
                byte = 0x30
            case 0x49, 0x4C: // 'I', 'L' -> '1'
                byte = 0x31
            default:
                break
            }
            guard crockfordBase32ASCII.contains(byte) else {
                throw OneSayError.invalidInput(
                    "Hardware pairing code contains an invalid character (note: 'U' is not valid in Crockford Base32).",
                    code: .pairingCodeInvalid
                )
            }
            normalizedBytes.append(byte)
            if normalizedBytes.count > codeLength {
                throw OneSayError.invalidInput(
                    "Hardware pairing code must be exactly \(codeLength) characters.",
                    code: .pairingCodeInvalid
                )
            }
        }

        guard normalizedBytes.count == codeLength else {
            throw OneSayError.invalidInput(
                "Hardware pairing code must be exactly \(codeLength) characters.",
                code: .pairingCodeInvalid
            )
        }
        return String(decoding: normalizedBytes, as: UTF8.self)
    }

    /// Formats a valid 6-character pairing code as `XXX-XXX`.
    public static func formatPairingUserCode(_ raw: String) throws -> String {
        let normalized = try normalizePairingUserCode(raw)
        let splitIndex = normalized.index(normalized.startIndex, offsetBy: 3)
        return "\(normalized[..<splitIndex])-\(normalized[splitIndex...])"
    }

    /// Parses and validates a hardware pairing QR URL (`/pair?code=...` or `/cloud/pair/?code=...`).
    /// - Enforces HTTPS (or HTTP strictly on loopback hosts `localhost`, `127.0.0.1`, `::1`).
    /// - Rejects embedded URL credentials, duplicate `?code=` parameters, unsupported paths, and invalid codes.
    /// - Supports optional `allowedHosts` pinning for multi-region or tenant-specific portals.
    public static func parsePairingQRCode(
        _ rawURL: String,
        allowedHosts: Set<String>? = nil
    ) throws -> ParsedPairingQRCode {
        let trimmed = rawURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 2048 else {
            throw OneSayError.invalidInput("Pairing QR URL is empty or too long.", code: .pairingCodeInvalid)
        }
        for scalar in trimmed.unicodeScalars where scalar.value < 0x20 || scalar.value == 0x7F {
            throw OneSayError.invalidInput("Pairing QR URL contains control characters.", code: .pairingCodeInvalid)
        }

        guard let components = URLComponents(string: trimmed),
              let url = components.url,
              let scheme = components.scheme?.lowercased(),
              let host = components.host?.lowercased(),
              !host.isEmpty else {
            throw OneSayError.invalidInput("Pairing QR URL is malformed.", code: .pairingCodeInvalid)
        }

        guard components.user == nil, components.password == nil else {
            throw OneSayError.invalidInput("Pairing QR URL must not contain embedded credentials.", code: .pairingCodeInvalid)
        }

        let isLoopback = host == "localhost" || host == "127.0.0.1" || host == "::1" || host == "[::1]"
        guard scheme == "https" || (scheme == "http" && isLoopback) else {
            throw OneSayError.invalidInput(
                "Pairing QR URL must use HTTPS (or loopback HTTP for local development).",
                code: .pairingCodeInvalid
            )
        }

        if let allowedHosts {
            let normalizedAllowed = Set(allowedHosts.map { $0.lowercased() })
            guard normalizedAllowed.contains(host) else {
                throw OneSayError.invalidInput(
                    "Pairing QR URL host '\(host)' is not in the configured allowed host list.",
                    code: .pairingCodeInvalid
                )
            }
        }

        let rawPath = components.path
        let normalizedPath: String = {
            var p = rawPath
            while p.count > 1 && p.hasSuffix("/") {
                p.removeLast()
            }
            return p
        }()
        guard supportedPaths.contains(normalizedPath) else {
            throw OneSayError.invalidInput(
                "Pairing QR URL path '\(rawPath)' must be '/pair' or '/cloud/pair/'.",
                code: .pairingCodeInvalid
            )
        }

        let codeItems = (components.queryItems ?? []).filter { $0.name == "code" || $0.name == "user_code" }
        guard codeItems.count == 1, let rawCode = codeItems[0].value, !rawCode.isEmpty else {
            throw OneSayError.invalidInput(
                "Pairing QR URL must contain exactly one non-empty 'code' or 'user_code' query parameter.",
                code: .pairingCodeInvalid
            )
        }

        let normalizedCode = try normalizePairingUserCode(rawCode)
        return ParsedPairingQRCode(
            url: url,
            host: host,
            path: normalizedPath,
            userCode: normalizedCode
        )
    }

    /// Recursively verifies that a companion pairing response payload contains ZERO forbidden secret fields
    /// (`device_secret`, `device_code`, `provisioning_code`, `secret_hash`).
    public static func assertNoForbiddenSecretFields(in rawResponseData: Data) throws {
        guard !rawResponseData.isEmpty else { return }
        let jsonValue: OneSayJSONValue
        do {
            jsonValue = try JSONDecoder().decode(OneSayJSONValue.self, from: rawResponseData)
        } catch {
            throw OneSayError.responseInvalid("Companion pairing response is not valid JSON.")
        }
        try assertNoForbiddenSecretFields(in: jsonValue)
    }

    public static func assertNoForbiddenSecretFields(in value: OneSayJSONValue) throws {
        switch value {
        case .object(let dict):
            for (key, nested) in dict {
                if forbiddenSecretFieldNames.contains(key) {
                    throw OneSayError(
                        code: .messageInvalid,
                        message: "Companion pairing response unexpectedly contained forbidden secret field '\(key)'.",
                        type: "sdk.pairing_secret_violation",
                        isRetryable: false
                    )
                }
                try assertNoForbiddenSecretFields(in: nested)
            }
        case .array(let elements):
            for element in elements {
                try assertNoForbiddenSecretFields(in: element)
            }
        case .string, .integer, .number, .bool, .null:
            break
        }
    }
}
