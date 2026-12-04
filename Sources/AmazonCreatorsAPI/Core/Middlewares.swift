import Foundation
import HTTPTypes
import OpenAPIRuntime

/// User-Agent に SDK 名とバージョンを入れる。
struct UserAgentMiddleware: ClientMiddleware {
    let userAgent = "ProductKit-AmazonCreatorsAPI/\(CreatorsAPIInfo.sdkVersion)"

    func intercept(
        _ request: HTTPRequest,
        body: HTTPBody?,
        baseURL: URL,
        operationID: String,
        next: @Sendable (HTTPRequest, HTTPBody?, URL) async throws -> (HTTPResponse, HTTPBody?)
    ) async throws -> (HTTPResponse, HTTPBody?) {
        var request = request
        request.headerFields[.userAgent] = userAgent
        return try await next(request, body, baseURL)
    }
}

/// 429 と 500 を指数バックオフで再試行する。`retryAfterSeconds`（または `Retry-After`）があればそれに従う。
///
/// 待ち時間が `maxDelay` を超えるときは待たずに返し、呼び出し側に判断を任せる。
struct RetryMiddleware: ClientMiddleware {
    let maxRetries: Int
    let maxDelay: Duration
    let baseDelay: Duration
    let clock: SDKClock

    func intercept(
        _ request: HTTPRequest,
        body: HTTPBody?,
        baseURL: URL,
        operationID: String,
        next: @Sendable (HTTPRequest, HTTPBody?, URL) async throws -> (HTTPResponse, HTTPBody?)
    ) async throws -> (HTTPResponse, HTTPBody?) {
        var attempt = 0
        while true {
            let (response, responseBody) = try await next(request, body, baseURL)
            guard Self.isRetryable(response.status), attempt < maxRetries else {
                return (response, responseBody)
            }
            // retryAfterSeconds を読むために本文を読み切る。返すときは読んだ内容で包み直す。
            let data = try await Self.collect(responseBody)
            let delay = Self.retryAfter(response, data) ?? baseDelay * (1 << attempt)
            guard delay <= maxDelay else {
                return (response, data.map { HTTPBody($0) })
            }
            try await clock.sleep(delay)
            attempt += 1
        }
    }

    static func isRetryable(_ status: HTTPResponse.Status) -> Bool {
        status == .tooManyRequests || status == .internalServerError
    }

    static func collect(_ body: HTTPBody?) async throws -> Data? {
        guard let body else { return nil }
        return try await Data(collecting: body, upTo: 1 << 20)
    }

    static func retryAfter(_ response: HTTPResponse, _ body: Data?) -> Duration? {
        if let body,
           let object = try? JSONSerialization.jsonObject(with: body) as? [String: Any],
           let seconds = (object["retryAfterSeconds"] as? NSNumber)?.doubleValue {
            return .seconds(seconds)
        }
        if let header = response.headerFields[.retryAfter], let seconds = TimeInterval(header) {
            return .seconds(seconds)
        }
        return nil
    }
}

/// 送出の間隔を `RateLimiter` で揃える。再試行の 1 回ごとにも効く。
struct RateLimitMiddleware: ClientMiddleware {
    let limiter: RateLimiter

    func intercept(
        _ request: HTTPRequest,
        body: HTTPBody?,
        baseURL: URL,
        operationID: String,
        next: @Sendable (HTTPRequest, HTTPBody?, URL) async throws -> (HTTPResponse, HTTPBody?)
    ) async throws -> (HTTPResponse, HTTPBody?) {
        try await limiter.acquire()
        return try await next(request, body, baseURL)
    }
}

/// Authorization ヘッダーを付ける。401 を受けたらトークンを捨て、1 回だけ取り直して再送する。
struct AuthenticationMiddleware: ClientMiddleware {
    let tokens: TokenManager

    func intercept(
        _ request: HTTPRequest,
        body: HTTPBody?,
        baseURL: URL,
        operationID: String,
        next: @Sendable (HTTPRequest, HTTPBody?, URL) async throws -> (HTTPResponse, HTTPBody?)
    ) async throws -> (HTTPResponse, HTTPBody?) {
        var request = request
        let issued = try await tokens.token()
        request.headerFields[.authorization] = issued.authorization
        let (response, responseBody) = try await next(request, body, baseURL)
        guard response.status == .unauthorized else {
            return (response, responseBody)
        }
        await tokens.invalidate(issued)
        let renewed = try await tokens.token()
        request.headerFields[.authorization] = renewed.authorization
        return try await next(request, body, baseURL)
    }
}
