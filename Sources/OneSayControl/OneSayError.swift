import Foundation

/// Structured error returned by the OneSay Control API or client-side validation layers.
public struct OneSayError: Error, Sendable, Equatable, CustomStringConvertible, LocalizedError {
    /// Typed OneSay error code when recognized from the canonical catalog.
    public let code: OneSayErrorCode?
    /// Raw wire or SDK error code string.
    public let rawCode: String
    /// Human-readable diagnostic message.
    public let message: String
    /// Error category/type from the error envelope or SDK namespace.
    public let type: String
    /// Correlating request identifier from `error.request_id` or `X-OneSay-Request-ID`.
    public let requestId: String?
    /// HTTP status code when the error originated from an HTTP response.
    public let httpStatus: Int?
    /// Server-advised retry delay in milliseconds (from `Retry-After` or error details).
    public let retryAfterMs: Int?
    /// Whether retrying the operation may succeed.
    public let isRetryable: Bool
    /// Optional structured error details payload.
    public let details: [String: OneSayJSONValue]?

    public init(
        code: OneSayErrorCode?,
        rawCode: String? = nil,
        message: String,
        type: String = "sdk",
        requestId: String? = nil,
        httpStatus: Int? = nil,
        retryAfterMs: Int? = nil,
        isRetryable: Bool? = nil,
        details: [String: OneSayJSONValue]? = nil
    ) {
        self.code = code
        self.rawCode = rawCode ?? code?.rawValue ?? "message_invalid"
        self.message = message
        self.type = type
        self.requestId = requestId.flatMap { $0.isEmpty ? nil : $0 }
        self.httpStatus = httpStatus
        self.retryAfterMs = retryAfterMs
        self.isRetryable = isRetryable ?? code?.isRetryable ?? false
        self.details = details
    }

    public var errorDescription: String? {
        description
    }

    public var description: String {
        var parts = ["OneSayError(\(rawCode)): \(message)"]
        if let httpStatus {
            parts.append("status=\(httpStatus)")
        }
        if let requestId {
            parts.append("requestId=\(requestId)")
        }
        if let retryAfterMs {
            parts.append("retryAfterMs=\(retryAfterMs)")
        }
        return parts.joined(separator: " ")
    }

    /// Constructs a `OneSayError` from a decoded canonical `OneSayErrorEnvelope`.
    public static func fromEnvelope(
        _ envelope: OneSayErrorEnvelope,
        httpStatus: Int?,
        headerRequestId: String? = nil,
        retryAfterMs: Int? = nil
    ) -> OneSayError {
        let detail = envelope.error
        let resolvedRequestId = detail.requestId.isEmpty ? headerRequestId : detail.requestId
        let detailRetryAfterMs: Int? = {
            guard let raw = detail.details?["retry_after_ms"] else { return nil }
            switch raw {
            case .integer(let value) where value >= 0 && value <= Int64(Int.max):
                return Int(value)
            case .number(let value) where value.isFinite && value >= 0 && value <= Double(Int.max):
                return Int(value)
            default:
                return nil
            }
        }()
        return OneSayError(
            code: OneSayErrorCode(rawValue: detail.code),
            rawCode: detail.code,
            message: detail.message,
            type: detail.type,
            requestId: resolvedRequestId,
            httpStatus: httpStatus,
            retryAfterMs: retryAfterMs ?? detailRetryAfterMs,
            isRetryable: detail.retryable,
            details: detail.details
        )
    }

    /// Decodes a canonical `OneSayErrorEnvelope` from HTTP error response bytes, falling back
    /// cleanly to a structured transport or protocol error when the response body is non-JSON.
    public static func decode(
        data: Data,
        httpStatus: Int,
        headerRequestId: String? = nil,
        retryAfterMs: Int? = nil
    ) -> OneSayError {
        if !data.isEmpty, let envelope = try? JSONDecoder().decode(OneSayErrorEnvelope.self, from: data) {
            return fromEnvelope(
                envelope,
                httpStatus: httpStatus,
                headerRequestId: headerRequestId,
                retryAfterMs: retryAfterMs
            )
        }
        if httpStatus == 429 {
            return OneSayError(
                code: .rateLimited,
                message: "OneSay API returned HTTP 429 rate limited.",
                type: "sdk.http_rate_limited",
                requestId: headerRequestId,
                httpStatus: httpStatus,
                retryAfterMs: retryAfterMs,
                isRetryable: true
            )
        }
        if httpStatus >= 500 {
            return OneSayError(
                code: .serviceUnavailable,
                message: "OneSay API returned transient HTTP \(httpStatus).",
                type: "sdk.http_transient",
                requestId: headerRequestId,
                httpStatus: httpStatus,
                retryAfterMs: retryAfterMs,
                isRetryable: true
            )
        }
        return OneSayError(
            code: .messageInvalid,
            message: "OneSay API error response is not a canonical error envelope.",
            type: "sdk.response_invalid",
            requestId: headerRequestId,
            httpStatus: httpStatus,
            retryAfterMs: retryAfterMs,
            isRetryable: false
        )
    }

    /// Parses an RFC 9110 `Retry-After` HTTP header value (delta-seconds or IMF-fixdate) into milliseconds.
    public static func parseRetryAfterMs(_ headerValue: String?, referenceDate: Date = Date()) -> Int? {
        guard let raw = headerValue?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return nil
        }
        if let seconds = Double(raw), seconds.isFinite, seconds >= 0 {
            let clamped = min(seconds, 86_400.0)
            return Int((clamped * 1000.0).rounded())
        }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
        if let targetDate = formatter.date(from: raw) {
            let delta = max(0.0, targetDate.timeIntervalSince(referenceDate))
            let clamped = min(delta, 86_400.0)
            return Int((clamped * 1000.0).rounded())
        }
        return nil
    }

    public static func invalidInput(_ message: String, code: OneSayErrorCode = .messageInvalid) -> OneSayError {
        OneSayError(
            code: code,
            message: message,
            type: "sdk.invalid_input",
            isRetryable: false
        )
    }

    public static func responseInvalid(
        _ message: String,
        httpStatus: Int? = nil,
        requestId: String? = nil,
        type: String = "sdk.response_invalid"
    ) -> OneSayError {
        OneSayError(
            code: .messageInvalid,
            message: message,
            type: type,
            requestId: requestId,
            httpStatus: httpStatus,
            isRetryable: false
        )
    }

    public static func forbiddenServerCredential(_ message: String = "Server API keys (osp_*) are forbidden in mobile and client applications. Supply a short-lived user or device bearer token instead.") -> OneSayError {
        OneSayError(
            code: .tokenInvalid,
            message: message,
            type: "sdk.forbidden_server_credential",
            isRetryable: false
        )
    }

    public static func networkUnavailable(
        _ message: String,
        httpStatus: Int? = nil,
        requestId: String? = nil,
        isRetryable: Bool = true
    ) -> OneSayError {
        OneSayError(
            code: .clientNetworkUnavailable,
            message: message,
            type: "sdk.network",
            requestId: requestId,
            httpStatus: httpStatus,
            isRetryable: isRetryable
        )
    }

    public static func responseTooLarge(
        limitBytes: Int,
        httpStatus: Int? = nil,
        requestId: String? = nil
    ) -> OneSayError {
        OneSayError(
            code: .messageInvalid,
            message: "OneSay API response exceeded the configured \(limitBytes)-byte limit.",
            type: "sdk.response_too_large",
            requestId: requestId,
            httpStatus: httpStatus,
            isRetryable: false
        )
    }

    public static func cancelled(requestId: String? = nil) -> OneSayError {
        OneSayError(
            code: .clientNetworkUnavailable,
            message: "OneSay request was cancelled.",
            type: "sdk.request_cancelled",
            requestId: requestId,
            isRetryable: false
        )
    }
}
