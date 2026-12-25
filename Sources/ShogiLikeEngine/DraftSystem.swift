import Foundation

public struct DraftChoice: Identifiable, Equatable, Sendable {
    public let id: String
    public let definition: PieceDefinition

    public init(definition: PieceDefinition) {
        self.id = definition.id
        self.definition = definition
    }
}

public enum DraftSystem {
    /// 既存テスト互換のシンプル抽選。
    public static func rollChoices(count: Int = 3, seed: UInt64) -> [DraftChoice] {
        rollChoices(
            pickIndex: 1,
            completedLevel: 6,
            config: GameModeConfig(),
            seed: seed,
            count: count
        )
    }

    /// 本家公式ルール準拠のドラフト抽選:
    /// - `pickIndex == 0 && config.enableSecretDraft`: 味方シークレット3種
    /// - `completedLevel == 16 && config.isBackMode`: 「希望」1枚単独スペシャルドラフト
    /// - `completedLevel == 2`: シルバーレア3枚確定
    /// - `completedLevel == 9 && config.allowsGold`: ゴールドレア3枚確定
    /// - ハードモード: 通常ゴールドレア除外
    public static func rollChoices(
        pickIndex: Int,
        completedLevel: Int,
        config: GameModeConfig,
        seed: UInt64,
        count: Int = 3,
        repository: PieceRepository = .shared,
        ownedPieceIds: Set<String> = []
    ) -> [DraftChoice] {
        // 裏モード最終戦（Lv17 終末）直前: 「希望」単独ドラフト
        if completedLevel == 16 && config.isBackMode {
            if let kibou = repository.findDefinition(for: "official:piece:kibou") {
                return [DraftChoice(definition: kibou)]
            }
        }

        var pool = repository.draftPool(
            for: config,
            completedLevel: completedLevel,
            pickIndex: pickIndex,
            ownedPieceIds: ownedPieceIds
        )
        if pool.isEmpty {
            pool = repository.officialPieces.filter { $0.isDraftable }
        }

        var state = seed == 0 ? 0x9E3779B97F4A7C15 : seed
        var result: [DraftChoice] = []

        while result.count < count && !pool.isEmpty {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            let idx = Int((state >> 33) % UInt64(pool.count))
            let picked = pool.remove(at: idx)
            result.append(DraftChoice(definition: picked))
        }
        return result
    }
}
