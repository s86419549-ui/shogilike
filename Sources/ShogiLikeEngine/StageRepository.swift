import Foundation

public enum BackgroundTheme: String, Codable, Sendable {
    case pinkMagenta = "pink_magenta"
    case purpleLavender = "purple_lavender"
    case blueViolet = "blue_violet"
    case deepIndigo = "deep_indigo"
    case crimsonSakura = "crimson_sakura"
    case endgameWhiteSakura = "endgame_white_sakura"
}

public struct StagePlacement: Codable, Equatable, Sendable {
    public let pieceId: String
    public let x: Int
    public let y: Int

    public init(pieceId: String, x: Int, y: Int) {
        self.pieceId = pieceId
        self.x = x
        self.y = y
    }
}

public struct PlayerDraftSlot: Codable, Equatable, Sendable {
    public let row: String
    public let x: Int
    public let pickIndex: Int

    public init(row: String, x: Int, pickIndex: Int) {
        self.row = row
        self.x = x
        self.pickIndex = pickIndex
    }

    public var displayLabel: String {
        let rowName = row == "front" ? "2段目" : "最下段"
        let pickName = pickIndex == 0 ? "最初" : "\(pickIndex)引"
        return "\(pickName)（\(rowName)・左から\(x + 1)筋）"
    }
}

public struct StagePlayerSlot: Codable, Equatable, Sendable {
    public let slotKey: String
    public let pickIndex: Int?
    public let x: Int
    public let y: Int
    public let row: String

    public init(slotKey: String, pickIndex: Int?, x: Int, y: Int, row: String) {
        self.slotKey = slotKey
        self.pickIndex = pickIndex
        self.x = x
        self.y = y
        self.row = row
    }
}

public struct StageTurnEvent: Codable, Equatable, Sendable {
    public let turn: Int
    public let eventId: String
    public let description: String

    public init(turn: Int, eventId: String, description: String) {
        self.turn = turn
        self.eventId = eventId
        self.description = description
    }
}

public struct StageDefinition: Identifiable, Codable, Equatable, Sendable {
    public let id: String
    public let level: Int
    public let unityroomLevel: Int?
    public let name: String
    public let pack: String
    public let boardWidth: Int
    public let boardHeight: Int
    public let backgroundTheme: BackgroundTheme
    public let bgmTrackId: String
    public let requiresBackFlags: Bool
    public let preStageForcedDraft: String?
    public let clearRequiresAllEnemiesDestroyed: Bool
    public let guaranteedDraftRarity: String?
    public let playerDraftSlotAfterClear: PlayerDraftSlot?
    public let playerPawnRowY: Int
    public let playerKingPos: BoardPos
    public let playerSlots: [StagePlayerSlot]
    public let enemyPlacements: [StagePlacement]
    public let turnEvents: [StageTurnEvent]
    public let hiddenRules: [String]
}

private struct StageBundleDTO: Codable {
    let schemaVersion: Int
    let packId: String
    let generatedAtISO8601: String
    let stages: [StageDefinition]
}

/// 公式 17 ステージおよび妄想ステージパックをロード・キャッシュするリポジトリ。
public final class StageRepository: @unchecked Sendable {
    public static let shared = StageRepository()

    public private(set) var officialStages: [StageDefinition] = []
    public private(set) var officialByLevel: [Int: StageDefinition] = [:]
    public private(set) var fanmadeStages: [StageDefinition] = []
    public private(set) var warnings: [String] = []

    public init(loadBundledResources: Bool = true) {
        if loadBundledResources {
            loadOfficial()
            loadFanmade()
        }
    }

    public func officialStage(level: Int) -> StageDefinition? {
        officialByLevel[level]
    }

    public func stages(for pack: StagePackID) -> [StageDefinition] {
        switch pack {
        case .official:
            return officialStages
        case .fanmadeOfficialOnly, .fanmadeHighDiff, .fanmadeChallenge, .fanmadeAdventure:
            return fanmadeStages.filter { $0.pack == pack.rawValue }
        }
    }

    /// 盤面幅 (5/7/9筋) と `pickIndex` (0..15) に基づく自軍自動配置座標を返す。
    public func slotPosition(forPickIndex pickIndex: Int, in stage: StageDefinition) -> BoardPos? {
        if let exact = stage.playerSlots.first(where: { $0.pickIndex == pickIndex }) {
            return BoardPos(x: exact.x, y: exact.y)
        }
        // フォールバック: ステージ盤面に明示されていない場合は 9筋完成時マップをクランプせず空き探索用に計算
        let h = stage.boardHeight
        let w = stage.boardWidth
        let center = w / 2
        let map: [Int: (row: Int, dx: Int)] = [
            0: (h - 1, -center),
            1: (h - 1, w - 1 - center),
            2: (h - 1, -center + 1),
            3: (h - 1, w - 2 - center),
            4: (h - 1, -center + 2),
            5: (h - 1, w - 3 - center),
            6: (h - 2, -center),
            7: (h - 2, w - 1 - center),
            8: (h - 2, -center + 1),
            9: (h - 2, w - 2 - center),
            10: (h - 2, -center + 2),
            11: (h - 2, w - 3 - center),
            12: (h - 1, -1),
            13: (h - 1, 1),
            14: (h - 2, -1),
            15: (h - 2, 1)
        ]
        guard let rel = map[pickIndex] else { return nil }
        let pos = BoardPos(x: center + rel.dx, y: rel.row)
        guard pos.x >= 0 && pos.x < w && pos.y >= 0 && pos.y < h && pos != stage.playerKingPos else {
            return nil
        }
        return pos
    }

    public func hopeSlotPosition(in stage: StageDefinition) -> BoardPos {
        if let exact = stage.playerSlots.first(where: { $0.slotKey == "hope" }) {
            return BoardPos(x: exact.x, y: exact.y)
        }
        return BoardPos(x: stage.playerKingPos.x, y: max(0, stage.playerKingPos.y - 1))
    }

    private func loadOfficial() {
        guard let url = EngineResourceLocator.url(forResource: "official_stages", withExtension: "json") else {
            warnings.append("official_stages.json がバンドル内に見つかりません")
            return
        }
        do {
            let data = try Data(contentsOf: url)
            let bundle = try JSONDecoder().decode(StageBundleDTO.self, from: data)
            officialStages = bundle.stages.sorted { $0.level < $1.level }
            officialByLevel = Dictionary(uniqueKeysWithValues: officialStages.map { ($0.level, $0) })
        } catch {
            warnings.append("official_stages.json デコード失敗: \(error.localizedDescription)")
        }
    }

    private func loadFanmade() {
        guard let url = EngineResourceLocator.url(forResource: "fanmade_stages", withExtension: "json") else {
            warnings.append("fanmade_stages.json がバンドル内に見つかりません")
            return
        }
        do {
            let data = try Data(contentsOf: url)
            let bundle = try JSONDecoder().decode(StageBundleDTO.self, from: data)
            fanmadeStages = bundle.stages
        } catch {
            warnings.append("fanmade_stages.json デコード失敗: \(error.localizedDescription)")
        }
    }
}
