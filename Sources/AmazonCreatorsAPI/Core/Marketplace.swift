/// `x-marketplace` ヘッダーに入れる対象マーケットプレイス。
public struct Marketplace: Hashable, Sendable, CustomStringConvertible {
    public let host: String

    public init(host: String) {
        self.host = host
    }

    public static let japan = Marketplace(host: "www.amazon.co.jp")
    public static let unitedStates = Marketplace(host: "www.amazon.com")
    public static let unitedKingdom = Marketplace(host: "www.amazon.co.uk")

    public var description: String { host }
}
