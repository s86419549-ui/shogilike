import Foundation

/// 決定論的シミュレーション・途中保存復元用のシード付き 64bit LCG 乱数生成器。
public struct SeededPRNG: RandomNumberGenerator, Codable, Equatable, Sendable {
    public var state: UInt64

    public init(seed: UInt64 = 0xD1B54A32D192ED03) {
        self.state = seed == 0 ? 0x9E3779B97F4A7C15 : seed
    }

    public mutating func next() -> UInt64 {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return state
    }

    public mutating func nextInt(upperBound: Int) -> Int {
        precondition(upperBound > 0, "upperBound must be > 0")
        return Int((next() >> 33) % UInt64(upperBound))
    }

    public mutating func pick<T>(from items: [T]) -> T? {
        guard !items.isEmpty else { return nil }
        return items[nextInt(upperBound: items.count)]
    }
}
