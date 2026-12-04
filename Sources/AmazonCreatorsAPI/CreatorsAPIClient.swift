import Foundation
import HTTPTypes
import OpenAPIRuntime
import OpenAPIURLSession

public typealias GetItemsRequest = Components.Schemas.GetItemsRequestContent
public typealias GetItemsResponse = Components.Schemas.GetItemsResponseContent
public typealias SearchItemsRequest = Components.Schemas.SearchItemsRequestContent
public typealias SearchItemsResponse = Components.Schemas.SearchItemsResponseContent
public typealias GetVariationsRequest = Components.Schemas.GetVariationsRequestContent
public typealias GetVariationsResponse = Components.Schemas.GetVariationsResponseContent
public typealias GetBrowseNodesRequest = Components.Schemas.GetBrowseNodesRequestContent
public typealias GetBrowseNodesResponse = Components.Schemas.GetBrowseNodesResponseContent

/// 応答の値と、SDK が付けた取得時刻。API の応答には取得時刻が含まれない。
public struct APIResponse<Value: Sendable>: Sendable {
    public let value: Value
    public let fetchedAt: Date

    public init(value: Value, fetchedAt: Date) {
        self.value = value
        self.fetchedAt = fetchedAt
    }
}

extension APIResponse: Equatable where Value: Equatable {}
extension APIResponse: Hashable where Value: Hashable {}

/// Creators API のクライアント。
///
/// 生成された `Client` に、認証（単一飛行のトークン更新と 401 の再試行）、レート制限、
/// 429 / 500 の再試行、エラーの型付けを重ねたもの。
public final class CreatorsAPIClient: Sendable {
    public struct Configuration: Sendable {
        public var marketplace: Marketplace
        public var credentials: any CredentialProvider
        /// 既定はメモリ。アプリでは `KeychainTokenStore` を渡すと、起動のたびの再発行を避けられる。
        public var tokenStore: any TokenStore
        /// クライアント側のレート制限。nil で無制限。初期割り当ては 1 TPS。
        public var requestsPerSecond: Double?
        /// 429 / 500 の再試行回数。
        public var maxRetries: Int
        /// これより長く待てと言われたら再試行せずにエラーにする。
        public var maxRetryDelay: Duration
        /// 指数バックオフの初回の待ち時間。
        public var baseRetryDelay: Duration
        public var serverURL: URL

        public init(
            marketplace: Marketplace = .japan,
            credentials: any CredentialProvider,
            tokenStore: any TokenStore = InMemoryTokenStore(),
            requestsPerSecond: Double? = 1,
            maxRetries: Int = 3,
            maxRetryDelay: Duration = .seconds(30),
            baseRetryDelay: Duration = .seconds(1),
            serverURL: URL = URL(string: "https://creatorsapi.amazon")!
        ) {
            self.marketplace = marketplace
            self.credentials = credentials
            self.tokenStore = tokenStore
            self.requestsPerSecond = requestsPerSecond
            self.maxRetries = maxRetries
            self.maxRetryDelay = maxRetryDelay
            self.baseRetryDelay = baseRetryDelay
            self.serverURL = serverURL
        }
    }

    private let client: Client
    private let marketplace: Marketplace
    private let clock: SDKClock

    public convenience init(configuration: Configuration) {
        self.init(
            configuration: configuration,
            transport: URLSessionTransport(),
            tokenTransport: URLSessionHTTPTransport(),
            clock: .system
        )
    }

    /// 送信口と時計を差し替える入口。主にテスト用。
    public init(
        configuration: Configuration,
        transport: any ClientTransport,
        tokenTransport: any HTTPTransport,
        clock: SDKClock
    ) {
        let tokens = TokenManager(
            credentials: configuration.credentials,
            store: configuration.tokenStore,
            transport: tokenTransport,
            clock: clock
        )
        client = Client(
            serverURL: configuration.serverURL,
            transport: transport,
            // 先頭が外側。再試行の 1 回ごとにレート制限と認証を通す。
            middlewares: [
                UserAgentMiddleware(),
                RetryMiddleware(
                    maxRetries: configuration.maxRetries,
                    maxDelay: configuration.maxRetryDelay,
                    baseDelay: configuration.baseRetryDelay,
                    clock: clock
                ),
                RateLimitMiddleware(limiter: RateLimiter(requestsPerSecond: configuration.requestsPerSecond, clock: clock)),
                AuthenticationMiddleware(tokens: tokens),
            ]
        )
        marketplace = configuration.marketplace
        self.clock = clock
    }

    public func getItems(_ request: GetItemsRequest) async throws -> APIResponse<GetItemsResponse> {
        try await perform {
            switch try await client.getItems(headers: .init(xMarketplace: marketplace.host), body: .json(request)) {
            case .ok(let ok): return try ok.body.json
            case .badRequest(let e): throw CreatorsAPIError.validation(try e.body.json)
            case .unauthorized(let e): throw CreatorsAPIError.unauthorized(try e.body.json)
            case .forbidden(let e): throw CreatorsAPIError.accessDenied(try e.body.json)
            case .notFound(let e): throw CreatorsAPIError.notFound(try e.body.json)
            case .tooManyRequests(let e): throw Self.throttled(try e.body.json)
            case .internalServerError(let e): throw CreatorsAPIError.internalServer(try e.body.json)
            case .undocumented(let status, let payload): throw await Self.unexpected(status, payload)
            }
        }
    }

    public func searchItems(_ request: SearchItemsRequest) async throws -> APIResponse<SearchItemsResponse> {
        try await perform {
            switch try await client.searchItems(headers: .init(xMarketplace: marketplace.host), body: .json(request)) {
            case .ok(let ok): return try ok.body.json
            case .badRequest(let e): throw CreatorsAPIError.validation(try e.body.json)
            case .unauthorized(let e): throw CreatorsAPIError.unauthorized(try e.body.json)
            case .forbidden(let e): throw CreatorsAPIError.accessDenied(try e.body.json)
            case .notFound(let e): throw CreatorsAPIError.notFound(try e.body.json)
            case .tooManyRequests(let e): throw Self.throttled(try e.body.json)
            case .internalServerError(let e): throw CreatorsAPIError.internalServer(try e.body.json)
            case .undocumented(let status, let payload): throw await Self.unexpected(status, payload)
            }
        }
    }

    public func getVariations(_ request: GetVariationsRequest) async throws -> APIResponse<GetVariationsResponse> {
        try await perform {
            switch try await client.getVariations(headers: .init(xMarketplace: marketplace.host), body: .json(request)) {
            case .ok(let ok): return try ok.body.json
            case .badRequest(let e): throw CreatorsAPIError.validation(try e.body.json)
            case .unauthorized(let e): throw CreatorsAPIError.unauthorized(try e.body.json)
            case .forbidden(let e): throw CreatorsAPIError.accessDenied(try e.body.json)
            case .notFound(let e): throw CreatorsAPIError.notFound(try e.body.json)
            case .tooManyRequests(let e): throw Self.throttled(try e.body.json)
            case .internalServerError(let e): throw CreatorsAPIError.internalServer(try e.body.json)
            case .undocumented(let status, let payload): throw await Self.unexpected(status, payload)
            }
        }
    }

    public func getBrowseNodes(_ request: GetBrowseNodesRequest) async throws -> APIResponse<GetBrowseNodesResponse> {
        try await perform {
            switch try await client.getBrowseNodes(headers: .init(xMarketplace: marketplace.host), body: .json(request)) {
            case .ok(let ok): return try ok.body.json
            case .badRequest(let e): throw CreatorsAPIError.validation(try e.body.json)
            case .unauthorized(let e): throw CreatorsAPIError.unauthorized(try e.body.json)
            case .forbidden(let e): throw CreatorsAPIError.accessDenied(try e.body.json)
            case .notFound(let e): throw CreatorsAPIError.notFound(try e.body.json)
            case .tooManyRequests(let e): throw Self.throttled(try e.body.json)
            case .internalServerError(let e): throw CreatorsAPIError.internalServer(try e.body.json)
            case .undocumented(let status, let payload): throw await Self.unexpected(status, payload)
            }
        }
    }

    private func perform<Value: Sendable>(_ operation: () async throws -> Value) async throws -> APIResponse<Value> {
        do {
            let value = try await operation()
            return APIResponse(value: value, fetchedAt: clock.now())
        } catch let error as ClientError {
            throw Self.translate(error.underlyingError)
        } catch {
            throw Self.translate(error)
        }
    }

    static func translate(_ error: any Error) -> any Error {
        switch error {
        case let error as CreatorsAPIError: return error
        case is CancellationError: return error
        case let error as DecodingError: return CreatorsAPIError.decoding(error)
        default: return CreatorsAPIError.transport(error)
        }
    }

    static func throttled(_ body: ThrottleException) -> CreatorsAPIError {
        .throttled(body, retryAfter: body.retryAfterSeconds.map { .seconds($0) })
    }

    static func unexpected(_ status: Int, _ payload: UndocumentedPayload) async -> CreatorsAPIError {
        guard let body = payload.body else { return .unexpectedStatus(status, body: nil) }
        return .unexpectedStatus(status, body: try? await Data(collecting: body, upTo: 1 << 20))
    }
}
