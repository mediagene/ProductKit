import Foundation

/// クライアント側のレート制限。要求の送出時刻を一定間隔に並べる。
///
/// 割り当て（初期は 1 TPS）を超えて 429 を受けるより、手前で待つ方が速く、TPD も無駄にしない。
/// 待つ前に枠を予約するので、actor の再入があっても順番が入れ替わらない。
actor RateLimiter {
    private let interval: TimeInterval?
    private let clock: SDKClock
    private var nextSlot: Date = .distantPast

    init(requestsPerSecond: Double?, clock: SDKClock) {
        interval = requestsPerSecond.flatMap { $0 > 0 ? 1 / $0 : nil }
        self.clock = clock
    }

    func acquire() async throws {
        guard let interval else { return }
        let now = clock.now()
        let slot = max(now, nextSlot)
        nextSlot = slot.addingTimeInterval(interval)
        let wait = slot.timeIntervalSince(now)
        if wait > 0 {
            try await clock.sleep(.seconds(wait))
        }
    }
}
