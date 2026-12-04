import Foundation

/// 現在時刻と待機。テストで時間を進めるために差し替えられるようにしている。
public struct SDKClock: Sendable {
    public var now: @Sendable () -> Date
    public var sleep: @Sendable (Duration) async throws -> Void

    public init(now: @escaping @Sendable () -> Date, sleep: @escaping @Sendable (Duration) async throws -> Void) {
        self.now = now
        self.sleep = sleep
    }

    /// 実時間。待機は `Task.sleep` なので、キャンセルにすぐ反応する。
    public static let system = SDKClock(now: { Date() }, sleep: { try await Task.sleep(for: $0) })
}

extension Duration {
    var timeInterval: TimeInterval {
        let (seconds, attoseconds) = components
        return TimeInterval(seconds) + TimeInterval(attoseconds) / 1e18
    }
}
