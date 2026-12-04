/// Creators API の 1 つの操作の記述。生成コードが `CreatorsOperation.getItems` などとして持つ。
public struct CreatorsOperation<Request: Encodable & Sendable, Response: Decodable & Sendable>: Sendable {
    /// 操作名。
    public let name: String
    /// HTTP メソッド。
    public let method: String
    /// ベース URL からのパス。
    public let path: String

    public init(name: String, method: String, path: String) {
        self.name = name
        self.method = method
        self.path = path
    }
}
