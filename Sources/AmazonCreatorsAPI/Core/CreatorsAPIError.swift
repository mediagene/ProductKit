import Foundation

public typealias ValidationException = Components.Schemas.ValidationExceptionResponseContent
public typealias UnauthorizedException = Components.Schemas.UnauthorizedExceptionResponseContent
public typealias AccessDeniedException = Components.Schemas.AccessDeniedExceptionResponseContent
public typealias ResourceNotFoundException = Components.Schemas.ResourceNotFoundExceptionResponseContent
public typealias ThrottleException = Components.Schemas.ThrottleExceptionResponseContent
public typealias InternalServerException = Components.Schemas.InternalServerExceptionResponseContent

/// SDK が投げるエラー。.NET 版の例外階層と 1 対 1 に対応する。
///
/// 200 応答の `errors`（ItemNotAccessible など一部の失敗）はエラーにせず、応答の値に残す。
public enum CreatorsAPIError: Error, Sendable {
    /// 400。要求の形が不正。
    case validation(ValidationException)
    /// 401。トークンを 1 回取り直して再送しても通らなかった。
    case unauthorized(UnauthorizedException)
    /// 403。`AssociateNotEligible`（直近 30 日の売上条件）など。
    case accessDenied(AccessDeniedException)
    /// 404。
    case notFound(ResourceNotFoundException)
    /// 429。再試行しても通らなかったか、待ち時間が `maxRetryDelay` を超えた。
    case throttled(ThrottleException, retryAfter: Duration?)
    /// 500。再試行しても通らなかった。
    case internalServer(InternalServerException)
    /// 仕様にない状態コード。
    case unexpectedStatus(Int, body: Data?)
    /// トークン発行元から取得できなかった。混雑時は 429 と `Retry-After: 300` が返るが、自動では再試行しない。
    case tokenAcquisitionFailed(TokenAcquisitionFailure)
    /// 対応していない資格情報のバージョン。
    case unsupportedCredentialVersion(String)
    /// 通信の失敗。
    case transport(any Error)
    /// 応答の本文を読めなかった。
    case decoding(any Error)
}

public struct TokenAcquisitionFailure: Sendable, CustomStringConvertible {
    /// 発行元の HTTP 状態コード。通信自体が失敗したときは nil。
    public let statusCode: Int?
    /// 発行元の応答本文（エラーの説明）。
    public let body: String?
    /// `Retry-After` ヘッダーの値。
    public let retryAfter: Duration?
    /// 通信の失敗など、状態コード以外の原因。
    public let underlying: (any Error)?

    public var description: String {
        var parts: [String] = []
        if let statusCode { parts.append("status: \(statusCode)") }
        if let retryAfter { parts.append("retryAfter: \(retryAfter)") }
        if let body { parts.append("body: \(body)") }
        if let underlying { parts.append("underlying: \(underlying)") }
        return "TokenAcquisitionFailure(" + parts.joined(separator: ", ") + ")"
    }
}
