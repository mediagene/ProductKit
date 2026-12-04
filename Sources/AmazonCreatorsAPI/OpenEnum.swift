/// 未知の値を受け取っても失敗しない「開いた列挙」。
///
/// Amazon が列挙に値を足しても、既存のアプリがデコードに失敗しないようにするため、
/// Swift の `enum` ではなく文字列を包んだ struct で表す。既知の値は静的プロパティとして持つ。
/// `Codable` の実装は標準ライブラリの `RawRepresentable` 向けの既定実装を使う。
public protocol OpenEnum: RawRepresentable, Codable, Hashable, Sendable,
    ExpressibleByStringLiteral, CustomStringConvertible
where RawValue == String {
    init(rawValue: String)

    /// 仕様に載っている既知の値。
    static var knownValues: [Self] { get }
}

extension OpenEnum {
    public init(stringLiteral value: String) {
        self.init(rawValue: value)
    }

    public var description: String { rawValue }

    /// 仕様に載っている値かどうか。
    public var isKnown: Bool { Self.knownValues.contains(self) }
}
