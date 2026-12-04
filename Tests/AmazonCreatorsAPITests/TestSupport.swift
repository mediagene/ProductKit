import Foundation
import HTTPTypes
import OpenAPIRuntime
@testable import AmazonCreatorsAPI

/// 呼ばれた時刻だけ進む時計。待機は記録して時刻を進めるだけで、実時間を使わない。
final class TestClock: @unchecked Sendable {
    private let lock = NSLock()
    private var current = Date(timeIntervalSince1970: 1_800_000_000)
    private var recorded: [Duration] = []

    var now: Date { lock.withLock { current } }
    var sleeps: [Duration] { lock.withLock { recorded } }

    func advance(by seconds: TimeInterval) {
        lock.withLock { current = current.addingTimeInterval(seconds) }
    }

    var sdkClock: SDKClock {
        SDKClock(
            now: { self.now },
            sleep: { duration in
                try Task.checkCancellation()
                self.lock.withLock {
                    self.recorded.append(duration)
                    self.current = self.current.addingTimeInterval(duration.timeInterval)
                }
            }
        )
    }
}

/// トークン発行元のスタブ。応答を順に返し、最後の 1 つは繰り返す。
final class StubTokenTransport: HTTPTransport, @unchecked Sendable {
    struct Reply {
        var status = 200
        var body = #"{"access_token":"token-1","token_type":"bearer","expires_in":3600}"#
        var headers: [String: String] = [:]
    }

    private let lock = NSLock()
    private var replies: [Reply]
    private var received: [URLRequest] = []
    private let delay: Duration?

    init(_ replies: [Reply] = [Reply()], delay: Duration? = nil) {
        self.replies = replies
        self.delay = delay
    }

    var requests: [URLRequest] { lock.withLock { received } }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let reply = lock.withLock {
            received.append(request)
            return replies.count > 1 ? replies.removeFirst() : replies[0]
        }
        if let delay {
            try await Task.sleep(for: delay)
        }
        let response = HTTPURLResponse(url: request.url!, statusCode: reply.status, httpVersion: nil, headerFields: reply.headers)!
        return (Data(reply.body.utf8), response)
    }
}

/// API 本体のスタブ。応答を順に返し、最後の 1 つは繰り返す。
final class StubAPITransport: ClientTransport, @unchecked Sendable {
    private let lock = NSLock()
    private var replies: [(HTTPResponse.Status, Data)]
    private var received: [(HTTPRequest, Data?)] = []

    init(_ replies: [(HTTPResponse.Status, Data)]) {
        self.replies = replies
    }

    var requests: [(request: HTTPRequest, body: Data?)] { lock.withLock { received.map { ($0.0, $0.1) } } }

    func send(_ request: HTTPRequest, body: HTTPBody?, baseURL: URL, operationID: String) async throws -> (HTTPResponse, HTTPBody?) {
        let data: Data? = if let body { try await Data(collecting: body, upTo: 1 << 20) } else { nil }
        let reply = lock.withLock {
            received.append((request, data))
            return replies.count > 1 ? replies.removeFirst() : replies[0]
        }
        return (HTTPResponse(status: reply.0, headerFields: [.contentType: "application/json"]), HTTPBody(reply.1))
    }
}

func json(_ text: String) -> Data { Data(text.utf8) }

let unauthorizedBody = json(#"{"type":"UnauthorizedException","message":"Token expired","reason":"TokenExpired"}"#)
let internalErrorBody = json(#"{"type":"InternalServerException","message":"Internal error"}"#)

func makeClient(
    api: StubAPITransport,
    tokens: StubTokenTransport = StubTokenTransport(),
    clock: TestClock = TestClock(),
    version: CredentialVersion = .v3_3,
    store: any TokenStore = InMemoryTokenStore(),
    requestsPerSecond: Double? = nil
) -> CreatorsAPIClient {
    CreatorsAPIClient(
        configuration: .init(
            credentials: StaticCredentialProvider(.init(clientID: "client-id", clientSecret: "s3cr&t", version: version)),
            tokenStore: store,
            requestsPerSecond: requestsPerSecond
        ),
        transport: api,
        tokenTransport: tokens,
        clock: clock.sdkClock
    )
}
