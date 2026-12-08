import Foundation

/// Validation and generation helpers for canonical HTTP `Idempotency-Key` headers.
/// Matches the OpenAPI `#/components/parameters/IdempotencyKey/schema` rule:
/// 8 to 255 ASCII characters restricted to `[A-Za-z0-9._:-]`.
public enum OneSayIdempotency: Sendable {
    public static let minLength: Int = 8
    public static let maxLength: Int = 255

    /// Returns `true` when `key` strictly satisfies the canonical OpenAPI `Idempotency-Key` schema.
    public static func isValid(_ key: String?) -> Bool {
        guard let key else { return false }
        let utf8 = key.utf8
        let length = utf8.count
        guard length >= minLength, length <= maxLength else {
            return false
        }
        for byte in utf8 {
            let isDigit = byte >= 0x30 && byte <= 0x39
            let isUpper = byte >= 0x41 && byte <= 0x5A
            let isLower = byte >= 0x61 && byte <= 0x7A
            let isPunct = byte == 0x2E || byte == 0x5F || byte == 0x3A || byte == 0x2D
            if !(isDigit || isUpper || isLower || isPunct) {
                return false
            }
        }
        return true
    }

    /// Validates an `Idempotency-Key` or throws a non-retryable `OneSayError`.
    @discardableResult
    public static func validate(_ key: String?) throws -> String {
        guard let key, isValid(key) else {
            throw OneSayError.invalidInput(
                "\(OneSaySpecMetadata.idempotencyKeyHeader) must be \(minLength)...\(maxLength) ASCII characters matching [A-Za-z0-9._:-]+."
            )
        }
        return key
    }

    /// Generates a fresh RFC 4122 UUID-backed idempotency key that always passes canonical validation.
    public static func generate(prefix: String = "onesay") -> String {
        let sanitizedPrefix: String = {
            let ascii = prefix.utf8.filter { byte in
                (byte >= 0x30 && byte <= 0x39)
                    || (byte >= 0x41 && byte <= 0x5A)
                    || (byte >= 0x61 && byte <= 0x7A)
                    || byte == 0x2D || byte == 0x5F
            }
            let decoded = String(decoding: ascii, as: UTF8.self)
            return decoded.isEmpty ? "onesay" : String(decoded.prefix(32))
        }()
        return "\(sanitizedPrefix)-\(UUID().uuidString.lowercased())"
    }

    /// Derives the deterministic room-preparation retry key `<baseKey>:ready-<attempt>` for HTTP 202 polling.
    public static func deriveRoomPreparationKey(baseKey: String, attempt: Int) throws -> String {
        let validBase = try validate(baseKey)
        guard attempt >= 1 else {
            throw OneSayError.invalidInput("Room preparation attempt number must be >= 1.")
        }
        let derived = "\(validBase):ready-\(attempt)"
        return try validate(derived)
    }
}
