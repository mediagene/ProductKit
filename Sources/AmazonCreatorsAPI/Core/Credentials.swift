import Foundation

/// 資格情報のバージョン。どのトークン発行元に、どの形式で問い合わせるかを決める。
///
/// 3.x は Login with Amazon（JSON 本文、scope は `creatorsapi::default`）、
/// 2.x は Cognito（form-urlencoded、scope は `creatorsapi/default`）。日本は 3.3。
public struct CredentialVersion: Hashable, Sendable, CustomStringConvertible, ExpressibleByStringLiteral {
    public let rawValue: String

    public init(_ rawValue: String) {
        self.rawValue = rawValue
    }

    public init(stringLiteral value: String) {
        self.init(value)
    }

    public static let v2_1: CredentialVersion = "2.1"
    public static let v2_2: CredentialVersion = "2.2"
    public static let v2_3: CredentialVersion = "2.3"
    public static let v3_1: CredentialVersion = "3.1"
    public static let v3_2: CredentialVersion = "3.2"
    public static let v3_3: CredentialVersion = "3.3"

    public var description: String { rawValue }

    var usesLoginWithAmazon: Bool { rawValue.hasPrefix("3.") }

    var scope: String { usesLoginWithAmazon ? "creatorsapi::default" : "creatorsapi/default" }

    func tokenEndpoint() throws(CreatorsAPIError) -> URL {
        let url: String
        switch rawValue {
        case "2.1": url = "https://creatorsapi.auth.us-east-1.amazoncognito.com/oauth2/token"
        case "2.2": url = "https://creatorsapi.auth.eu-south-2.amazoncognito.com/oauth2/token"
        case "2.3": url = "https://creatorsapi.auth.us-west-2.amazoncognito.com/oauth2/token"
        case "3.1": url = "https://api.amazon.com/auth/o2/token"
        case "3.2": url = "https://api.amazon.co.uk/auth/o2/token"
        case "3.3": url = "https://api.amazon.co.jp/auth/o2/token"
        default: throw .unsupportedCredentialVersion(rawValue)
        }
        return URL(string: url)!
    }

    /// API 呼び出しの Authorization ヘッダー。2.x だけバージョンを添える。
    func authorization(token: String) -> String {
        usesLoginWithAmazon ? "Bearer \(token)" : "Bearer \(token), Version \(rawValue)"
    }
}

/// Creators API の資格情報。
public struct Credentials: Hashable, Sendable, CustomStringConvertible {
    public var clientID: String
    public var clientSecret: String
    public var version: CredentialVersion

    public init(clientID: String, clientSecret: String, version: CredentialVersion) {
        self.clientID = clientID
        self.clientSecret = clientSecret
        self.version = version
    }

    /// ログに秘密が漏れないよう、シークレットは伏せる。
    public var description: String {
        "Credentials(clientID: \(clientID), clientSecret: <redacted>, version: \(version))"
    }
}

/// 資格情報を渡す口。保管場所（キーチェーンや設定ファイル）はアプリ側が決める。
///
/// 呼ばれるたびに最新の値を返してよい。資格情報が差し替わると、トークンも自動で取り直す。
public protocol CredentialProvider: Sendable {
    func credentials() async throws -> Credentials
}

/// 固定の資格情報を返すだけの実装。
public struct StaticCredentialProvider: CredentialProvider {
    private let value: Credentials

    public init(_ credentials: Credentials) {
        value = credentials
    }

    public func credentials() async throws -> Credentials {
        value
    }
}
