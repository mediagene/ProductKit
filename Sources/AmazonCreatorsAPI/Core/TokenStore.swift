import Foundation

/// 発行済みのアクセストークン。`expiresAt` は発行元の寿命から 30 秒の余裕を引いた時刻。
public struct AccessToken: Codable, Hashable, Sendable, CustomStringConvertible {
    public let value: String
    public let expiresAt: Date

    public init(value: String, expiresAt: Date) {
        self.value = value
        self.expiresAt = expiresAt
    }

    public func isValid(at date: Date) -> Bool {
        date < expiresAt
    }

    public var description: String {
        "AccessToken(value: <redacted>, expiresAt: \(expiresAt))"
    }
}

/// トークンの保存先。
///
/// アプリを起動し直すたびにトークンを発行し直さずに済むよう、有効期限付きで永続化する。
/// `key` は資格情報のバージョンとクライアント ID から作るので、資格情報が変われば別のトークンになる。
public protocol TokenStore: Sendable {
    func load(key: String) async -> AccessToken?
    func save(_ token: AccessToken, key: String) async
    func remove(key: String) async
}

/// プロセス内だけで持つ既定の実装。
public actor InMemoryTokenStore: TokenStore {
    private var tokens: [String: AccessToken] = [:]

    public init() {}

    public func load(key: String) -> AccessToken? {
        tokens[key]
    }

    public func save(_ token: AccessToken, key: String) {
        tokens[key] = token
    }

    public func remove(key: String) {
        tokens[key] = nil
    }
}

#if canImport(Security)
import Security

/// キーチェーンの汎用パスワード項目にトークンを保存する実装。
///
/// 保存の失敗は握りつぶす。トークンは取り直せばよいので、保存できないことで API 呼び出しを止めない。
public struct KeychainTokenStore: TokenStore {
    public let service: String

    public init(service: String = CreatorsAPIInfo.identifier + ".token") {
        self.service = service
    }

    public func load(key: String) async -> AccessToken? {
        var query = baseQuery(key)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data
        else { return nil }
        return try? JSONDecoder().decode(AccessToken.self, from: data)
    }

    public func save(_ token: AccessToken, key: String) async {
        guard let data = try? JSONEncoder().encode(token) else { return }
        SecItemDelete(baseQuery(key) as CFDictionary)
        var item = baseQuery(key)
        item[kSecValueData as String] = data
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(item as CFDictionary, nil)
    }

    public func remove(key: String) async {
        SecItemDelete(baseQuery(key) as CFDictionary)
    }

    private func baseQuery(_ key: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
        ]
    }
}
#endif
