import Foundation

/// 発行済みトークンと、それを使うときの資格情報のバージョン。
struct IssuedToken: Sendable {
    let token: AccessToken
    let version: CredentialVersion
    let key: String

    var authorization: String { version.authorization(token: token.value) }
}

/// トークンのキャッシュと更新を受け持つ。
///
/// 同時に何本要求が来ても発行元への問い合わせは 1 本にまとめる（単一飛行）。
/// Node.js 版はここが並列に走っていた。
actor TokenManager {
    private let credentials: any CredentialProvider
    private let store: any TokenStore
    private let transport: any HTTPTransport
    private let clock: SDKClock
    private var cached: IssuedToken?
    private var inFlight: Task<IssuedToken, any Error>?

    /// 発行元が `expires_in` を返さなかったときの寿命。
    static let defaultLifetime: TimeInterval = 3600
    /// 期限ぎりぎりのトークンで送らないための余裕。
    static let expiryMargin: TimeInterval = 30

    init(credentials: any CredentialProvider, store: any TokenStore, transport: any HTTPTransport, clock: SDKClock) {
        self.credentials = credentials
        self.store = store
        self.transport = transport
        self.clock = clock
    }

    func token() async throws -> IssuedToken {
        if let inFlight {
            return try await inFlight.value
        }
        let task = Task { try await self.resolve() }
        inFlight = task
        defer { inFlight = nil }
        return try await task.value
    }

    /// 401 を受けたトークンを捨てる。別の要求がすでに新しいトークンに替えていれば何もしない。
    func invalidate(_ issued: IssuedToken) async {
        guard cached?.token == issued.token else { return }
        cached = nil
        await store.remove(key: issued.key)
    }

    private func resolve() async throws -> IssuedToken {
        let credentials = try await credentials.credentials()
        let key = "\(credentials.version.rawValue)/\(credentials.clientID)"
        let now = clock.now()
        if let cached, cached.key == key, cached.token.isValid(at: now) {
            return cached
        }
        if let stored = await store.load(key: key), stored.isValid(at: now) {
            let issued = IssuedToken(token: stored, version: credentials.version, key: key)
            cached = issued
            return issued
        }
        let fresh = IssuedToken(token: try await fetch(credentials), version: credentials.version, key: key)
        cached = fresh
        await store.save(fresh.token, key: key)
        return fresh
    }

    private func fetch(_ credentials: Credentials) async throws -> AccessToken {
        var request = URLRequest(url: try credentials.version.tokenEndpoint())
        request.httpMethod = "POST"
        let fields = [
            "grant_type": "client_credentials",
            "client_id": credentials.clientID,
            "client_secret": credentials.clientSecret,
            "scope": credentials.version.scope,
        ]
        if credentials.version.usesLoginWithAmazon {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: fields, options: [.sortedKeys])
        } else {
            request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
            request.httpBody = Data(Self.formEncode(fields).utf8)
        }

        let data: Data
        let response: HTTPURLResponse
        do {
            (data, response) = try await transport.send(request)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw CreatorsAPIError.tokenAcquisitionFailed(
                .init(statusCode: nil, body: nil, retryAfter: nil, underlying: error))
        }

        guard (200..<300).contains(response.statusCode) else {
            let retryAfter = response.value(forHTTPHeaderField: "Retry-After")
                .flatMap(TimeInterval.init)
                .map { Duration.seconds($0) }
            throw CreatorsAPIError.tokenAcquisitionFailed(
                .init(statusCode: response.statusCode, body: String(decoding: data, as: UTF8.self),
                      retryAfter: retryAfter, underlying: nil))
        }

        struct TokenResponse: Decodable {
            let accessToken: String
            let expiresIn: TimeInterval?

            enum CodingKeys: String, CodingKey {
                case accessToken = "access_token"
                case expiresIn = "expires_in"
            }
        }
        let body: TokenResponse
        do {
            body = try JSONDecoder().decode(TokenResponse.self, from: data)
        } catch {
            throw CreatorsAPIError.tokenAcquisitionFailed(
                .init(statusCode: response.statusCode, body: String(decoding: data, as: UTF8.self),
                      retryAfter: nil, underlying: error))
        }
        let lifetime = (body.expiresIn ?? Self.defaultLifetime) - Self.expiryMargin
        return AccessToken(value: body.accessToken, expiresAt: clock.now().addingTimeInterval(lifetime))
    }

    static func formEncode(_ fields: [String: String]) -> String {
        let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        return fields.sorted { $0.key < $1.key }
            .map { key, value in
                let v = value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
                return "\(key)=\(v)"
            }
            .joined(separator: "&")
    }
}
