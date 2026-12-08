import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Bounded HTTP limits enforced across OneSay Control, RTC admission, and Guest calls.
public enum OneSayResponseLimits: Sendable {
    /// Default upper bound (1 MiB) for general Control API responses.
    public static let controlDefaultMaxBytes: Int = 1_048_576
    /// Tight upper bound (64 KiB) for RTC connection admission and anonymous guest call responses.
    public static let rtcAndGuestMaxBytes: Int = 65_536
    /// Default per-request HTTP timeout in seconds (applies strictly to Control HTTP, never WebRTC join).
    public static let defaultHTTPTimeoutSeconds: TimeInterval = 15.0
    /// Maximum configurable per-request HTTP timeout in seconds.
    public static let maxHTTPTimeoutSeconds: TimeInterval = 60.0
}

/// Immutable HTTP request passed to `OneSayHTTPTransport`.
public struct OneSayHTTPRequest: Sendable, Equatable {
    public let method: OneSayHTTPMethod
    public let url: URL
    public let headers: [String: String]
    public let body: Data?
    public let timeoutSeconds: TimeInterval
    public let maxResponseBytes: Int

    public init(
        method: OneSayHTTPMethod,
        url: URL,
        headers: [String: String] = [:],
        body: Data? = nil,
        timeoutSeconds: TimeInterval = OneSayResponseLimits.defaultHTTPTimeoutSeconds,
        maxResponseBytes: Int = OneSayResponseLimits.controlDefaultMaxBytes
    ) {
        self.method = method
        self.url = url
        self.headers = headers
        self.body = body
        self.timeoutSeconds = timeoutSeconds
        self.maxResponseBytes = maxResponseBytes
    }
}

/// Immutable HTTP response returned by `OneSayHTTPTransport`.
public struct OneSayHTTPResponse: Sendable, Equatable {
    public let statusCode: Int
    public let headers: [String: String]
    public let body: Data

    public init(statusCode: Int, headers: [String: String] = [:], body: Data = Data()) {
        self.statusCode = statusCode
        self.headers = headers
        self.body = body
    }

    /// Case-insensitive HTTP header lookup.
    public func headerValue(for name: String) -> String? {
        if let direct = headers[name] {
            return direct
        }
        let target = name.lowercased()
        for (key, value) in headers where key.lowercased() == target {
            return value
        }
        return nil
    }

    /// Canonical correlating request identifier (`X-OneSay-Request-ID`).
    public var requestId: String? {
        headerValue(for: OneSaySpecMetadata.requestIDHeader)
    }

    /// Parsed RFC 9110 `Retry-After` delay in milliseconds, when present.
    public var retryAfterMs: Int? {
        OneSayError.parseRetryAfterMs(headerValue(for: "Retry-After"))
    }
}

/// Injectable, Swift 6 `Sendable` HTTP transport protocol for `OneSayControlClient` and `OneSayTokenSourceCore`.
public protocol OneSayHTTPTransport: Sendable {
    func send(_ request: OneSayHTTPRequest) async throws -> OneSayHTTPResponse
}

/// Ephemeral `URLSession`-backed HTTP transport that:
/// - Disables cookies, caching, and automatic HTTP redirects (preventing credential leakage).
/// - Enforces strict streaming response byte bounds before buffering oversized payloads.
/// - Respects Swift structured `Task` cancellation immediately.
public final class URLSessionOneSayTransport: OneSayHTTPTransport, @unchecked Sendable {
    private let session: URLSession
    private let delegate: StreamingDelegate

    public init(configuration: URLSessionConfiguration? = nil) {
        let resolvedConfig = configuration ?? Self.makeDefaultConfiguration()
        let delegate = StreamingDelegate()
        self.delegate = delegate
        self.session = URLSession(configuration: resolvedConfig, delegate: delegate, delegateQueue: nil)
    }

    deinit {
        session.finishTasksAndInvalidate()
    }

    public static func makeDefaultConfiguration() -> URLSessionConfiguration {
        let config = URLSessionConfiguration.ephemeral
        config.httpShouldSetCookies = false
        config.httpCookieAcceptPolicy = .never
        config.urlCache = nil
        config.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        #if !canImport(FoundationNetworking)
        config.waitsForConnectivity = false
        #endif
        return config
    }

    public func send(_ request: OneSayHTTPRequest) async throws -> OneSayHTTPResponse {
        guard request.maxResponseBytes >= 1 else {
            throw OneSayError.invalidInput("maxResponseBytes must be >= 1.")
        }
        if Task.isCancelled {
            throw OneSayError.cancelled()
        }

        var urlRequest = URLRequest(url: request.url)
        urlRequest.httpMethod = request.method.rawValue
        urlRequest.timeoutInterval = min(
            max(request.timeoutSeconds, 0.1),
            OneSayResponseLimits.maxHTTPTimeoutSeconds
        )
        urlRequest.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        urlRequest.httpShouldHandleCookies = false
        for (name, value) in request.headers {
            urlRequest.setValue(value, forHTTPHeaderField: name)
        }
        urlRequest.httpBody = request.body

        let taskBox = TaskBox()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                let dataTask = session.dataTask(with: urlRequest)
                let registered = delegate.register(
                    taskIdentifier: dataTask.taskIdentifier,
                    maxBytes: request.maxResponseBytes,
                    continuation: continuation
                )
                taskBox.set(dataTask)
                if Task.isCancelled {
                    dataTask.cancel()
                    delegate.cancel(taskIdentifier: dataTask.taskIdentifier)
                    return
                }
                if registered {
                    dataTask.resume()
                }
            }
        } onCancel: {
            if let task = taskBox.get() {
                task.cancel()
                delegate.cancel(taskIdentifier: task.taskIdentifier)
            }
        }
    }
}

private final class TaskBox: @unchecked Sendable {
    private let lock = NSLock()
    private var task: URLSessionDataTask?

    func set(_ task: URLSessionDataTask) {
        lock.lock()
        self.task = task
        lock.unlock()
    }

    func get() -> URLSessionDataTask? {
        lock.lock()
        defer { lock.unlock() }
        return task
    }
}

private final class StreamingDelegate: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    private struct TaskState {
        let maxBytes: Int
        var statusCode: Int = 0
        var headers: [String: String] = [:]
        var buffer: Data = Data()
        var exceededLimit: Bool = false
        var continuation: CheckedContinuation<OneSayHTTPResponse, Error>?
    }

    private let lock = NSLock()
    private var states: [Int: TaskState] = [:]

    func register(
        taskIdentifier: Int,
        maxBytes: Int,
        continuation: CheckedContinuation<OneSayHTTPResponse, Error>
    ) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        states[taskIdentifier] = TaskState(maxBytes: maxBytes, continuation: continuation)
        return true
    }

    func cancel(taskIdentifier: Int) {
        lock.lock()
        let continuation = states.removeValue(forKey: taskIdentifier)?.continuation
        lock.unlock()
        continuation?.resume(throwing: OneSayError.cancelled())
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        // Refuse redirects so bearer tokens and guest secrets are never forwarded to another origin.
        completionHandler(nil)
    }

    func urlSession(
        _ session: URLSession,
        dataTask: URLSessionDataTask,
        didReceive response: URLResponse,
        completionHandler: @escaping (URLSession.ResponseDisposition) -> Void
    ) {
        guard let httpResponse = response as? HTTPURLResponse else {
            completionHandler(.cancel)
            finish(
                taskIdentifier: dataTask.taskIdentifier,
                result: .failure(OneSayError.networkUnavailable("Received non-HTTP response from OneSay transport."))
            )
            return
        }

        var normalizedHeaders: [String: String] = [:]
        for (rawKey, rawValue) in httpResponse.allHeaderFields {
            let key = String(describing: rawKey)
            let value = String(describing: rawValue)
            normalizedHeaders[key] = value
        }

        let declaredLength = httpResponse.expectedContentLength
        let contentLengthHeader = normalizedHeaders.first { $0.key.lowercased() == "content-length" }?.value

        lock.lock()
        guard var state = states[dataTask.taskIdentifier] else {
            lock.unlock()
            completionHandler(.cancel)
            return
        }
        state.statusCode = httpResponse.statusCode
        state.headers = normalizedHeaders

        let headerTooLarge: Bool = {
            guard let raw = contentLengthHeader?.trimmingCharacters(in: .whitespacesAndNewlines) else {
                return false
            }
            guard let parsed = Int(raw), parsed >= 0 else {
                return true
            }
            return parsed > state.maxBytes
        }()

        if headerTooLarge || (declaredLength >= 0 && declaredLength > Int64(state.maxBytes)) {
            state.exceededLimit = true
            let limit = state.maxBytes
            let continuation = state.continuation
            state.continuation = nil
            states.removeValue(forKey: dataTask.taskIdentifier)
            lock.unlock()
            completionHandler(.cancel)
            let reqId = normalizedHeaders.first {
                $0.key.lowercased() == OneSaySpecMetadata.requestIDHeader.lowercased()
            }?.value
            continuation?.resume(
                throwing: OneSayError.responseTooLarge(
                    limitBytes: limit,
                    httpStatus: httpResponse.statusCode,
                    requestId: reqId
                )
            )
            return
        }

        states[dataTask.taskIdentifier] = state
        lock.unlock()
        completionHandler(.allow)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        lock.lock()
        guard var state = states[dataTask.taskIdentifier] else {
            lock.unlock()
            return
        }
        if state.buffer.count + data.count > state.maxBytes {
            state.exceededLimit = true
            let limit = state.maxBytes
            let statusCode = state.statusCode
            let reqId = state.headers.first {
                $0.key.lowercased() == OneSaySpecMetadata.requestIDHeader.lowercased()
            }?.value
            let continuation = state.continuation
            state.continuation = nil
            states.removeValue(forKey: dataTask.taskIdentifier)
            lock.unlock()
            dataTask.cancel()
            continuation?.resume(
                throwing: OneSayError.responseTooLarge(
                    limitBytes: limit,
                    httpStatus: statusCode == 0 ? nil : statusCode,
                    requestId: reqId
                )
            )
            return
        }
        state.buffer.append(data)
        states[dataTask.taskIdentifier] = state
        lock.unlock()
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        lock.lock()
        guard let state = states.removeValue(forKey: task.taskIdentifier) else {
            lock.unlock()
            return
        }
        lock.unlock()

        guard let continuation = state.continuation else {
            return
        }

        if let error {
            let nsError = error as NSError
            if nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorCancelled {
                continuation.resume(throwing: OneSayError.cancelled())
            } else {
                continuation.resume(
                    throwing: OneSayError.networkUnavailable(
                        "OneSay HTTP request failed: \(error.localizedDescription)",
                        isRetryable: true
                    )
                )
            }
            return
        }

        continuation.resume(
            returning: OneSayHTTPResponse(
                statusCode: state.statusCode,
                headers: state.headers,
                body: state.buffer
            )
        )
    }

    private func finish(taskIdentifier: Int, result: Result<OneSayHTTPResponse, Error>) {
        lock.lock()
        let continuation = states.removeValue(forKey: taskIdentifier)?.continuation
        lock.unlock()
        continuation?.resume(with: result)
    }
}
